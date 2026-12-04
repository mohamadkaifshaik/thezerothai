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

const (
	testBrandUID    = "uidBrandAbCdEfGhIjKlMnOpQr"
	testBrandHandle = "AcmeFoods"
)

// fakeBrandStore is identity's users/{uid} (one account) and handles/{lower} behind the brand commands' seams.
type fakeBrandStore struct {
	exists      bool
	status      identity.AccountStatus
	verified    bool
	handle      string
	displayName string
	writeErr    error

	resolved []string // the handleLower of every ResolveHandle call
	sets     int      // SetBrandVerified calls
	writes   int      // SetBrandVerified calls that changed the document
}

func newBrandStore() *fakeBrandStore {
	return &fakeBrandStore{exists: true, status: identity.AccountStatusActive, handle: testBrandHandle, displayName: "Acme Foods"}
}

func (f *fakeBrandStore) ResolveHandle(_ context.Context, handleLower string) (string, error) {
	f.resolved = append(f.resolved, handleLower)
	if f.exists && handleLower == strings.ToLower(f.handle) {
		return testBrandUID, nil
	}
	return "", identity.ErrNotFound
}

func (f *fakeBrandStore) profile(_ context.Context, uid string) (identity.Profile, error) {
	if !f.exists || uid != testBrandUID {
		return identity.Profile{}, identity.ErrNotFound
	}
	return identity.Profile{UserID: uid, Handle: f.handle, HandleLower: strings.ToLower(f.handle), DisplayName: f.displayName,
		Status: f.status, Verified: f.verified}, nil
}

func (f *fakeBrandStore) SetBrandVerified(_ context.Context, uid string, verified bool) (bool, error) {
	f.sets++
	if f.writeErr != nil {
		return false, f.writeErr
	}
	if !f.exists || uid != testBrandUID {
		return false, identity.ErrNotFound
	}
	if verified && f.status != identity.AccountStatusActive {
		return false, identity.ErrStatusConflict
	}
	if f.verified == verified {
		return false, nil
	}
	f.verified = verified
	f.writes++
	return true, nil
}

func runBrand(f *fakeBrandStore, stdin string, args ...string) (code int, stdout, stderr string, opened bool) {
	var out, errOut bytes.Buffer
	open := func(context.Context, string) (*backends, error) {
		opened = true
		return &backends{profile: f.profile, brandVerifier: f, handles: f, close: func() {}}, nil
	}
	now := func() time.Time { return time.Date(2026, 12, 4, 9, 30, 0, 0, time.UTC) }
	code = run(context.Background(), append([]string{"identity"}, args...), strings.NewReader(stdin), &out, &errOut, open, now)
	return code, out.String(), errOut.String(), opened
}

// noUID fails the test when an output names the raw uid or its unkeyed hash (the audit line carries only the keyed uid_hash).
func noUID(t *testing.T, outputs ...string) {
	t.Helper()
	for _, s := range outputs {
		if strings.Contains(s, testBrandUID) || strings.Contains(s, plainHash(testBrandUID)) {
			t.Errorf("output names the uid or its plain hash: %q", s)
		}
	}
}

// TestBrandVerify_Usage: every malformed invocation is exit 2 before anything is opened; --reason is required.
func TestBrandVerify_Usage(t *testing.T) {
	for _, args := range [][]string{
		{"brand-verify", "--project", "demo-x", "--uid", testBrandUID},                                      // no --reason
		{"brand-verify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "  "},                    // blank --reason
		{"brand-unverify", "--project", "demo-x", "--handle", "acme", "--yes"},                              // no --reason
		{"brand-verify", "--uid", testBrandUID, "--reason", "checked"},                                      // no --project
		{"brand-verify", "--project", "demo-x", "--reason", "checked"},                                      // neither --uid nor --handle
		{"brand-verify", "--project", "demo-x", "--uid", testBrandUID, "--handle", "acme", "--reason", "x"}, // both
		{"brand-verify", "--project", "demo-x", "--uid", "bad_uid", "--reason", "checked"},                  // malformed uid
		{"brand-verify", "--project", "demo-x", "--handle", "@", "--reason", "checked"},                     // empty handle
		{"brand-verify", "--project", "demo-x", "--handle", "a/b", "--reason", "checked"},                   // not a handle
		{"brand-verify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "checked", "stray"},
		{"brand-verify", "--project", "demo-x", "--user", testBrandUID, "--reason", "checked"}, // --user is not this command's
	} {
		f := newBrandStore()
		code, _, errOut, opened := runBrand(f, "", args...)
		if code != 2 || opened || f.sets != 0 {
			t.Errorf("%v: code %d, opened %v, sets %d; want 2 with nothing opened", args, code, opened, f.sets)
		}
		if !strings.Contains(strings.Join(args, " "), "--reason") && !strings.Contains(errOut, "--reason") {
			t.Errorf("%v: stderr %q does not name --reason", args, errOut)
		}
	}
}

// TestBrandVerify_SetsVerifiedWithAudit: brand-verify --yes writes verified=true and prints a fixed-shape audit line with the
// keyed uid_hash, the action and the reason (quoted), never the uid; the success message says the tick follows within a minute.
func TestBrandVerify_SetsVerifiedWithAudit(t *testing.T) {
	hash := keyedAuditUIDHash(t, testBrandUID)
	f := newBrandStore()
	code, out, errOut, _ := runBrand(f, "", "brand-verify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "domain + DNS checked", "--yes")
	if code != 0 {
		t.Fatalf("code %d, stderr %s", code, errOut)
	}
	if !f.verified || f.writes != 1 {
		t.Fatalf("verified %v after %d writes; want true after 1", f.verified, f.writes)
	}
	wantAudit := `audit: NOTICE identity brand-verify project=demo-x at=2026-12-04T09:30:00Z uid_hash=` + hash + ` action=verify wrote=true reason="domain + DNS checked"` + "\n"
	if !strings.Contains(out, wantAudit) {
		t.Errorf("stdout = %q, want the audit line %q", out, wantAudit)
	}
	if !strings.Contains(out, "within a minute") {
		t.Errorf("stdout = %q, want the cache note (the tick updates within a minute)", out)
	}
	noUID(t, out, errOut)
}

// TestBrandUnverify_Clears: brand-unverify --yes writes verified=false, audit action=unverify.
func TestBrandUnverify_Clears(t *testing.T) {
	hash := keyedAuditUIDHash(t, testBrandUID)
	f := newBrandStore()
	f.verified = true
	code, out, errOut, _ := runBrand(f, "", "brand-unverify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "brand sold", "--yes")
	if code != 0 {
		t.Fatalf("code %d, stderr %s", code, errOut)
	}
	if f.verified || f.writes != 1 {
		t.Fatalf("verified %v after %d writes; want false after 1", f.verified, f.writes)
	}
	if want := "uid_hash=" + hash + ` action=unverify wrote=true reason="brand sold"`; !strings.Contains(out, want) {
		t.Errorf("stdout = %q, want %q", out, want)
	}
	noUID(t, out, errOut)
}

// TestBrandVerify_HandleResolves: --handle strips a leading @ and resolves the lowercased handle (identity's handleLower) to
// its uid, which is what gets written.
func TestBrandVerify_HandleResolves(t *testing.T) {
	keyedAuditUIDHash(t, testBrandUID)
	for _, h := range []string{"@AcmeFoods", "acmefoods", "ACMEFOODS"} {
		f := newBrandStore()
		code, out, errOut, _ := runBrand(f, "", "brand-verify", "--project", "demo-x", "--handle", h, "--reason", "checked", "--yes")
		if code != 0 || !f.verified || f.writes != 1 {
			t.Errorf("%s: code %d, verified %v, writes %d, stderr %s", h, code, f.verified, f.writes, errOut)
		}
		if len(f.resolved) != 1 || f.resolved[0] != "acmefoods" {
			t.Errorf("%s: resolved %q, want [acmefoods]", h, f.resolved)
		}
		noUID(t, out, errOut)
	}
}

// TestBrandVerify_UnknownAccount: an unknown uid or handle is exit 1 and nothing is written.
func TestBrandVerify_UnknownAccount(t *testing.T) {
	for _, args := range [][]string{
		{"brand-verify", "--project", "demo-x", "--uid", "uidNobodyAbCdEfGhIjKlMnOpQ", "--reason", "checked", "--yes"},
		{"brand-verify", "--project", "demo-x", "--handle", "@nobody", "--reason", "checked", "--yes"},
		{"brand-unverify", "--project", "demo-x", "--handle", "nobody", "--reason", "checked", "--yes"},
	} {
		f := newBrandStore()
		code, out, errOut, _ := runBrand(f, "", args...)
		if code != 1 || f.writes != 0 || f.sets != 0 {
			t.Errorf("%v: code %d, sets %d, writes %d; want 1 with nothing written", args, code, f.sets, f.writes)
		}
		if !strings.Contains(errOut, "no such account") || !strings.Contains(errOut, "nothing written") {
			t.Errorf("%v: stderr %q", args, errOut)
		}
		if strings.Contains(out, "audit:") {
			t.Errorf("%v: audit line printed for a failure: %q", args, out)
		}
	}
	// A missing document at write time (deleted between the read and the write) is the same failure.
	f := newBrandStore()
	f.writeErr = identity.ErrNotFound
	code, _, errOut, _ := runBrand(f, "", "brand-verify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "checked", "--yes")
	if code != 1 || !strings.Contains(errOut, "no such account") {
		t.Errorf("gone at write: code %d, stderr %q", code, errOut)
	}
	f = newBrandStore()
	f.writeErr = errors.New("boom")
	code, _, errOut, _ = runBrand(f, "", "brand-verify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "checked", "--yes")
	if code != 1 || !strings.Contains(errOut, "boom") {
		t.Errorf("write failure: code %d, stderr %q", code, errOut)
	}
}

// TestBrandVerify_PreviewWithoutYes: without --yes the command prints the account's handle, display name and the action,
// says to re-run with --yes, and writes nothing (exit 0).
func TestBrandVerify_PreviewWithoutYes(t *testing.T) {
	for _, tc := range []struct {
		cmd      string
		verified bool
		action   string
	}{
		{"brand-verify", false, "verify"},
		{"brand-unverify", true, "unverify"},
	} {
		f := newBrandStore()
		f.verified = tc.verified
		code, out, errOut, _ := runBrand(f, "", tc.cmd, "--project", "demo-x", "--handle", "@acmefoods", "--reason", "checked")
		if code != 0 || f.sets != 0 || f.verified != tc.verified {
			t.Errorf("%s: code %d, sets %d, verified %v; want 0 with nothing written (stderr %s)", tc.cmd, code, f.sets, f.verified, errOut)
		}
		for _, want := range []string{"@AcmeFoods", "Acme Foods", "would " + tc.action, "re-run with --yes"} {
			if !strings.Contains(out, want) {
				t.Errorf("%s: stdout %q, want %q", tc.cmd, out, want)
			}
		}
		if strings.Contains(out, "audit:") {
			t.Errorf("%s: a preview printed an audit line: %q", tc.cmd, out)
		}
	}
}

// TestBrandVerify_RefusesInactive: a SUSPENDED or DELETING account is not verified (exit 1, nothing written), with or
// without --yes. Unverifying one is allowed: a fake brand that was suspended must not get its tick back on restore.
func TestBrandVerify_RefusesInactive(t *testing.T) {
	keyedAuditUIDHash(t, testBrandUID)
	for _, st := range []identity.AccountStatus{identity.AccountStatusSuspended, identity.AccountStatusDeleting} {
		for _, yes := range []bool{false, true} {
			f := newBrandStore()
			f.status = st
			args := []string{"brand-verify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "checked"}
			if yes {
				args = append(args, "--yes")
			}
			code, _, errOut, _ := runBrand(f, "", args...)
			if code != 1 || f.sets != 0 || f.verified {
				t.Errorf("status %d yes=%v: code %d, sets %d, verified %v; want 1 with nothing written", st, yes, code, f.sets, f.verified)
			}
			if !strings.Contains(errOut, "not ACTIVE") {
				t.Errorf("status %d: stderr %q", st, errOut)
			}
		}
	}
	// The status re-checked inside the write's transaction (suspended between the read and the write) is the same refusal.
	f := newBrandStore()
	f.writeErr = identity.ErrStatusConflict
	code, _, errOut, _ := runBrand(f, "", "brand-verify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "checked", "--yes")
	if code != 1 || !strings.Contains(errOut, "not ACTIVE") {
		t.Errorf("suspended at write: code %d, stderr %q", code, errOut)
	}

	f = newBrandStore()
	f.status = identity.AccountStatusSuspended
	f.verified = true
	code, _, errOut, _ = runBrand(f, "", "brand-unverify", "--project", "demo-x", "--uid", testBrandUID, "--reason", "fake brand", "--yes")
	if code != 0 || f.verified {
		t.Errorf("unverify suspended: code %d, verified %v, stderr %q; want 0 and cleared", code, f.verified, errOut)
	}
}

// TestBrandVerify_Idempotent: verifying a verified account (or unverifying an unverified one) succeeds, writes nothing and
// says so, with wrote=false in the audit line.
func TestBrandVerify_Idempotent(t *testing.T) {
	keyedAuditUIDHash(t, testBrandUID)
	for _, tc := range []struct {
		cmd      string
		verified bool
		say      string
	}{
		{"brand-verify", true, "already verified"},
		{"brand-unverify", false, "not verified"},
	} {
		for _, yes := range []bool{false, true} {
			f := newBrandStore()
			f.verified = tc.verified
			args := []string{tc.cmd, "--project", "demo-x", "--uid", testBrandUID, "--reason", "checked"}
			if yes {
				args = append(args, "--yes")
			}
			code, out, errOut, _ := runBrand(f, "", args...)
			if code != 0 || f.writes != 0 || f.verified != tc.verified {
				t.Errorf("%s yes=%v: code %d, writes %d; want 0 with nothing written (stderr %s)", tc.cmd, yes, code, f.writes, errOut)
			}
			if !strings.Contains(out, tc.say) || !strings.Contains(out, "nothing written") {
				t.Errorf("%s yes=%v: stdout %q, want %q and nothing written", tc.cmd, yes, out, tc.say)
			}
			if yes && !strings.Contains(out, "wrote=false") {
				t.Errorf("%s: stdout %q, want an audit line with wrote=false", tc.cmd, out)
			}
		}
	}
}

// TestBrandVerify_ProdConfirmation: a -prod project needs the typed confirmation before the write.
func TestBrandVerify_ProdConfirmation(t *testing.T) {
	keyedAuditUIDHash(t, testBrandUID)
	f := newBrandStore()
	code, _, _, _ := runBrand(f, "nope\n", "brand-verify", "--project", "dzeroth-prod", "--uid", testBrandUID, "--reason", "checked", "--yes")
	if code != 1 || f.sets != 0 {
		t.Errorf("prod without confirmation: code %d, sets %d", code, f.sets)
	}
	code, _, _, _ = runBrand(f, "dzeroth-prod\n", "brand-verify", "--project", "dzeroth-prod", "--uid", testBrandUID, "--reason", "checked", "--yes")
	if code != 0 || f.writes != 1 {
		t.Errorf("prod with confirmation: code %d, writes %d", code, f.writes)
	}
}
