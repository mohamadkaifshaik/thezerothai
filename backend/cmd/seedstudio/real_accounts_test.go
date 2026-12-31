package main

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// The seed accounts are the founder's real accounts, used daily in the app: Seed Studio must not undo what is
// changed there (docs/superpowers/specs/2026-12-21-seed-accounts-as-real-accounts.md).

func seedVaultAccount(t *testing.T, v *Vault, uid, password string) {
	t.Helper()
	if err := v.UpsertAccount(EnvEmulator, VaultAccount{AccountKey: "acc01", Email: "a@example.com", UID: uid, Password: password, Handle: "h"}); err != nil {
		t.Fatal(err)
	}
}

// An existing account's password is never pushed on sync (a password changed in the app stays).
func TestEnsureFirebaseUserKeepsAnExistingPassword(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	f.addUser("u1", "a@example.com", "changed-in-app")
	seedVaultAccount(t, v, "u1", "vault-pw")

	if _, err := NewAuthManager(v).EnsureFirebaseUser(context.Background(), v.ActiveProfile(),
		AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D"}); err != nil {
		t.Fatal(err)
	}
	if len(f.updates) != 1 {
		t.Fatalf("updates = %d, want 1", len(f.updates))
	}
	if _, ok := f.updates[0]["password"]; ok {
		t.Fatalf("the sync pushed a password onto an existing account: %v", f.updates[0])
	}
}

// An unprovisioned vault entry (no UID yet) without a password gets one generated and creates the Firebase user,
// whereas an already-provisioned account (non-empty UID) whose password is missing from the OS keychain is refused
// instead of having its Firebase password silently overwritten.
func TestEnsureFirebaseUserPushesAMissingPassword(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	seedVaultAccount(t, v, "", "")

	if _, err := NewAuthManager(v).EnsureFirebaseUser(context.Background(), v.ActiveProfile(),
		AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D"}); err != nil {
		t.Fatal(err)
	}
	acc, _ := v.GetAccount(EnvEmulator, "acc01")
	if acc.Password == "" || acc.UID == "" {
		t.Fatalf("unprovisioned account got uid=%q password=%q, want generated password + UID", acc.UID, acc.Password)
	}
}

// Sign-in refused for the password: the error says what happened and how to fix it.
func TestGetIDTokenExplainsAChangedPassword(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	f.addUser("u1", "a@example.com", "new-from-app")
	seedVaultAccount(t, v, "u1", "old")

	_, _, err := NewAuthManager(v).GetIDToken(context.Background(), v.ActiveProfile(), "acc01")
	if !errors.Is(err, errPasswordChanged) || !strings.Contains(err.Error(), "Set password") {
		t.Fatalf("err = %v, want errPasswordChanged pointing at Set password", err)
	}
}

// newServerWithVault is newTestServer over a given vault (its queue in a temp dir).
func newServerWithVault(t *testing.T, v *Vault) (*Server, http.Handler) {
	t.Helper()
	q, err := OpenDripQueue(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	auth := NewAuthManager(v)
	srv := NewServer(v, auth, q, NewRunner(v, auth, q))
	return srv, authedHandler{Handler: srv.Handler(), token: srv.SessionToken()}
}

func TestSignInDetailsReturnsTheVaultCredentials(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	seedVaultAccount(t, v, "u1", "vault-pw")
	_, h := newServerWithVault(t, v)

	rec := postJSON(t, h, "/api/accounts/signin", `{"accountKey":"acc01"}`)
	var got struct{ AccountKey, Email, Password string }
	if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil || rec.Code != http.StatusOK {
		t.Fatalf("signin: %d %s %v", rec.Code, rec.Body.String(), err)
	}
	if got.Email != "a@example.com" || got.Password != "vault-pw" || got.AccountKey != "acc01" {
		t.Fatalf("signin = %+v", got)
	}
	if rec := postJSON(t, h, "/api/accounts/signin", `{"accountKey":"nope"}`); rec.Code != http.StatusNotFound {
		t.Fatalf("unknown key: %d, want 404", rec.Code)
	}
	if body := getJSON(t, h, "/api/accounts").Body.String(); strings.Contains(body, "vault-pw") {
		t.Fatalf("GET /api/accounts leaks the password: %s", body)
	}
}

func TestSetPasswordUpdatesFirebaseThenTheVault(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	f.addUser("u1", "a@example.com", "vault-pw")
	seedVaultAccount(t, v, "u1", "vault-pw")
	acc, _ := v.GetAccount(EnvEmulator, "acc01")
	acc.IDToken = "cached"
	_ = v.UpsertAccount(EnvEmulator, acc)
	_, h := newServerWithVault(t, v)

	if rec := postJSON(t, h, "/api/accounts/password", `{"accountKey":"acc01","password":"long enough now"}`); rec.Code != http.StatusOK {
		t.Fatalf("set password: %d %s", rec.Code, rec.Body.String())
	}
	acc, _ = v.GetAccount(EnvEmulator, "acc01")
	if f.updateCount() != 1 || f.updates[0]["password"] != "long enough now" || acc.Password != "long enough now" || acc.IDToken != "" {
		t.Fatalf("updates %v, vault %+v: want both on the new password and no cached token", f.updates, acc)
	}
}

func TestSetPasswordRefusesAShortPassword(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	f.addUser("u1", "a@example.com", "vault-pw")
	seedVaultAccount(t, v, "u1", "vault-pw")
	_, h := newServerWithVault(t, v)

	if rec := postJSON(t, h, "/api/accounts/password", `{"accountKey":"acc01","password":"12345678901234"}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("short password: %d, want 400", rec.Code)
	}
	if acc, _ := v.GetAccount(EnvEmulator, "acc01"); f.updateCount() != 0 || acc.Password != "vault-pw" {
		t.Fatalf("a short password changed something: updates %d, vault %q", f.updateCount(), acc.Password)
	}
}

func TestSetPasswordKeepsTheVaultWhenFirebaseFails(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	f.addUser("u1", "a@example.com", "vault-pw")
	f.updateStatus = http.StatusInternalServerError
	seedVaultAccount(t, v, "u1", "vault-pw")
	_, h := newServerWithVault(t, v)

	if rec := postJSON(t, h, "/api/accounts/password", `{"accountKey":"acc01","password":"long enough now"}`); rec.Code != http.StatusBadGateway || f.updateCount() != 1 {
		t.Fatalf("set password: %d (firebase updates %d), want 502 after one refused update", rec.Code, f.updateCount())
	}
	if acc, _ := v.GetAccount(EnvEmulator, "acc01"); acc.Password != "vault-pw" {
		t.Fatalf("vault password = %q, want the old one", acc.Password)
	}
}

func TestSetPasswordNeedsProdUnlocked(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	if err := v.UpsertAccount(EnvProd, VaultAccount{AccountKey: "acc01", Email: "a@example.com", UID: "u1", Password: "vault-pw"}); err != nil {
		t.Fatal(err)
	}
	_ = v.SetEnv(EnvProd, nil, "")
	_, h := newServerWithVault(t, v)

	if rec := postJSON(t, h, "/api/accounts/password", `{"accountKey":"acc01","password":"long enough now"}`); rec.Code != http.StatusForbidden {
		t.Fatalf("locked prod: %d, want 403", rec.Code)
	}
	if acc, _ := v.GetAccount(EnvProd, "acc01"); f.updateCount() != 0 || acc.Password != "vault-pw" {
		t.Fatal("a locked prod password changed")
	}
}

// newSyncRunner is a Runner on an emulator vault whose Auth emulator is f and whose API is a fakeIdentity.
func newSyncRunner(t *testing.T, f *fakeFirebase) (*Runner, *Vault, *fakeIdentity) {
	t.Helper()
	v := newEmulatorVault(t, f)
	api := newFakeIdentity(t)
	pointAPIAt(t, v, api)
	q, err := OpenDripQueue(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	return NewRunner(v, NewAuthManager(v), q), v, api
}

// An account the vault already holds keeps the profile edited in the app: no avatar upload, no UpdateProfile.
func TestSyncAccountKeepsAnExistingProfile(t *testing.T) {
	f := newFakeFirebase(t)
	r, v, api := newSyncRunner(t, f)
	f.addUser("u1", "a@example.com", "vault-pw")
	seedVaultAccount(t, v, "u1", "vault-pw")
	media := t.TempDir()
	if err := os.WriteFile(filepath.Join(media, "a.jpg"), []byte("jpeg"), 0o600); err != nil {
		t.Fatal(err)
	}

	row := AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D", Bio: "new bio", AvatarFile: "a.jpg"}
	kept, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, media, false)
	if err != nil {
		t.Fatalf("syncAccount: %v (an avatar upload was attempted?)", err)
	}
	if !kept {
		t.Fatal("profileKept = false for an existing account")
	}
	if n := api.updates(); n != 0 {
		t.Fatalf("UpdateProfile calls = %d, want 0", n)
	}
}

// Overwrite profiles replaces an existing account's profile from the sheet.
func TestSyncAccountOverwritesWhenAsked(t *testing.T) {
	f := newFakeFirebase(t)
	r, v, api := newSyncRunner(t, f)
	f.addUser("u1", "a@example.com", "vault-pw")
	seedVaultAccount(t, v, "u1", "vault-pw")

	row := AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D", Bio: "new bio"}
	kept, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, t.TempDir(), true)
	if err != nil {
		t.Fatal(err)
	}
	if kept {
		t.Fatal("profileKept = true although overwrite was asked")
	}
	if n := api.updates(); n != 1 {
		t.Fatalf("UpdateProfile calls = %d, want 1", n)
	}
}

// A new account gets its profile from the sheet.
func TestSyncAccountFillsANewProfile(t *testing.T) {
	f := newFakeFirebase(t)
	r, v, api := newSyncRunner(t, f)

	row := AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D", Bio: "new bio"}
	kept, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, t.TempDir(), false)
	if err != nil {
		t.Fatal(err)
	}
	if kept {
		t.Fatal("profileKept = true for a new account")
	}
	if row.UID == "" {
		t.Fatal("the account was not created")
	}
	if n := api.updates(); n != 1 {
		t.Fatalf("UpdateProfile calls = %d, want 1", n)
	}
}

// A first sync that created the account but failed before its profile was written (here: a missing avatar file)
// leaves the profile to fill: the retry fills it, as for any account the sync creates.
func TestSyncAccountFillsTheProfileAfterAFailedFirstSync(t *testing.T) {
	f := newFakeFirebase(t)
	r, v, api := newSyncRunner(t, f)
	media := t.TempDir()

	row := AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D", Bio: "new bio", AvatarFile: "missing.jpg"}
	if _, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, media, false); err == nil {
		t.Fatal("first sync: want the missing avatar to fail it")
	}

	row = AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D", Bio: "new bio"}
	kept, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, media, false)
	if err != nil {
		t.Fatal(err)
	}
	if kept || api.updates() != 1 {
		t.Fatalf("retry: profileKept = %v, UpdateProfile calls = %d; want false, 1", kept, api.updates())
	}

	// Filled once, the profile is the founder's: the next sync keeps it.
	if kept, err = r.syncAccount(context.Background(), v.ActiveProfile(), &row, media, false); err != nil || !kept {
		t.Fatalf("third sync: profileKept = %v, err = %v; want true, nil", kept, err)
	}
}

// An account deleted in Firebase but still in the vault is created again, and gets its profile.
func TestSyncAccountFillsARecreatedAccount(t *testing.T) {
	f := newFakeFirebase(t)
	r, v, api := newSyncRunner(t, f)
	seedVaultAccount(t, v, "u-gone", "vault-pw")

	row := AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D", Bio: "new bio"}
	kept, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, t.TempDir(), false)
	if err != nil {
		t.Fatal(err)
	}
	if kept || api.updates() != 1 {
		t.Fatalf("profileKept = %v, UpdateProfile calls = %d; want false, 1", kept, api.updates())
	}
}

// The app's password change ends the account's other sessions, so the API refuses Seed Studio's cached ID token
// (UNAUTHENTICATED) long before it expires. The refused token is dropped: the next try signs in again and explains
// that the password changed outside Seed Studio, instead of failing with the same token for up to an hour.
func TestRefusedTokenIsDroppedSoTheNextTryExplains(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	api := newFakeIdentity(t)
	api.refuseAuth = true
	pointAPIAt(t, v, api)
	f.addUser("u1", "a@example.com", "changed-in-app")
	if err := v.UpsertAccount(EnvEmulator, VaultAccount{AccountKey: "acc01", Email: "a@example.com", UID: "u1",
		Password: "vault-pw", IDToken: "cut-token", TokenExpiry: time.Now().Add(time.Hour)}); err != nil {
		t.Fatal(err)
	}
	am := NewAuthManager(v)
	pc, err := am.ClientFor(context.Background(), v.ActiveProfile(), "acc01")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := pc.Identity.UpdateProfile(context.Background(), connect.NewRequest(&identityv1.UpdateProfileRequest{})); connect.CodeOf(err) != connect.CodeUnauthenticated {
		t.Fatalf("UpdateProfile: %v, want UNAUTHENTICATED", err)
	}
	if acc, _ := v.GetAccount(EnvEmulator, "acc01"); acc.IDToken != "" {
		t.Fatal("the refused ID token is still cached")
	}
	if _, _, err := am.GetIDToken(context.Background(), v.ActiveProfile(), "acc01"); !errors.Is(err, errPasswordChanged) {
		t.Fatalf("next try: %v, want errPasswordChanged", err)
	}
}

// A profile that could not be written is an error, and the next sync writes it. It used to be reported as synced, with an
// empty bio and no picture, whenever the row had a location or a website.
func TestSyncAccountReportsAProfileItCouldNotWrite(t *testing.T) {
	f := newFakeFirebase(t)
	r, v, api := newSyncRunner(t, f)
	busy := connect.NewError(connect.CodeUnavailable, errors.New("try again later"))
	api.updateErrs = []error{busy, busy}

	row := AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D", Bio: "bio", Website: "https://dzeroth.com"}
	if _, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, t.TempDir(), false); err == nil {
		t.Fatal("the profile was not written, but the sync says it was")
	}
	api.updateErrs = nil
	if kept, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, t.TempDir(), false); err != nil || kept {
		t.Fatalf("second sync: profileKept = %v, err = %v; want the profile written now", kept, err)
	}
}

// With location and website turned off on the server, the bio still goes through, under its own idempotency key.
func TestSyncAccountWritesTheBioWhereProfileExtrasAreOff(t *testing.T) {
	f := newFakeFirebase(t)
	r, v, api := newSyncRunner(t, f)
	api.updateErrs = []error{apierr.ToConnect(flags.DisabledError().WithMeta("feature", "profile_extras"))}

	row := AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D", Bio: "bio", Website: "https://dzeroth.com"}
	if _, err := r.syncAccount(context.Background(), v.ActiveProfile(), &row, t.TempDir(), false); err != nil {
		t.Fatal(err)
	}
	if len(api.profileUpdates) != 2 {
		t.Fatalf("UpdateProfile calls = %d, want 2", len(api.profileUpdates))
	}
	first, second := api.profileUpdates[0], api.profileUpdates[1]
	if second.GetBio() != "bio" || second.Website != nil || second.IdempotencyKey == first.IdempotencyKey {
		t.Fatalf("retry = %v, want only the bio, under another key than %s", second, first.IdempotencyKey)
	}
}
