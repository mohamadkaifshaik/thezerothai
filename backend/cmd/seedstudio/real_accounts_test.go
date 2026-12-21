package main

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"testing"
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

// An account the vault holds without a password gets one, pushed to Firebase.
func TestEnsureFirebaseUserPushesAMissingPassword(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	f.addUser("u1", "a@example.com", "unknown")
	seedVaultAccount(t, v, "u1", "")

	if _, err := NewAuthManager(v).EnsureFirebaseUser(context.Background(), v.ActiveProfile(),
		AccountRow{AccountKey: "acc01", Email: "a@example.com", Handle: "h", DisplayName: "D"}); err != nil {
		t.Fatal(err)
	}
	acc, _ := v.GetAccount(EnvEmulator, "acc01")
	if acc.Password == "" || len(f.updates) != 1 || f.updates[0]["password"] != acc.Password {
		t.Fatalf("vault password %q, updates %v: want a new password pushed to Firebase", acc.Password, f.updates)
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
	return srv, srv.Handler()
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

	if rec := postJSON(t, h, "/api/accounts/password", `{"accountKey":"acc01","password":"longenough1"}`); rec.Code != http.StatusOK {
		t.Fatalf("set password: %d %s", rec.Code, rec.Body.String())
	}
	acc, _ = v.GetAccount(EnvEmulator, "acc01")
	if f.updateCount() != 1 || f.updates[0]["password"] != "longenough1" || acc.Password != "longenough1" || acc.IDToken != "" {
		t.Fatalf("updates %v, vault %+v: want both on the new password and no cached token", f.updates, acc)
	}
}

func TestSetPasswordRefusesAShortPassword(t *testing.T) {
	f := newFakeFirebase(t)
	v := newEmulatorVault(t, f)
	f.addUser("u1", "a@example.com", "vault-pw")
	seedVaultAccount(t, v, "u1", "vault-pw")
	_, h := newServerWithVault(t, v)

	if rec := postJSON(t, h, "/api/accounts/password", `{"accountKey":"acc01","password":"1234567"}`); rec.Code != http.StatusBadRequest {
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

	if rec := postJSON(t, h, "/api/accounts/password", `{"accountKey":"acc01","password":"longenough1"}`); rec.Code != http.StatusBadGateway || f.updateCount() != 1 {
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

	if rec := postJSON(t, h, "/api/accounts/password", `{"accountKey":"acc01","password":"longenough1"}`); rec.Code != http.StatusForbidden {
		t.Fatalf("locked prod: %d, want 403", rec.Code)
	}
	if acc, _ := v.GetAccount(EnvProd, "acc01"); f.updateCount() != 0 || acc.Password != "vault-pw" {
		t.Fatal("a locked prod password changed")
	}
}
