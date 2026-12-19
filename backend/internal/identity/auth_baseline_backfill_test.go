package identity

import (
	"archive/zip"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"

	fbauth "firebase.google.com/go/v4/auth"
)

// fakeAuthBaselineClient implements AuthBaselineClient for unit tests.
type fakeAuthBaselineClient struct {
	users       map[string]*fbauth.UserRecord
	getUserErr  error
	getUsersErr error
	getUserN    int
	getUsersN   int
	lastBatch   int
}

func (f *fakeAuthBaselineClient) GetUser(_ context.Context, uid string) (*fbauth.UserRecord, error) {
	f.getUserN++
	if f.getUserErr != nil {
		return nil, f.getUserErr
	}
	u, ok := f.users[uid]
	if !ok {
		return nil, errFakeUserNotFound
	}
	return u, nil
}

func (f *fakeAuthBaselineClient) GetUsers(_ context.Context, identifiers []fbauth.UserIdentifier) (*fbauth.GetUsersResult, error) {
	f.getUsersN++
	f.lastBatch = len(identifiers)
	if f.getUsersErr != nil {
		return nil, f.getUsersErr
	}
	res := &fbauth.GetUsersResult{}
	for _, id := range identifiers {
		uID, ok := id.(fbauth.UIDIdentifier)
		if !ok {
			continue
		}
		if rec, found := f.users[uID.UID]; found {
			res.Users = append(res.Users, rec)
		} else {
			res.NotFound = append(res.NotFound, id)
		}
	}
	return res, nil
}

// fakeAuthBaselineStore implements AuthBaselineStore in memory.
type fakeAuthBaselineStore struct {
	docs        map[string]*AuthBaseline
	scanErr     error
	writeErr    error
	getErr      error
	forceResult map[string]AuthBaselineTxResult
	writes      int
}

func newFakeAuthBaselineStore() *fakeAuthBaselineStore {
	return &fakeAuthBaselineStore{
		docs:        map[string]*AuthBaseline{},
		forceResult: map[string]AuthBaselineTxResult{},
	}
}

func (s *fakeAuthBaselineStore) ScanAuthBaselines(_ context.Context, after string, limit int) ([]AuthBaselineScanRow, error) {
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
	rows := make([]AuthBaselineScanRow, 0, len(uids))
	for _, uid := range uids {
		rows = append(rows, AuthBaselineScanRow{
			UID:      uid,
			Exists:   true,
			Baseline: s.docs[uid],
		})
	}
	return rows, nil
}

func (s *fakeAuthBaselineStore) SetAuthBaselineIfNotV2(_ context.Context, uid string, b *AuthBaseline) (AuthBaselineTxResult, error) {
	if s.writeErr != nil {
		return 0, s.writeErr
	}
	if forced, ok := s.forceResult[uid]; ok {
		return forced, nil
	}
	cur, exists := s.docs[uid]
	if !exists {
		return AuthBaselineTxGone, nil
	}
	if cur.IsV2() {
		return AuthBaselineTxAlreadyV2, nil
	}
	cp := *b
	s.docs[uid] = &cp
	s.writes++
	return AuthBaselineTxWrote, nil
}

func (s *fakeAuthBaselineStore) GetProfile(_ context.Context, uid string) (Profile, error) {
	if s.getErr != nil {
		return Profile{}, s.getErr
	}
	b, exists := s.docs[uid]
	if !exists {
		return Profile{}, ErrNotFound
	}
	return Profile{UserID: uid, AuthBaselineEnc: encodeAuthBaseline(b)}, nil
}

func (s *fakeAuthBaselineStore) SetAuthBaseline(_ context.Context, uid string, b *AuthBaseline) error {
	if s.writeErr != nil {
		return s.writeErr
	}
	if _, exists := s.docs[uid]; !exists {
		return ErrNotFound
	}
	cp := *b
	s.docs[uid] = &cp
	s.writes++
	return nil
}

func TestAuthAdmin_BaselineBackfill_C1C3(t *testing.T) {
	t.Parallel()
	const (
		uid1  = "uidBackfillRawOne1234567890"
		uid2  = "uidBackfillRawTwo1234567890"
		email = "secret.user@example.com"
		subG  = "google-secret-subject-123"
	)

	t.Run("C1 refusals make zero Auth calls", func(t *testing.T) {
		t.Parallel()
		over := make([]AuthBaselineScanRow, maxAuthGetUsersBatch+1)
		for i := range over {
			over[i] = AuthBaselineScanRow{UID: "uid", Exists: true}
		}
		cases := []struct {
			name string
			rows []AuthBaselineScanRow
		}{
			{"empty batch", nil},
			{"batch over 100", over},
			{"missing uid", []AuthBaselineScanRow{{Exists: true}}},
			{"users doc does not exist", []AuthBaselineScanRow{{UID: uid1, Exists: false}}},
			{"already v2 baseline", []AuthBaselineScanRow{{UID: uid1, Exists: true, Baseline: &AuthBaseline{V: 2}}}},
		}
		for _, tc := range cases {
			t.Run(tc.name, func(t *testing.T) {
				t.Parallel()
				logs := &syncBuffer{}
				fc := &fakeAuthBaselineClient{}
				admin := newBaselineAuthAdmin(fc, slog.New(slog.NewJSONHandler(logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
				target, err := admin.baselineBackfillTarget(context.Background(), tc.rows)
				if !errors.Is(err, ErrAuthAdminRefused) || len(target.uids) != 0 {
					t.Fatalf("err=%v target=%+v, want ErrAuthAdminRefused", err, target)
				}
				if fc.getUsersN != 0 {
					t.Fatalf("refusal made %d GetUsers calls", fc.getUsersN)
				}
				out := logs.String()
				if !strings.Contains(out, `"level":"ERROR"`) || !strings.Contains(out, "auth_admin_refused") {
					t.Errorf("expected ERROR auth_admin_refused, got %s", out)
				}
				if strings.Contains(out, uid1) {
					t.Errorf("refusal log leaked raw uid: %s", out)
				}
			})
		}
	})

	t.Run("C3 audit emits one NOTICE per uid with no raw PII", func(t *testing.T) {
		t.Parallel()
		logs := &syncBuffer{}
		fc := &fakeAuthBaselineClient{
			users: map[string]*fbauth.UserRecord{
				uid1: {
					UserInfo:         &fbauth.UserInfo{UID: uid1, Email: email},
					ProviderUserInfo: []*fbauth.UserInfo{{ProviderID: "google.com", UID: subG}},
				},
			},
		}
		admin := newBaselineAuthAdmin(fc, slog.New(slog.NewJSONHandler(logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
		rows := []AuthBaselineScanRow{
			{UID: uid1, Exists: true, Baseline: nil},
			{UID: uid2, Exists: true, Baseline: &AuthBaseline{Subjects: map[string][]string{"google.com": {"old"}}}},
		}
		target, err := admin.baselineBackfillTarget(context.Background(), rows)
		if err != nil {
			t.Fatalf("baselineBackfillTarget: %v", err)
		}
		got, err := admin.getUsersForBackfill(context.Background(), target)
		if err != nil {
			t.Fatalf("getUsersForBackfill: %v", err)
		}
		if len(got) != 1 || got[uid1] == nil {
			t.Fatalf("got = %+v", got)
		}
		lines := logs.records("auth_admin_op")
		if len(lines) != 2 {
			t.Fatalf("audit lines = %d, want 2: %s", len(lines), logs.String())
		}
		outcomes := map[string]int{}
		for _, l := range lines {
			if l["auth_admin_op"] != "get" || l["account_job"] != "baseline_backfill" || l["actor"] != "job" || l["uid_hash"] == "" {
				t.Errorf("unexpected audit fields: %+v", l)
			}
			outcomes[l["outcome"].(string)]++
		}
		if outcomes["ok"] != 1 || outcomes["not_found"] != 1 {
			t.Errorf("outcomes = %v, want ok=1 not_found=1", outcomes)
		}
		all := logs.String()
		for _, raw := range []string{uid1, uid2, email, subG} {
			if strings.Contains(all, raw) {
				t.Errorf("audit log leaked %q: %s", raw, all)
			}
		}
	})
}

func TestAuthAdmin_Rebaseline_C1C3(t *testing.T) {
	t.Parallel()
	const (
		uid   = "uidRebaselineRaw1234567890"
		email = "rebaseline.person@example.com"
		subA  = "apple-secret-sub-999"
	)

	fc := &fakeAuthBaselineClient{
		users: map[string]*fbauth.UserRecord{
			uid: {
				UserInfo:         &fbauth.UserInfo{UID: uid, Email: email},
				ProviderUserInfo: []*fbauth.UserInfo{{ProviderID: "apple.com", UID: subA}},
			},
		},
	}
	newAdmin := func() (*authAdmin, *syncBuffer) {
		logs := &syncBuffer{}
		admin := newBaselineAuthAdmin(fc, slog.New(slog.NewJSONHandler(logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
		admin.notFound = func(err error) bool { return errors.Is(err, errFakeUserNotFound) }
		return admin, logs
	}

	// C1 refusal on empty uid.
	admin, _ := newAdmin()
	if _, err := admin.rebaselineTarget(context.Background(), Profile{}); !errors.Is(err, ErrAuthAdminRefused) {
		t.Fatalf("empty profile err = %v, want ErrAuthAdminRefused", err)
	}

	// Happy path: actor=operator, account_job=baseline_rebaseline, outcome=ok.
	admin, logs := newAdmin()
	target, err := admin.rebaselineTarget(context.Background(), Profile{UserID: uid})
	if err != nil {
		t.Fatalf("rebaselineTarget: %v", err)
	}
	rec, err := admin.getUserForRebaseline(context.Background(), target)
	if err != nil || rec == nil || rec.UID != uid {
		t.Fatalf("getUserForRebaseline = %+v, %v", rec, err)
	}
	lines := logs.records("auth_admin_op")
	if len(lines) != 1 {
		t.Fatalf("audit lines = %d, want 1", len(lines))
	}
	l := lines[0]
	if l["actor"] != "operator" || l["account_job"] != "baseline_rebaseline" || l["auth_admin_op"] != "get" || l["outcome"] != "ok" || l["uid_hash"] == "" {
		t.Errorf("unexpected audit line: %+v", l)
	}
	for _, raw := range []string{uid, email, subA} {
		if strings.Contains(logs.String(), raw) {
			t.Errorf("rebaseline audit leaked %q: %s", raw, logs.String())
		}
	}

	// Not found returns ErrAuthUserNotFound and audits not_found.
	admin, logs = newAdmin()
	missingTarget, _ := admin.rebaselineTarget(context.Background(), Profile{UserID: "uidMissingAuth123456789012"})
	if _, err := admin.getUserForRebaseline(context.Background(), missingTarget); !errors.Is(err, ErrAuthUserNotFound) {
		t.Fatalf("missing auth user err = %v, want ErrAuthUserNotFound", err)
	}
	if lines := logs.records("auth_admin_op"); len(lines) != 1 || lines[0]["outcome"] != "not_found" {
		t.Errorf("missing audit = %+v", lines)
	}
}

func TestBackfillAuthBaselinesPage(t *testing.T) {
	t.Parallel()
	st := newFakeAuthBaselineStore()
	st.docs["u1-absent"] = nil
	st.docs["u2-v1"] = &AuthBaseline{Subjects: map[string][]string{"google.com": {sha256Hex("old-g")}}}
	st.docs["u3-v2"] = &AuthBaseline{V: 2, Password: false, Subjects: map[string][]string{"apple.com": {sha256Hex("keep-a")}}}
	st.docs["u4-noauth"] = nil
	st.docs["u5-race"] = nil
	st.docs["u6-gone"] = nil
	st.forceResult["u5-race"] = AuthBaselineTxAlreadyV2
	st.forceResult["u6-gone"] = AuthBaselineTxGone

	fc := &fakeAuthBaselineClient{
		users: map[string]*fbauth.UserRecord{
			"u1-absent": {
				UserInfo:         &fbauth.UserInfo{UID: "u1-absent"},
				ProviderUserInfo: []*fbauth.UserInfo{{ProviderID: "password", UID: "a@b.com"}},
			},
			"u2-v1": {
				UserInfo: &fbauth.UserInfo{UID: "u2-v1"},
				ProviderUserInfo: []*fbauth.UserInfo{
					{ProviderID: "google.com", UID: "g-sub-2"},
					{ProviderID: "password", UID: "b@b.com"},
				},
			},
			"u5-race": {UserInfo: &fbauth.UserInfo{UID: "u5-race"}},
			"u6-gone": {UserInfo: &fbauth.UserInfo{UID: "u6-gone"}},
		},
	}
	discard := slog.New(slog.NewJSONHandler(io.Discard, nil))

	// Dry run writes nothing.
	dry, err := BackfillAuthBaselinesPage(context.Background(), st, fc, "", AuthBaselineBackfillOptions{DryRun: true, Log: discard})
	if err != nil {
		t.Fatalf("dry-run: %v", err)
	}
	if st.writes != 0 {
		t.Fatalf("dry-run wrote %d times", st.writes)
	}
	if dry.Counts.Scanned != 6 || dry.Counts.AlreadyV2 != 1 || dry.Counts.BackfilledAbsent != 3 || dry.Counts.UpgradedV1 != 1 || dry.Counts.AuthNotFound != 1 {
		t.Fatalf("dry counts = %+v", dry.Counts)
	}
	if fc.lastBatch != 5 {
		t.Fatalf("batch size = %d, want 5 (v2 skipped)", fc.lastBatch)
	}

	// Real run writes only u1-absent and u2-v1; leaves u3-v2 untouched.
	res, err := BackfillAuthBaselinesPage(context.Background(), st, fc, "", AuthBaselineBackfillOptions{Log: discard})
	if err != nil {
		t.Fatalf("backfill: %v", err)
	}
	if res.Counts.Scanned != 6 || res.Counts.AlreadyV2 != 1 || res.Counts.BackfilledAbsent != 1 || res.Counts.UpgradedV1 != 1 ||
		res.Counts.AuthNotFound != 1 || res.Counts.SkippedRace != 1 || res.Counts.Gone != 1 {
		t.Fatalf("real counts = %+v", res.Counts)
	}
	if b1 := st.docs["u1-absent"]; !b1.IsV2() || !b1.Password || len(b1.Subjects) != 0 {
		t.Errorf("u1-absent = %+v", b1)
	}
	if b2 := st.docs["u2-v1"]; !b2.IsV2() || !b2.Password || !reflect.DeepEqual(b2.Subjects["google.com"], []string{sha256Hex("g-sub-2")}) {
		t.Errorf("u2-v1 = %+v", b2)
	}
	if b3 := st.docs["u3-v2"]; !reflect.DeepEqual(b3.Subjects["apple.com"], []string{sha256Hex("keep-a")}) {
		t.Errorf("u3-v2 was modified: %+v", b3)
	}

	// Idempotent rerun when all remaining docs are v2 makes 0 Auth calls and 0 writes.
	delete(st.docs, "u4-noauth")
	delete(st.docs, "u5-race")
	delete(st.docs, "u6-gone")
	callsBefore, writesBefore := fc.getUsersN, st.writes
	again, err := BackfillAuthBaselinesPage(context.Background(), st, fc, "", AuthBaselineBackfillOptions{Log: discard})
	if err != nil {
		t.Fatalf("rerun: %v", err)
	}
	if again.Counts.AlreadyV2 != 3 || fc.getUsersN != callsBefore || st.writes != writesBefore {
		t.Fatalf("rerun = %+v, auth calls %d->%d, writes %d->%d", again.Counts, callsBefore, fc.getUsersN, writesBefore, st.writes)
	}
}

func TestRebaselineUser(t *testing.T) {
	t.Parallel()
	const uid = "uidRebaselineUser123456789"
	st := newFakeAuthBaselineStore()
	st.docs[uid] = &AuthBaseline{V: 2, Password: true}
	fc := &fakeAuthBaselineClient{
		users: map[string]*fbauth.UserRecord{
			uid: {
				UserInfo:         &fbauth.UserInfo{UID: uid},
				ProviderUserInfo: []*fbauth.UserInfo{{ProviderID: "google.com", UID: "g-new"}},
			},
		},
	}
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	discard := slog.New(slog.NewJSONHandler(io.Discard, nil))

	bl, err := RebaselineUser(context.Background(), st, fc, uid, now, discard)
	if err != nil {
		t.Fatalf("RebaselineUser: %v", err)
	}
	if !bl.IsV2() || bl.Password || !reflect.DeepEqual(bl.Subjects["google.com"], []string{sha256Hex("g-new")}) {
		t.Errorf("rebaselined = %+v", bl)
	}
	if bl.ConfirmedAt == nil || !bl.ConfirmedAt.Equal(now) {
		t.Errorf("ConfirmedAt = %v, want %v", bl.ConfirmedAt, now)
	}

	// Missing profile -> ErrNotFound, 0 Auth calls.
	before := fc.getUserN
	if _, err := RebaselineUser(context.Background(), st, fc, "uidAbsentProfile1234567890", now, discard); !errors.Is(err, ErrNotFound) {
		t.Fatalf("missing profile err = %v, want ErrNotFound", err)
	}
	if fc.getUserN != before {
		t.Error("missing profile must not call Auth GetUser")
	}
}

func TestExport_AccountSignInMethodsConfirmed(t *testing.T) {
	t.Parallel()
	const (
		uid   = "u-exp-bl"
		subG  = "g-secret-subject-export"
		subA  = "a-secret-subject-export"
		email = "exp@example.com"
	)
	confirmedAt := time.Date(2026, 11, 28, 18, 0, 0, 0, time.UTC)

	h := newHarness(t)
	p := h.seedActive(uid, "Alice")
	p.AuthBaselineEnc = encodeAuthBaseline(&AuthBaseline{
		V:           2,
		Password:    true,
		Subjects:    map[string][]string{"google.com": {sha256Hex(subG)}, "apple.com": {sha256Hex(subA)}},
		ConfirmedAt: &confirmedAt,
	})
	h.repo.seed(p)
	h.auth.users[uid] = &fbauth.UserRecord{
		UserInfo:         &fbauth.UserInfo{UID: uid, Email: email},
		EmailVerified:    true,
		ProviderUserInfo: []*fbauth.UserInfo{{ProviderID: "google.com"}, {ProviderID: "apple.com"}, {ProviderID: "password"}},
	}

	// JSON export
	var jsonBuf bytes.Buffer
	if err := h.l.composeExport(context.Background(), &jsonBuf, ExportFormatJSON, h.l.stamp(), p, exportTarget{uid: uid}); err != nil {
		t.Fatalf("composeExport: %v", err)
	}
	rawJSON := jsonBuf.String()
	for _, forbidden := range []string{subG, subA, sha256Hex(subG), sha256Hex(subA), sha256Hex(subG)[:16]} {
		if strings.Contains(rawJSON, forbidden) {
			t.Fatalf("JSON export leaked subject or hash %q: %s", forbidden, rawJSON)
		}
	}
	var env struct {
		Account struct {
			SignInMethodsConfirmed []string   `json:"signInMethodsConfirmed"`
			ConfirmedAt            *time.Time `json:"confirmedAt"`
		} `json:"account"`
	}
	if err := json.Unmarshal(jsonBuf.Bytes(), &env); err != nil {
		t.Fatalf("unmarshal json export: %v", err)
	}
	wantProvs := []string{"apple.com", "google.com", "password"}
	if !reflect.DeepEqual(env.Account.SignInMethodsConfirmed, wantProvs) {
		t.Errorf("JSON signInMethodsConfirmed = %v, want %v", env.Account.SignInMethodsConfirmed, wantProvs)
	}
	if env.Account.ConfirmedAt == nil || !env.Account.ConfirmedAt.Equal(confirmedAt) {
		t.Errorf("JSON confirmedAt = %v, want %v", env.Account.ConfirmedAt, confirmedAt)
	}

	// ZIP export
	var zipBuf bytes.Buffer
	if err := h.l.composeExport(context.Background(), &zipBuf, ExportFormatZIP, h.l.stamp(), p, exportTarget{uid: uid}); err != nil {
		t.Fatalf("composeExport zip: %v", err)
	}
	zr, err := zip.NewReader(bytes.NewReader(zipBuf.Bytes()), int64(zipBuf.Len()))
	if err != nil {
		t.Fatalf("zip.NewReader: %v", err)
	}
	var accountBytes []byte
	for _, f := range zr.File {
		if f.Name == "account.json" {
			rc, err := f.Open()
			if err != nil {
				t.Fatal(err)
			}
			accountBytes, err = io.ReadAll(rc)
			_ = rc.Close()
			if err != nil {
				t.Fatal(err)
			}
		}
	}
	if len(accountBytes) == 0 {
		t.Fatal("account.json missing from ZIP export")
	}
	for _, forbidden := range []string{subG, subA, sha256Hex(subG), sha256Hex(subA)} {
		if strings.Contains(string(accountBytes), forbidden) {
			t.Fatalf("ZIP export leaked subject or hash %q", forbidden)
		}
	}
	var zipAccount struct {
		SignInMethodsConfirmed []string   `json:"signInMethodsConfirmed"`
		ConfirmedAt            *time.Time `json:"confirmedAt"`
	}
	if err := json.Unmarshal(accountBytes, &zipAccount); err != nil {
		t.Fatalf("unmarshal zip account.json: %v", err)
	}
	if !reflect.DeepEqual(zipAccount.SignInMethodsConfirmed, wantProvs) {
		t.Errorf("ZIP signInMethodsConfirmed = %v, want %v", zipAccount.SignInMethodsConfirmed, wantProvs)
	}
	if zipAccount.ConfirmedAt == nil || !zipAccount.ConfirmedAt.Equal(confirmedAt) {
		t.Errorf("ZIP confirmedAt = %v, want %v", zipAccount.ConfirmedAt, confirmedAt)
	}
}
