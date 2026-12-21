package main

import (
	"context"
	"errors"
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
