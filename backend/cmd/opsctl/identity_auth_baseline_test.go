package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	fbauth "firebase.google.com/go/v4/auth"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

const (
	testBLUID1 = "uidBaselineOneAbCdEfGhIjKl"
	testBLUID2 = "uidBaselineTwoAbCdEfGhIjKl"
	testBLUID3 = "uidBaselineThrAbCdEfGhIjKl"
)

type fakeOpsBaselineStore struct {
	docs        map[string]*identity.AuthBaseline
	scanErr     error
	writeErr    error
	writeErrUID string
	writes      int
}

func newFakeOpsBaselineStore() *fakeOpsBaselineStore {
	return &fakeOpsBaselineStore{docs: map[string]*identity.AuthBaseline{}}
}

func (s *fakeOpsBaselineStore) ScanAuthBaselines(_ context.Context, after string, limit int) ([]identity.AuthBaselineScanRow, error) {
	if s.scanErr != nil {
		return nil, s.scanErr
	}
	uids := make([]string, 0, len(s.docs))
	for uid := range s.docs {
		if after == "" || uid > after {
			uids = append(uids, uid)
		}
	}
	slices.Sort(uids)
	if len(uids) > limit {
		uids = uids[:limit]
	}
	rows := make([]identity.AuthBaselineScanRow, 0, len(uids))
	for _, uid := range uids {
		rows = append(rows, identity.AuthBaselineScanRow{
			UID:      uid,
			Exists:   true,
			Baseline: s.docs[uid],
		})
	}
	return rows, nil
}

func (s *fakeOpsBaselineStore) SetAuthBaselineIfNotV2(_ context.Context, uid string, b *identity.AuthBaseline) (identity.AuthBaselineTxResult, error) {
	if s.writeErr != nil && (s.writeErrUID == "" || s.writeErrUID == uid) {
		return 0, s.writeErr
	}
	cur, ok := s.docs[uid]
	if !ok {
		return identity.AuthBaselineTxGone, nil
	}
	if cur.IsV2() {
		return identity.AuthBaselineTxAlreadyV2, nil
	}
	cp := *b
	s.docs[uid] = &cp
	s.writes++
	return identity.AuthBaselineTxWrote, nil
}

func (s *fakeOpsBaselineStore) GetProfile(_ context.Context, uid string) (identity.Profile, error) {
	if _, ok := s.docs[uid]; !ok {
		return identity.Profile{}, identity.ErrNotFound
	}
	return identity.Profile{UserID: uid}, nil
}

func (s *fakeOpsBaselineStore) SetAuthBaseline(_ context.Context, uid string, b *identity.AuthBaseline) error {
	if s.writeErr != nil {
		return s.writeErr
	}
	if _, ok := s.docs[uid]; !ok {
		return identity.ErrNotFound
	}
	cp := *b
	s.docs[uid] = &cp
	s.writes++
	return nil
}

type fakeOpsBaselineAuth struct {
	users       map[string]*fbauth.UserRecord
	getUserErr  error
	getUsersErr error
	getUsersN   int
}

func (f *fakeOpsBaselineAuth) GetUser(_ context.Context, uid string) (*fbauth.UserRecord, error) {
	if f.getUserErr != nil {
		return nil, f.getUserErr
	}
	u, ok := f.users[uid]
	if !ok {
		return nil, identity.ErrAuthUserNotFound
	}
	return u, nil
}

func (f *fakeOpsBaselineAuth) GetUsers(_ context.Context, ids []fbauth.UserIdentifier) (*fbauth.GetUsersResult, error) {
	f.getUsersN++
	if f.getUsersErr != nil {
		return nil, f.getUsersErr
	}
	res := &fbauth.GetUsersResult{}
	for _, id := range ids {
		if uID, ok := id.(fbauth.UIDIdentifier); ok {
			if rec, found := f.users[uID.UID]; found {
				res.Users = append(res.Users, rec)
			} else {
				res.NotFound = append(res.NotFound, id)
			}
		}
	}
	return res, nil
}

func runAuthBaseline(st *fakeOpsBaselineStore, auth *fakeOpsBaselineAuth, stdin string, args ...string) (code int, stdout, stderr string, opened bool) {
	var out, errOut bytes.Buffer
	open := func(context.Context, string) (*backends, error) {
		opened = true
		return &backends{
			authBaselineStore:  st,
			authBaselineClient: auth,
			close:              func() {},
		}, nil
	}
	now := func() time.Time { return time.Date(2026, 11, 29, 10, 0, 0, 0, time.UTC) }
	code = run(context.Background(), args, strings.NewReader(stdin), &out, &errOut, open, now)
	return code, out.String(), errOut.String(), opened
}

func TestIdentityAuthBaseline_Usage(t *testing.T) {
	for _, args := range [][]string{
		{"identity", "auth-baseline"},
		{"identity", "auth-baseline", "unknown"},
		{"identity", "auth-baseline", "backfill"}, // no --project
		{"identity", "auth-baseline", "backfill", "--project", "demo-x", "--limit", "-1"},
		{"identity", "auth-baseline", "backfill", "--project", "demo-x", "stray"},
		{"identity", "auth-baseline", "backfill", "--project", "demo-x", "--bogus"},
		{"identity", "auth-baseline", "rebaseline"},                        // no --project
		{"identity", "auth-baseline", "rebaseline", "--project", "demo-x"}, // no --user
		{"identity", "auth-baseline", "rebaseline", "--project", "demo-x", "--user", "bad_uid"},
		{"identity", "auth-baseline", "rebaseline", "--project", "demo-x", "--user", testBLUID1, "--dry-run"},
		{"identity", "auth-baseline", "rebaseline", "--project", "demo-x", "--user", testBLUID1, "stray"},
	} {
		st := newFakeOpsBaselineStore()
		auth := &fakeOpsBaselineAuth{users: map[string]*fbauth.UserRecord{}}
		code, _, _, opened := runAuthBaseline(st, auth, "", args...)
		if code != 2 || opened {
			t.Errorf("%v: code=%d opened=%v, want 2 with nothing opened", args, code, opened)
		}
	}
}

func TestIdentityAuthBaselineBackfill(t *testing.T) {
	keyed1 := keyedAuditUIDHash(t, testBLUID1)
	keyed2 := keyedAuditUIDHash(t, testBLUID2)
	keyed3 := keyedAuditUIDHash(t, testBLUID3)

	const (
		secretEmail = "person.secret@example.com"
		secretSub   = "google-sub-secret-888"
	)

	makeFixtures := func() (*fakeOpsBaselineStore, *fakeOpsBaselineAuth) {
		st := newFakeOpsBaselineStore()
		st.docs[testBLUID1] = nil
		st.docs[testBLUID2] = &identity.AuthBaseline{Subjects: map[string][]string{"google.com": {"old"}}}
		st.docs[testBLUID3] = &identity.AuthBaseline{V: 2, Password: true}
		auth := &fakeOpsBaselineAuth{
			users: map[string]*fbauth.UserRecord{
				testBLUID1: {
					UserInfo:         &fbauth.UserInfo{UID: testBLUID1, Email: secretEmail},
					ProviderUserInfo: []*fbauth.UserInfo{{ProviderID: "google.com", UID: secretSub}},
				},
				testBLUID2: {
					UserInfo:         &fbauth.UserInfo{UID: testBLUID2, Email: secretEmail},
					ProviderUserInfo: []*fbauth.UserInfo{{ProviderID: "password", UID: secretEmail}},
				},
			},
		}
		return st, auth
	}

	// Dry run writes nothing and never prints UIDs or hashes.
	st, auth := makeFixtures()
	cpPath := filepath.Join(t.TempDir(), "bl.checkpoint.json")
	code, out, errOut, _ := runAuthBaseline(st, auth, "", "identity", "auth-baseline", "backfill", "--project", "demo-x", "--dry-run", "--checkpoint", cpPath)
	if code != 0 || st.writes != 0 {
		t.Fatalf("dry-run: code=%d writes=%d stderr=%s", code, st.writes, errOut)
	}
	if _, err := os.Stat(cpPath); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("dry-run must not write checkpoint file, stat err=%v", err)
	}
	if !strings.Contains(out, "would_backfill_absent=1") || !strings.Contains(out, "would_upgrade_v1=1") || !strings.Contains(out, "already_v2=1") {
		t.Errorf("dry-run output = %s", out)
	}
	for _, forbidden := range []string{testBLUID1, testBLUID2, testBLUID3, keyed1, keyed2, keyed3, plainHash(testBLUID1), secretEmail, secretSub} {
		if strings.Contains(out+errOut, forbidden) {
			t.Errorf("backfill output leaked %q:\nstdout=%s\nstderr=%s", forbidden, out, errOut)
		}
	}

	// Resumable run with --limit 1 and --checkpoint, then second run finishes the rest.
	code, out, errOut, _ = runAuthBaseline(st, auth, "", "identity", "auth-baseline", "backfill", "--project", "demo-x", "--checkpoint", cpPath, "--limit", "1")
	if code != 0 || st.writes != 1 || !strings.Contains(out, "reached_limit=true") {
		t.Fatalf("limit=1 run: code=%d writes=%d stdout=%s stderr=%s", code, st.writes, out, errOut)
	}
	rawCP, err := os.ReadFile(cpPath)
	if err != nil {
		t.Fatalf("read checkpoint: %v", err)
	}
	var cp authBaselineCheckpointFile
	if err := json.Unmarshal(rawCP, &cp); err != nil || cp.After != testBLUID1 || cp.State != "limit" {
		t.Fatalf("checkpoint = %+v (err=%v)", cp, err)
	}

	// Wrong project against existing checkpoint is exit 2 before opening.
	code, _, _, opened := runAuthBaseline(st, auth, "", "identity", "auth-baseline", "backfill", "--project", "demo-other", "--checkpoint", cpPath)
	if code != 2 || opened {
		t.Fatalf("mismatched project checkpoint: code=%d opened=%v, want 2/false", code, opened)
	}

	// Resume finishes the remaining 2 users (1 upgraded from v1, 1 already v2).
	code, out, errOut, _ = runAuthBaseline(st, auth, "", "identity", "auth-baseline", "backfill", "--project", "demo-x", "--checkpoint", cpPath)
	if code != 0 || st.writes != 2 || !strings.Contains(out, "upgraded_v1=1") || !strings.Contains(out, "already_v2=1") {
		t.Fatalf("resumed run: code=%d writes=%d stdout=%s stderr=%s", code, st.writes, out, errOut)
	}

	// Idempotent rerun skips all v2 users with 0 Auth calls and 0 writes.
	authBefore := auth.getUsersN
	code, out, errOut, _ = runAuthBaseline(st, auth, "", "identity", "auth-baseline", "backfill", "--project", "demo-x")
	if code != 0 || st.writes != 2 || auth.getUsersN != authBefore || !strings.Contains(out, "already_v2=3") {
		t.Fatalf("idempotent rerun: code=%d writes=%d auth=%d->%d stdout=%s stderr=%s", code, st.writes, authBefore, auth.getUsersN, out, errOut)
	}

	// Error output never leaks raw UID or hash even when store returns an error naming a UID.
	stErr, authErr := makeFixtures()
	stErr.scanErr = errors.New("firestore boom on users/" + testBLUID1)
	code, out, errOut, _ = runAuthBaseline(stErr, authErr, "", "identity", "auth-baseline", "backfill", "--project", "demo-x")
	if code != 1 {
		t.Fatalf("error run code = %d, want 1", code)
	}
	if strings.Contains(out+errOut, testBLUID1) || strings.Contains(out+errOut, keyed1) {
		t.Errorf("error output leaked uid or hash: stdout=%q stderr=%q", out, errOut)
	}

	// Mid-page write failure must NOT advance checkpoint past the failed page; resuming completes remaining users.
	stMid, authMid := makeFixtures()
	stMid.writeErr = errors.New("transient write failure on " + testBLUID2)
	stMid.writeErrUID = testBLUID2
	midCP := filepath.Join(t.TempDir(), "mid.checkpoint.json")
	code, out, errOut, _ = runAuthBaseline(stMid, authMid, "", "identity", "auth-baseline", "backfill", "--project", "demo-x", "--checkpoint", midCP)
	if code != 1 || stMid.writes != 1 {
		t.Fatalf("mid-page failure: code=%d writes=%d stdout=%s stderr=%s", code, stMid.writes, out, errOut)
	}
	if strings.Contains(out+errOut, testBLUID2) {
		t.Errorf("mid-page error leaked raw uid: %q %q", out, errOut)
	}
	rawMidCP, err := os.ReadFile(midCP)
	if err != nil {
		t.Fatalf("read mid checkpoint: %v", err)
	}
	var cpMid authBaselineCheckpointFile
	if err := json.Unmarshal(rawMidCP, &cpMid); err != nil {
		t.Fatalf("decode mid checkpoint: %v", err)
	}
	if cpMid.After != "" || cpMid.State != "failed" {
		t.Fatalf("mid-page checkpoint advanced on failure: %+v, want After='' State='failed'", cpMid)
	}
	// Clear the error and resume: uid1 is now skipped as already_v2, uid2 is upgraded, checkpoint finishes complete.
	stMid.writeErr = nil
	stMid.writeErrUID = ""
	code, out, errOut, _ = runAuthBaseline(stMid, authMid, "", "identity", "auth-baseline", "backfill", "--project", "demo-x", "--checkpoint", midCP)
	if code != 0 || stMid.writes != 2 || !strings.Contains(out, "already_v2=2") || !strings.Contains(out, "upgraded_v1=1") {
		t.Fatalf("resume after mid-page failure: code=%d writes=%d stdout=%s stderr=%s", code, stMid.writes, out, errOut)
	}
	if !stMid.docs[testBLUID2].IsV2() {
		t.Errorf("uid2 not upgraded after resume: %+v", stMid.docs[testBLUID2])
	}

	// Prod requires typed confirmation.
	stProd, authProd := makeFixtures()
	code, _, _, opened = runAuthBaseline(stProd, authProd, "no\n", "identity", "auth-baseline", "backfill", "--project", "dzeroth-prod")
	if code != 1 || opened || stProd.writes != 0 {
		t.Fatalf("prod unconfirmed: code=%d opened=%v writes=%d", code, opened, stProd.writes)
	}
	code, _, errOut, _ = runAuthBaseline(stProd, authProd, "dzeroth-prod\n", "identity", "auth-baseline", "backfill", "--project", "dzeroth-prod")
	if code != 0 || stProd.writes != 2 {
		t.Fatalf("prod confirmed: code=%d writes=%d stderr=%s", code, stProd.writes, errOut)
	}
}

func TestIdentityAuthBaselineRebaseline(t *testing.T) {
	hash := keyedAuditUIDHash(t, testBLUID1)
	const (
		secretEmail = "rebaseline.secret@example.com"
		secretSub   = "apple-sub-secret-777"
	)

	st := newFakeOpsBaselineStore()
	st.docs[testBLUID1] = &identity.AuthBaseline{V: 2, Password: true}
	auth := &fakeOpsBaselineAuth{
		users: map[string]*fbauth.UserRecord{
			testBLUID1: {
				UserInfo: &fbauth.UserInfo{UID: testBLUID1, Email: secretEmail},
				ProviderUserInfo: []*fbauth.UserInfo{
					{ProviderID: "apple.com", UID: secretSub},
				},
			},
		},
	}

	code, out, errOut, _ := runAuthBaseline(st, auth, "", "identity", "auth-baseline", "rebaseline", "--project", "demo-x", "--user", testBLUID1)
	if code != 0 {
		t.Fatalf("rebaseline code=%d stderr=%s", code, errOut)
	}
	wantAudit := "audit: NOTICE identity auth-baseline rebaseline project=demo-x at=2026-11-29T10:00:00Z uid_hash=" + hash + " v=2 providers=apple.com\n"
	if !strings.Contains(out, wantAudit) {
		t.Errorf("stdout = %q, want audit line %q", out, wantAudit)
	}
	for _, forbidden := range []string{testBLUID1, plainHash(testBLUID1), secretEmail, secretSub} {
		if strings.Contains(out+errOut, forbidden) {
			t.Errorf("rebaseline output leaked %q: stdout=%q stderr=%q", forbidden, out, errOut)
		}
	}

	// Missing user -> exit 1.
	code, _, errOut, _ = runAuthBaseline(newFakeOpsBaselineStore(), auth, "", "identity", "auth-baseline", "rebaseline", "--project", "demo-x", "--user", testBLUID1)
	if code != 1 || !strings.Contains(errOut, "no such user") {
		t.Errorf("missing user: code=%d stderr=%q", code, errOut)
	}

	// Missing auth user -> exit 1.
	stNoAuth := newFakeOpsBaselineStore()
	stNoAuth.docs[testBLUID2] = nil
	code, _, errOut, _ = runAuthBaseline(stNoAuth, auth, "", "identity", "auth-baseline", "rebaseline", "--project", "demo-x", "--user", testBLUID2)
	if code != 1 || !strings.Contains(errOut, "no such auth user") {
		t.Errorf("missing auth user: code=%d stderr=%q", code, errOut)
	}

	// Auth error during rebaseline maps cleanly to Unavailable without leaking raw error text.
	stAuthErr := newFakeOpsBaselineStore()
	stAuthErr.docs[testBLUID1] = nil
	authErrClient := &fakeOpsBaselineAuth{getUserErr: errors.New("http 503 for " + testBLUID1)}
	code, out, errOut, _ = runAuthBaseline(stAuthErr, authErrClient, "", "identity", "auth-baseline", "rebaseline", "--project", "demo-x", "--user", testBLUID1)
	if code != 1 || !strings.Contains(errOut, "Unavailable") || strings.Contains(out+errOut, testBLUID1) {
		t.Errorf("rebaseline auth error: code=%d stdout=%q stderr=%q", code, out, errOut)
	}

	// Prod requires typed confirmation.
	stProd := newFakeOpsBaselineStore()
	stProd.docs[testBLUID1] = nil
	code, _, _, opened := runAuthBaseline(stProd, auth, "wrong\n", "identity", "auth-baseline", "rebaseline", "--project", "dzeroth-prod", "--user", testBLUID1)
	if code != 1 || opened || stProd.writes != 0 {
		t.Fatalf("prod unconfirmed: code=%d opened=%v writes=%d", code, opened, stProd.writes)
	}
	code, _, errOut, _ = runAuthBaseline(stProd, auth, "dzeroth-prod\n", "identity", "auth-baseline", "rebaseline", "--project", "dzeroth-prod", "--user", testBLUID1)
	if code != 0 || stProd.writes != 1 {
		t.Fatalf("prod confirmed: code=%d writes=%d stderr=%s", code, stProd.writes, errOut)
	}
}
