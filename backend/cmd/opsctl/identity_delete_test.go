package main

import (
	"bytes"
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

var testDeleteNow = time.Date(2027, 1, 2, 9, 30, 0, 0, time.UTC)

// fakeDeletionStore is the brand fake's one account plus identity's BeginDeletion over it.
type fakeDeletionStore struct {
	*fakeBrandStore
	requestedAt time.Time
	err         error
	calls       int
	at          time.Time
}

func (f *fakeDeletionStore) BeginDeletion(_ context.Context, uid string, now time.Time) (identity.DeletionStart, error) {
	f.calls++
	if f.err != nil {
		return identity.DeletionStart{}, f.err
	}
	replay := !f.requestedAt.IsZero()
	if !replay {
		f.requestedAt, f.at, f.status = now, now, identity.AccountStatusDeleting
	}
	return identity.DeletionStart{Profile: identity.Profile{UserID: uid, DeletionRequestedAt: f.requestedAt}, Replay: replay}, nil
}

func runDelete(f *fakeDeletionStore, stdin string, args ...string) (code int, stdout, stderr string, opened bool) {
	var out, errOut bytes.Buffer
	open := func(context.Context, string) (*backends, error) {
		opened = true
		return &backends{profile: f.profile, handles: f, deletions: f, close: func() {}}, nil
	}
	args = append([]string{"identity", "delete-account"}, args...)
	code = run(context.Background(), args, strings.NewReader(stdin), &out, &errOut, open, func() time.Time { return testDeleteNow })
	return code, out.String(), errOut.String(), opened
}

// TestIdentityDeleteAccount_Usage: every malformed invocation is exit 2 before anything is opened.
func TestIdentityDeleteAccount_Usage(t *testing.T) {
	for _, args := range [][]string{
		{},
		{"--uid", testBrandUID, "--reason", "r"}, // no --project
		{"--project", "demo-x", "--reason", "r"}, // no account
		{"--project", "demo-x", "--uid", testBrandUID, "--handle", testBrandHandle, "--reason", "r"}, // both
		{"--project", "demo-x", "--uid", "bad_uid", "--reason", "r"},                                 // malformed uid
		{"--project", "demo-x", "--handle", "@", "--reason", "r"},                                    // empty handle
		{"--project", "demo-x", "--handle", "a/b", "--reason", "r"},                                  // not a handle
		{"--project", "demo-x", "--uid", testBrandUID},                                               // no --reason
		{"--project", "demo-x", "--uid", testBrandUID, "--reason", "  ", "--yes"},                    // blank --reason
		{"--project", "demo-x", "--uid", testBrandUID, "--reason", "r", "stray"},                     // stray argument
		{"--project", "demo-x", "--uid", testBrandUID, "--reason", "r", "--dry-run"},                 // unknown flag
	} {
		f := &fakeDeletionStore{fakeBrandStore: newBrandStore()}
		code, _, _, opened := runDelete(f, "", args...)
		if code != 2 || opened || f.calls != 0 {
			t.Errorf("%v: code %d, opened %v, calls %d; want 2 with nothing opened", args, code, opened, f.calls)
		}
	}
}

// TestIdentityDeleteAccount: without --yes nothing is written; with it the deletion starts at the current time, whatever
// the account's status was; a repeat reports the first request and writes nothing; the audit line never names the uid.
func TestIdentityDeleteAccount(t *testing.T) {
	f := &fakeDeletionStore{fakeBrandStore: newBrandStore()}
	f.status = identity.AccountStatusSuspended
	args := []string{"--project", "demo-x", "--handle", "@" + testBrandHandle, "--reason", "request 14"}

	code, out, errOut, _ := runDelete(f, "", args...)
	if code != 0 || f.calls != 0 || !strings.Contains(out, "@"+testBrandHandle) || !strings.Contains(out, "SUSPENDED") || !strings.Contains(out, "nothing written") {
		t.Fatalf("preview: code %d, calls %d, stdout %q, stderr %q", code, f.calls, out, errOut)
	}

	code, out, errOut, _ = runDelete(f, "", append(args, "--yes")...)
	if code != 0 || f.calls != 1 || !f.at.Equal(testDeleteNow) || !strings.Contains(out, "deletion started") {
		t.Fatalf("delete: code %d, calls %d, at %v, stdout %q, stderr %q", code, f.calls, f.at, out, errOut)
	}
	wantAudit := "audit: NOTICE identity delete-account project=demo-x at=2027-01-02T09:30:00Z uid_hash=" + keyedAuditUIDHash(t, testBrandUID) +
		" requested_at=2027-01-02T09:30:00Z wrote="
	code, out, _, _ = runDelete(f, "", append(args, "--yes")...)
	if code != 0 || !strings.Contains(out, "already being deleted since 2027-01-02T09:30:00Z") || !strings.Contains(out, wantAudit+"false reason=\"request 14\"\n") {
		t.Errorf("repeat: code %d, stdout %q; want the audit line %q", code, out, wantAudit)
	}

	f = &fakeDeletionStore{fakeBrandStore: newBrandStore()}
	_, out, errOut, _ = runDelete(f, "", "--project", "demo-x", "--uid", testBrandUID, "--reason", "request 14", "--yes")
	if !strings.Contains(out, wantAudit+"true reason=\"request 14\"\n") {
		t.Errorf("stdout = %q, want the audit line %q", out, wantAudit)
	}
	if strings.Contains(out+errOut, testBrandUID) || strings.Contains(out+errOut, plainHash(testBrandUID)) {
		t.Errorf("output names the uid or its plain hash: %q %q", out, errOut)
	}
}

// TestIdentityDeleteAccount_Refusals: an unknown account and a failed write are exit 1, and a prod project needs the typed
// confirmation before anything is written.
func TestIdentityDeleteAccount_Refusals(t *testing.T) {
	gone := &fakeDeletionStore{fakeBrandStore: &fakeBrandStore{}}
	for _, who := range [][]string{{"--handle", "nobody"}, {"--uid", testBrandUID}} {
		code, _, errOut, _ := runDelete(gone, "", append(who, "--project", "demo-x", "--reason", "r", "--yes")...)
		if code != 1 || gone.calls != 0 || !strings.Contains(errOut, "no such account") {
			t.Errorf("%v: code %d, calls %d, stderr %q", who, code, gone.calls, errOut)
		}
	}

	failing := &fakeDeletionStore{fakeBrandStore: newBrandStore(), err: errors.New("boom")}
	code, out, errOut, _ := runDelete(failing, "", "--project", "demo-x", "--uid", testBrandUID, "--reason", "r", "--yes")
	if code != 1 || !strings.Contains(errOut, "boom") || strings.Contains(out, "audit:") {
		t.Errorf("failure: code %d, stdout %q, stderr %q", code, out, errOut)
	}

	f := &fakeDeletionStore{fakeBrandStore: newBrandStore()}
	prod := []string{"--project", "dzeroth-prod", "--uid", testBrandUID, "--reason", "r", "--yes"}
	if code, _, _, _ = runDelete(f, "nope\n", prod...); code != 1 || f.calls != 0 {
		t.Errorf("prod without confirmation: code %d, calls %d", code, f.calls)
	}
	if code, _, _, _ = runDelete(f, "dzeroth-prod\n", prod...); code != 0 || f.calls != 1 {
		t.Errorf("prod with confirmation: code %d, calls %d", code, f.calls)
	}
}
