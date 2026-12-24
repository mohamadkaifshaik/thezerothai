package main

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestMain(m *testing.M) {
	// Unit tests run in headless Linux CI without a D-Bus Secret Service daemon, so OpenVault uses
	// a fresh in-memory SecretStore per vault instance.
	newDefaultSecretStore = func() SecretStore { return NewMemorySecretStore() }
	os.Exit(m.Run())
}

func postJSONWithToken(t *testing.T, h http.Handler, tok, path, body string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, path, strings.NewReader(body))
	req.Host = "127.0.0.1:4100"
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Sec-Fetch-Site", "same-origin")
	if tok != "" {
		req.Header.Set(sessionTokenHeader, tok)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func getJSONWithToken(t *testing.T, h http.Handler, tok, path string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, path, nil)
	req.Host = "127.0.0.1:4100"
	if tok != "" {
		req.Header.Set(sessionTokenHeader, tok)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

// failingSecretStore simulates an unavailable OS keychain for migration safety tests.
type failingSecretStore struct {
	err error
}

func (f failingSecretStore) Get(_, _ string) (string, error) { return "", f.err }
func (f failingSecretStore) Set(_, _, _ string) error        { return f.err }
func (f failingSecretStore) Delete(_, _ string) error        { return f.err }

func TestSecretsStoredInKeychainNotVaultJSON(t *testing.T) {
	dir := t.TempDir()
	store := NewMemorySecretStore()

	v, err := OpenVaultWithSecrets(dir, store)
	if err != nil {
		t.Fatal(err)
	}
	if err := v.UpsertAccount(EnvProd, VaultAccount{
		AccountKey: "acc01",
		Email:      "founder@example.com",
		Password:   "super-secret-pw-123",
		UID:        "uid-prod-1",
	}); err != nil {
		t.Fatal(err)
	}
	_, profiles, _ := v.Profiles()
	prod := profiles[EnvProd]
	prod.WebAPIKey = "AIzaTestWebKey12345"
	prod.AppCheckAppID = "1:123:web:abc"
	prod.AppCheckDebugToken = "debug-token-secret-uuid"
	if err := v.SetEnv(EnvProd, &prod, ""); err != nil {
		t.Fatal(err)
	}

	raw, err := os.ReadFile(filepath.Join(dir, "vault.json"))
	if err != nil {
		t.Fatal(err)
	}
	text := string(raw)
	if strings.Contains(text, "super-secret-pw-123") {
		t.Fatalf("vault.json leaked account password:\n%s", text)
	}
	if strings.Contains(text, "debug-token-secret-uuid") {
		t.Fatalf("vault.json leaked App Check debug token:\n%s", text)
	}
	if strings.Contains(text, `"password"`) || strings.Contains(text, `"appCheckDebugToken"`) {
		t.Fatalf("vault.json still serializes secret JSON keys:\n%s", text)
	}

	// Reopen against the same SecretStore: both secrets are restored from the store.
	v2, err := OpenVaultWithSecrets(dir, store)
	if err != nil {
		t.Fatal(err)
	}
	acc, ok := v2.GetAccount(EnvProd, "acc01")
	if !ok || acc.Password != "super-secret-pw-123" {
		t.Fatalf("reopened GetAccount = %+v (ok=%v), want password from SecretStore", acc, ok)
	}
	if got := v2.ActiveProfile().AppCheckDebugToken; got != "debug-token-secret-uuid" {
		t.Fatalf("reopened ActiveProfile.AppCheckDebugToken = %q, want debug-token-secret-uuid", got)
	}

	// RemoveAccount deletes the account password from the store.
	if err := v2.RemoveAccount(EnvProd, "acc01"); err != nil {
		t.Fatal(err)
	}
	if _, err := store.Get(keyringService, accountPasswordKey(EnvProd, "acc01")); !errors.Is(err, ErrSecretNotFound) {
		t.Fatalf("password still in SecretStore after RemoveAccount: err=%v", err)
	}

	// ResetEnv deletes env account passwords while preserving profile App Check debug token.
	if err := v2.UpsertAccount(EnvDev, VaultAccount{AccountKey: "d1", Email: "d@e.com", Password: "dev-pw-secret"}); err != nil {
		t.Fatal(err)
	}
	devProf := profiles[EnvDev]
	devProf.AppCheckDebugToken = "dev-debug-token"
	if err := v2.SetEnv(EnvDev, &devProf, ""); err != nil {
		t.Fatal(err)
	}
	if err := v2.ResetEnv(EnvDev); err != nil {
		t.Fatal(err)
	}
	if _, err := store.Get(keyringService, accountPasswordKey(EnvDev, "d1")); !errors.Is(err, ErrSecretNotFound) {
		t.Fatalf("dev password still in SecretStore after ResetEnv: err=%v", err)
	}
	if got, err := v2.GetAppCheckDebugToken(EnvDev); err != nil || got != "dev-debug-token" {
		t.Fatalf("ResetEnv wiped dev AppCheckDebugToken: got=%q err=%v", got, err)
	}
}

func TestLegacyVaultMigrationToKeychainAndWipeAfterSuccess(t *testing.T) {
	dir := t.TempDir()
	vaultPath := filepath.Join(dir, "vault.json")
	legacyJSON := `{
  "activeEnv": "prod",
  "profiles": {
    "prod": {
      "name": "prod",
      "apiUrl": "https://dzeroth.com/api",
      "projectId": "dzeroth-prod",
      "webApiKey": "AIzaLegacyWebKey",
      "appCheckAppId": "1:999:web:xyz",
      "appCheckDebugToken": "legacy-debug-secret",
      "clientHeader": "web/1",
      "paceMillis": 500
    }
  },
  "accounts": {
    "prod": {
      "acc01": {
        "accountKey": "acc01",
        "email": "a@example.com",
        "password": "legacy-plaintext-password",
        "uid": "u-legacy"
      }
    }
  }
}`
	if err := os.WriteFile(vaultPath, []byte(legacyJSON), 0o600); err != nil {
		t.Fatal(err)
	}

	// 1. If keychain write fails, OpenVaultWithSecrets returns an error and leaves vault.json UNTOUCHED.
	if _, err := OpenVaultWithSecrets(dir, failingSecretStore{err: errors.New("keychain locked")}); err == nil {
		t.Fatal("expected error when keychain write fails during migration")
	}
	rawAfterFail, err := os.ReadFile(vaultPath)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(rawAfterFail), "legacy-plaintext-password") || !strings.Contains(string(rawAfterFail), "legacy-debug-secret") {
		t.Fatalf("failed migration wiped plaintext secrets from vault.json:\n%s", string(rawAfterFail))
	}

	// 2. With a working keychain, migration stores secrets and wipes plaintext from vault.json.
	store := NewMemorySecretStore()
	v, err := OpenVaultWithSecrets(dir, store)
	if err != nil {
		t.Fatalf("migration failed: %v", err)
	}
	acc, ok := v.GetAccount(EnvProd, "acc01")
	if !ok || acc.Password != "legacy-plaintext-password" {
		t.Fatalf("migrated account = %+v (ok=%v)", acc, ok)
	}
	if got := v.ActiveProfile().AppCheckDebugToken; got != "legacy-debug-secret" {
		t.Fatalf("migrated AppCheckDebugToken = %q", got)
	}
	rawAfterOK, err := os.ReadFile(vaultPath)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(rawAfterOK), "legacy-plaintext-password") || strings.Contains(string(rawAfterOK), "legacy-debug-secret") {
		t.Fatalf("vault.json still contains plaintext after migration:\n%s", string(rawAfterOK))
	}
}

func TestSessionTokenRequiredOnEveryAPIEndpoint(t *testing.T) {
	srv, _, _, h := newTestServer(t)
	tok := srv.SessionToken()
	if len(tok) < 32 {
		t.Fatalf("session token too short: %q", tok)
	}

	// Static UI assets load without token so the browser can bootstrap from #token=...
	for _, path := range []string{"/", "/app.js", "/styles.css"} {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		req.Host = "127.0.0.1:4100"
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("GET %s without token = %d, want 200", path, rec.Code)
		}
	}

	// Every /api/* route rejects missing or wrong token with 401.
	endpoints := []struct {
		method string
		path   string
		body   string
	}{
		{http.MethodGet, "/api/state", ""},
		{http.MethodGet, "/api/template", ""},
		{http.MethodGet, "/api/excel/export", ""},
		{http.MethodGet, "/api/accounts", ""},
		{http.MethodGet, "/api/queue", ""},
		{http.MethodGet, "/api/dev/allowlist", ""},
		{http.MethodGet, "/api/reset/preview", ""},
		{http.MethodGet, "/api/excel/sync/status", ""},
		{http.MethodPost, "/api/env", `{"activeEnv":"dev"}`},
		{http.MethodPost, "/api/prod/confirm", `{"projectId":"dzeroth-prod"}`},
		{http.MethodPost, "/api/accounts/signin", `{"accountKey":"acc01"}`},
		{http.MethodPost, "/api/compose/post", `{"accountKey":"acc01","text":"hi"}`},
	}
	for _, ep := range endpoints {
		for _, hdr := range []string{"", "wrong-token", tok[:len(tok)-1] + "X"} {
			req := httptest.NewRequest(ep.method, ep.path, strings.NewReader(ep.body))
			req.Host = "127.0.0.1:4100"
			if ep.method == http.MethodPost {
				req.Header.Set("Content-Type", "application/json")
				req.Header.Set("Sec-Fetch-Site", "same-origin")
			}
			if hdr != "" {
				req.Header.Set(sessionTokenHeader, hdr)
			}
			rec := httptest.NewRecorder()
			h.ServeHTTP(rec, req)
			if rec.Code != http.StatusUnauthorized {
				t.Fatalf("%s %s (token=%q): got %d, want 401 (%s)", ep.method, ep.path, hdr, rec.Code, rec.Body.String())
			}
		}
	}

	// With the valid token, /api/state and /api/template succeed.
	for _, path := range []string{"/api/state", "/api/template"} {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		req.Host = "127.0.0.1:4100"
		req.Header.Set(sessionTokenHeader, tok)
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("GET %s with valid token = %d, want 200", path, rec.Code)
		}
	}
}

func TestSignInDetailsRequiresProdUnlockWhenProdActive(t *testing.T) {
	srv, v, _, h := newTestServer(t)
	if err := v.UpsertAccount(EnvProd, VaultAccount{
		AccountKey: "acc01",
		Email:      "founder@example.com",
		Password:   "prod-secret-pw",
		UID:        "u-prod-1",
	}); err != nil {
		t.Fatal(err)
	}
	if err := v.SetEnv(EnvProd, nil, ""); err != nil {
		t.Fatal(err)
	}

	// Locked prod -> 403 and no password leak.
	rec := postJSONWithToken(t, h, srv.SessionToken(), "/api/accounts/signin", `{"accountKey":"acc01"}`)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("locked prod /api/accounts/signin = %d %s, want 403", rec.Code, rec.Body.String())
	}
	if strings.Contains(rec.Body.String(), "prod-secret-pw") {
		t.Fatal("locked prod /api/accounts/signin leaked password")
	}

	// Unlock prod -> 200 with email & password.
	if rec := postJSONWithToken(t, h, srv.SessionToken(), "/api/prod/confirm", `{"projectId":"dzeroth-prod"}`); rec.Code != http.StatusOK {
		t.Fatalf("confirm prod = %d %s", rec.Code, rec.Body.String())
	}
	rec = postJSONWithToken(t, h, srv.SessionToken(), "/api/accounts/signin", `{"accountKey":"acc01"}`)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "prod-secret-pw") {
		t.Fatalf("unlocked prod /api/accounts/signin = %d %s", rec.Code, rec.Body.String())
	}
}

func TestStateRedactsKeysAndSetEnvPreservesBlankSecrets(t *testing.T) {
	srv, v, _, h := newTestServer(t)
	tok := srv.SessionToken()

	// Save Web API key + App Check debug token via POST /api/env.
	rec := postJSONWithToken(t, h, tok, "/api/env", `{
		"activeEnv": "prod",
		"profile": {
			"name": "prod",
			"apiUrl": "https://dzeroth.com/api",
			"projectId": "dzeroth-prod",
			"webApiKey": "AIzaProdWebApiKeySecret",
			"appCheckAppId": "1:555:web:777",
			"appCheckDebugToken": "uuid-debug-token-secret",
			"clientHeader": "web/1",
			"paceMillis": 500
		}
	}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("POST /api/env = %d %s", rec.Code, rec.Body.String())
	}

	// /api/state (and POST /api/env's state response) must NEVER expose webApiKey or appCheckDebugToken.
	for _, body := range []string{rec.Body.String(), getJSONWithToken(t, h, tok, "/api/state").Body.String()} {
		if strings.Contains(body, "AIzaProdWebApiKeySecret") || strings.Contains(body, "uuid-debug-token-secret") {
			t.Fatalf("state response leaked key/token:\n%s", body)
		}
		if strings.Contains(body, `"webApiKey"`) || strings.Contains(body, `"appCheckDebugToken"`) {
			t.Fatalf("state response included secret field names:\n%s", body)
		}
		var parsed struct {
			Profiles map[string]struct {
				HasWebAPIKey          bool `json:"hasWebApiKey"`
				HasAppCheckDebugToken bool `json:"hasAppCheckDebugToken"`
			} `json:"profiles"`
		}
		if err := json.Unmarshal([]byte(body), &parsed); err != nil {
			t.Fatal(err)
		}
		if !parsed.Profiles["prod"].HasWebAPIKey || !parsed.Profiles["prod"].HasAppCheckDebugToken {
			t.Fatalf("expected presence flags true for prod, got %+v", parsed.Profiles["prod"])
		}
	}

	// Updating Settings with blank webApiKey and blank appCheckDebugToken preserves both stored values.
	rec2 := postJSONWithToken(t, h, tok, "/api/env", `{
		"activeEnv": "prod",
		"profile": {
			"name": "prod",
			"apiUrl": "https://dzeroth.com/api",
			"projectId": "dzeroth-prod",
			"webApiKey": "",
			"appCheckAppId": "1:555:web:777",
			"appCheckDebugToken": "",
			"clientHeader": "web/1",
			"paceMillis": 750
		}
	}`)
	if rec2.Code != http.StatusOK {
		t.Fatalf("second POST /api/env = %d %s", rec2.Code, rec2.Body.String())
	}
	prof := v.ActiveProfile()
	if prof.PaceMillis != 750 {
		t.Fatalf("PaceMillis = %d, want 750", prof.PaceMillis)
	}
	if prof.WebAPIKey != "AIzaProdWebApiKeySecret" {
		t.Fatalf("blank webApiKey overwrote stored key: got %q", prof.WebAPIKey)
	}
	if prof.AppCheckDebugToken != "uuid-debug-token-secret" {
		t.Fatalf("blank appCheckDebugToken overwrote stored token: got %q", prof.AppCheckDebugToken)
	}
}

type failingReadSecretStore struct {
	inner SecretStore
	err   error
}

func (f failingReadSecretStore) Get(_, _ string) (string, error) { return "", f.err }
func (f failingReadSecretStore) Set(svc, user, val string) error { return f.inner.Set(svc, user, val) }
func (f failingReadSecretStore) Delete(svc, user string) error   { return f.inner.Delete(svc, user) }

func TestKeychainReadFailureHaltsSyncWithoutResettingPassword(t *testing.T) {
	f := newFakeFirebase(t)
	f.addUser("u1", "a@example.com", "real-prod-password")

	dir := t.TempDir()
	store := NewMemorySecretStore()
	v1, err := OpenVaultWithSecrets(dir, store)
	if err != nil {
		t.Fatal(err)
	}
	_, profiles, _ := v1.Profiles()
	emu := profiles[EnvEmulator]
	emu.AuthEmulatorURL = f.URL()
	if err := v1.SetEnv(EnvEmulator, &emu, ""); err != nil {
		t.Fatal(err)
	}
	if err := v1.UpsertAccount(EnvEmulator, VaultAccount{
		AccountKey: "acc01",
		Email:      "a@example.com",
		Password:   "real-prod-password",
		UID:        "u1",
		Handle:     "h",
	}); err != nil {
		t.Fatal(err)
	}

	// Reopen the vault against a keychain that errors on Get (e.g., locked OS keychain).
	vLocked, err := OpenVaultWithSecrets(dir, failingReadSecretStore{
		inner: store,
		err:   errors.New("keychain is locked"),
	})
	if err != nil {
		t.Fatal(err)
	}
	auth := NewAuthManager(vLocked)

	if _, err := auth.EnsureFirebaseUser(context.Background(), vLocked.ActiveProfile(), AccountRow{
		AccountKey:  "acc01",
		Email:       "a@example.com",
		Handle:      "h",
		DisplayName: "D",
	}); err == nil || !strings.Contains(err.Error(), "keychain") {
		t.Fatalf("EnsureFirebaseUser err = %v, want keychain error", err)
	}
	if len(f.updates) != 0 {
		t.Fatalf("EnsureFirebaseUser pushed %d Firebase updates despite unreadable keychain: %v", len(f.updates), f.updates)
	}

	if _, _, err := auth.GetIDToken(context.Background(), vLocked.ActiveProfile(), "acc01"); err == nil || !strings.Contains(err.Error(), "keychain") {
		t.Fatalf("GetIDToken err = %v, want keychain error", err)
	}

	_, h := newServerWithVault(t, vLocked)
	rec := postJSON(t, h, "/api/accounts/signin", `{"accountKey":"acc01"}`)
	if rec.Code != http.StatusInternalServerError || !strings.Contains(rec.Body.String(), "keychain") {
		t.Fatalf("signin with locked keychain = %d %s, want 500 mentioning keychain", rec.Code, rec.Body.String())
	}
}

func TestMissingStoredPasswordHaltsSyncWithoutResettingPassword(t *testing.T) {
	f := newFakeFirebase(t)
	f.addUser("u1", "a@example.com", "real-prod-password")

	dir := t.TempDir()
	store := NewMemorySecretStore()
	v1, err := OpenVaultWithSecrets(dir, store)
	if err != nil {
		t.Fatal(err)
	}
	_, profiles, _ := v1.Profiles()
	emu := profiles[EnvEmulator]
	emu.AuthEmulatorURL = f.URL()
	if err := v1.SetEnv(EnvEmulator, &emu, ""); err != nil {
		t.Fatal(err)
	}
	if err := v1.UpsertAccount(EnvEmulator, VaultAccount{
		AccountKey: "acc01",
		Email:      "a@example.com",
		Password:   "real-prod-password",
		UID:        "u1",
		Handle:     "h",
	}); err != nil {
		t.Fatal(err)
	}

	// Reopen vault.json against an empty keychain (e.g., copied vault.json onto another machine):
	// PasswordStored is true, so ErrSecretNotFound must halt sync instead of pushing a new password.
	vMissing, err := OpenVaultWithSecrets(dir, NewMemorySecretStore())
	if err != nil {
		t.Fatal(err)
	}
	auth := NewAuthManager(vMissing)

	if _, err := auth.EnsureFirebaseUser(context.Background(), vMissing.ActiveProfile(), AccountRow{
		AccountKey:  "acc01",
		Email:       "a@example.com",
		Handle:      "h",
		DisplayName: "D",
	}); err == nil || !strings.Contains(err.Error(), "refusing to reset") {
		t.Fatalf("EnsureFirebaseUser err = %v, want refusing-to-reset error", err)
	}
	if len(f.updates) != 0 {
		t.Fatalf("EnsureFirebaseUser pushed %d Firebase updates when stored password was missing: %v", len(f.updates), f.updates)
	}

	if _, _, err := auth.GetIDToken(context.Background(), vMissing.ActiveProfile(), "acc01"); err == nil || !strings.Contains(err.Error(), "missing from this machine's OS keychain") {
		t.Fatalf("GetIDToken err = %v, want missing keychain secret error", err)
	}

	_, h := newServerWithVault(t, vMissing)
	rec := postJSON(t, h, "/api/accounts/signin", `{"accountKey":"acc01"}`)
	if rec.Code != http.StatusConflict || !strings.Contains(rec.Body.String(), "Set password") {
		t.Fatalf("signin with missing stored password = %d %s, want 409 mentioning Set password", rec.Code, rec.Body.String())
	}
}

func TestEphemeralSecretStoreRefusesProd(t *testing.T) {
	srv, v, _, h := newTestServer(t)
	srv.SetEphemeralSecretStore(true)
	tok := srv.SessionToken()

	// Switching to prod is refused.
	rec := postJSONWithToken(t, h, tok, "/api/env", `{"activeEnv":"prod"}`)
	if rec.Code != http.StatusForbidden || !strings.Contains(rec.Body.String(), "-secret-store=memory") {
		t.Fatalf("switch to prod under memory store = %d %s, want 403", rec.Code, rec.Body.String())
	}
	if v.ActiveEnv() == EnvProd {
		t.Fatal("vault switched to prod despite ephemeral secret store refusal")
	}

	// Editing the prod profile is refused.
	rec = postJSONWithToken(t, h, tok, "/api/env", `{"profile":{"name":"prod","projectId":"dzeroth-prod","apiUrl":"https://dzeroth.com/api"}}`)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("edit prod profile under memory store = %d %s, want 403", rec.Code, rec.Body.String())
	}

	// Unlocking prod is refused.
	rec = postJSONWithToken(t, h, tok, "/api/prod/confirm", `{"projectId":"dzeroth-prod"}`)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("confirm prod under memory store = %d %s, want 403", rec.Code, rec.Body.String())
	}

	// Even if a pre-existing vault had prod active, prod write endpoints are refused.
	if err := v.SetEnv(EnvProd, nil, ""); err != nil {
		t.Fatal(err)
	}
	rec = postJSONWithToken(t, h, tok, "/api/accounts/signin", `{"accountKey":"acc01"}`)
	if rec.Code != http.StatusForbidden || !strings.Contains(rec.Body.String(), "-secret-store=memory") {
		t.Fatalf("prod signin under memory store = %d %s, want 403", rec.Code, rec.Body.String())
	}

	// Non-prod environments remain usable.
	rec = postJSONWithToken(t, h, tok, "/api/env", `{"activeEnv":"emulator"}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("switch to emulator under memory store = %d %s, want 200", rec.Code, rec.Body.String())
	}
}

func TestClearAppCheckDebugTokenRemovesFromKeychain(t *testing.T) {
	srv, v, _, h := newTestServer(t)
	tok := srv.SessionToken()

	rec := postJSONWithToken(t, h, tok, "/api/env", `{
		"activeEnv": "dev",
		"profile": {
			"name": "dev",
			"apiUrl": "https://dev.dzeroth.com/api",
			"projectId": "dzeroth-dev",
			"webApiKey": "AIzaDevWebKey",
			"appCheckAppId": "1:111:web:222",
			"appCheckDebugToken": "revoked-debug-token",
			"clientHeader": "web/1",
			"paceMillis": 350
		}
	}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("save dev profile = %d %s", rec.Code, rec.Body.String())
	}
	if got, err := v.GetAppCheckDebugToken(EnvDev); err != nil || got != "revoked-debug-token" {
		t.Fatalf("stored token = %q err=%v, want revoked-debug-token", got, err)
	}

	// Setting and clearing in the same request is rejected with 400.
	recBad := postJSONWithToken(t, h, tok, "/api/env", `{
		"activeEnv": "dev",
		"profile": {
			"name": "dev",
			"apiUrl": "https://dev.dzeroth.com/api",
			"projectId": "dzeroth-dev",
			"appCheckDebugToken": "new-token",
			"clearAppCheckDebugToken": true
		}
	}`)
	if recBad.Code != http.StatusBadRequest {
		t.Fatalf("set+clear simultaneously = %d %s, want 400", recBad.Code, recBad.Body.String())
	}

	// Clearing removes the token from keychain and flips hasAppCheckDebugToken to false while preserving webApiKey.
	recClear := postJSONWithToken(t, h, tok, "/api/env", `{
		"activeEnv": "dev",
		"profile": {
			"name": "dev",
			"apiUrl": "https://dev.dzeroth.com/api",
			"projectId": "dzeroth-dev",
			"webApiKey": "",
			"appCheckAppId": "1:111:web:222",
			"appCheckDebugToken": "",
			"clearAppCheckDebugToken": true,
			"clientHeader": "web/1",
			"paceMillis": 350
		}
	}`)
	if recClear.Code != http.StatusOK {
		t.Fatalf("clear debug token = %d %s", recClear.Code, recClear.Body.String())
	}
	if got, err := v.GetAppCheckDebugToken(EnvDev); err != nil || got != "" {
		t.Fatalf("after clear, GetAppCheckDebugToken = %q err=%v, want empty", got, err)
	}
	prof := v.ActiveProfile()
	if prof.AppCheckDebugToken != "" {
		t.Fatalf("after clear, ActiveProfile.AppCheckDebugToken = %q, want empty", prof.AppCheckDebugToken)
	}
	if prof.WebAPIKey != "AIzaDevWebKey" {
		t.Fatalf("clearing debug token wiped WebAPIKey: got %q", prof.WebAPIKey)
	}
	var parsed struct {
		Profiles map[string]struct {
			HasWebAPIKey          bool `json:"hasWebApiKey"`
			HasAppCheckDebugToken bool `json:"hasAppCheckDebugToken"`
		} `json:"profiles"`
	}
	if err := json.Unmarshal(recClear.Body.Bytes(), &parsed); err != nil {
		t.Fatal(err)
	}
	if !parsed.Profiles["dev"].HasWebAPIKey || parsed.Profiles["dev"].HasAppCheckDebugToken {
		t.Fatalf("after clear, state flags = %+v, want hasWebApiKey=true, hasAppCheckDebugToken=false", parsed.Profiles["dev"])
	}
}

func TestProvisionedAccountWithoutPasswordStoredFlagRefusesAutoReset(t *testing.T) {
	f := newFakeFirebase(t)
	f.addUser("u-migrated", "migrated@example.com", "real-firebase-password")

	dir := t.TempDir()
	// Simulate a vault migrated before PasswordStored existed (UID present, no passwordStored field).
	vaultJSON := `{
  "activeEnv": "emulator",
  "profiles": {
    "emulator": {
      "name": "emulator",
      "apiUrl": "http://127.0.0.1:8081",
      "projectId": "dzeroth-dev",
      "webApiKey": "fake-emulator-api-key",
      "authEmulatorUrl": "` + f.URL() + `",
      "clientHeader": "web/1",
      "paceMillis": 0
    }
  },
  "accounts": {
    "emulator": {
      "acc01": {
        "accountKey": "acc01",
        "email": "migrated@example.com",
        "uid": "u-migrated",
        "handle": "migrated_acc"
      }
    }
  }
}`
	if err := os.WriteFile(filepath.Join(dir, "vault.json"), []byte(vaultJSON), 0o600); err != nil {
		t.Fatal(err)
	}

	// Open against an empty keychain (missing entry): OpenVaultWithSecrets marks PasswordStored=true
	// and EnsureFirebaseUser/GetIDToken/signin all refuse instead of resetting Firebase's password.
	v, err := OpenVaultWithSecrets(dir, NewMemorySecretStore())
	if err != nil {
		t.Fatal(err)
	}
	acc, ok := v.GetAccount(EnvEmulator, "acc01")
	if !ok || !acc.PasswordStored {
		t.Fatalf("loaded UID account = %+v (ok=%v), want PasswordStored=true", acc, ok)
	}
	auth := NewAuthManager(v)
	if _, err := auth.EnsureFirebaseUser(context.Background(), v.ActiveProfile(), AccountRow{
		AccountKey:  "acc01",
		Email:       "migrated@example.com",
		Handle:      "migrated_acc",
		DisplayName: "Migrated",
	}); err == nil || !strings.Contains(err.Error(), "refusing to reset") {
		t.Fatalf("EnsureFirebaseUser err = %v, want refusing-to-reset error", err)
	}
	if len(f.updates) != 0 {
		t.Fatalf("EnsureFirebaseUser pushed %d Firebase updates for UID account missing keychain secret: %v", len(f.updates), f.updates)
	}
	if _, _, err := auth.GetIDToken(context.Background(), v.ActiveProfile(), "acc01"); err == nil || !strings.Contains(err.Error(), "missing from this machine's OS keychain") {
		t.Fatalf("GetIDToken err = %v, want missing keychain secret error", err)
	}
	_, h := newServerWithVault(t, v)
	rec := postJSON(t, h, "/api/accounts/signin", `{"accountKey":"acc01"}`)
	if rec.Code != http.StatusConflict || !strings.Contains(rec.Body.String(), "Set password") {
		t.Fatalf("signin for UID account missing keychain secret = %d %s, want 409", rec.Code, rec.Body.String())
	}
}
