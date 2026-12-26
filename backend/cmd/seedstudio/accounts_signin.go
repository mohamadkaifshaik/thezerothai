package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"time"

	fbauth "firebase.google.com/go/v4/auth"
)

// The seed accounts are the founder's real accounts, used daily in the app. These handlers give the founder what
// signing in there takes: the account's email and password, and a way to change the password in Firebase and the
// vault together, so the app and Seed Studio keep agreeing.

// minPasswordLength is the app's password rule (app/lib/features/auth/presentation/widgets/email_password_form.dart).
const minPasswordLength = 8

// SetPassword sets accountKey's password in Firebase first and then in the vault, dropping the cached ID token. If
// Firebase refuses, the vault keeps the old password, so both still agree.
func (a *AuthManager) SetPassword(ctx context.Context, prof EnvProfile, accountKey, password string) error {
	acc, ok := a.vault.GetAccount(prof.Name, accountKey)
	if !ok {
		return fmt.Errorf("account %q not found in %s", accountKey, prof.Name)
	}
	if acc.UID == "" {
		return fmt.Errorf("account %q is not provisioned in %s yet; sync the Accounts tab first", accountKey, prof.Name)
	}
	client, err := a.authClient(ctx, prof)
	if err != nil {
		return err
	}
	if _, err := client.UpdateUser(ctx, acc.UID, (&fbauth.UserToUpdate{}).Password(password)); err != nil {
		return fmt.Errorf("update firebase password of %s: %w", acc.Email, err)
	}
	acc.Password = password
	acc.IDToken = ""
	acc.TokenExpiry = time.Time{}
	return a.vault.UpsertAccount(prof.Name, acc)
}

// handleSignInDetails is POST /api/accounts/signin {"accountKey"}: the account's email and password in the active
// environment. Behind the prod lock when prod is active; never logged.
func (s *Server) handleSignInDetails(w http.ResponseWriter, r *http.Request) {
	prof, ok := s.requireWriteUnlocked(w)
	if !ok {
		return
	}
	var body struct {
		AccountKey string `json:"accountKey"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	acc, found, secErr := s.vault.GetAccountWithSecret(prof.Name, body.AccountKey)
	if secErr != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"error": secErr.Error()})
		return
	}
	if !found {
		writeJSON(w, http.StatusNotFound, map[string]any{"error": fmt.Sprintf("account %q not found in %s", body.AccountKey, prof.Name)})
		return
	}
	if acc.Password == "" && (acc.PasswordStored || acc.UID != "") {
		writeJSON(w, http.StatusConflict, map[string]any{
			"error": fmt.Sprintf("password for %q is missing from this machine's OS keychain; restore keychain access or use Set password", body.AccountKey),
		})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"accountKey": acc.AccountKey, "email": acc.Email, "password": acc.Password})
}

// handleSetPassword is POST /api/accounts/password {"accountKey","password"}: a prod-locked write.
func (s *Server) handleSetPassword(w http.ResponseWriter, r *http.Request) {
	prof, ok := s.requireWriteUnlocked(w)
	if !ok {
		return
	}
	var body struct {
		AccountKey string `json:"accountKey"`
		Password   string `json:"password"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	if len([]rune(body.Password)) < minPasswordLength {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": fmt.Sprintf("Use at least %d characters (the app's rule).", minPasswordLength)})
		return
	}
	acc, found := s.vault.GetAccount(prof.Name, body.AccountKey)
	if !found {
		writeJSON(w, http.StatusNotFound, map[string]any{"error": fmt.Sprintf("account %q not found in %s", body.AccountKey, prof.Name)})
		return
	}
	if acc.UID == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "This account is not provisioned yet; sync the Accounts tab first."})
		return
	}
	if err := s.auth.SetPassword(r.Context(), prof, body.AccountKey, body.Password); err != nil {
		writeJSON(w, http.StatusBadGateway, map[string]any{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}
