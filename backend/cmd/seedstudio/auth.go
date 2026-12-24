package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"connectrpc.com/connect"
	firebase "firebase.google.com/go/v4"
	fbauth "firebase.google.com/go/v4/auth"
	"google.golang.org/api/option"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1/articlesv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1/communitiesv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1/graphv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1/listsv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1/mediav1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1/postsv1connect"
)

// errPasswordChanged is GetIDToken's error when Firebase refuses the vault's password: it was changed outside Seed
// Studio (in the app, or by a password reset), and Set password in the Accounts tab puts one both know.
var errPasswordChanged = errors.New("the password saved in Seed Studio no longer works")

// PersonaClient bundles authenticated Connect-RPC clients for one persona.
type PersonaClient struct {
	Account     VaultAccount
	Profile     EnvProfile
	Identity    identityv1connect.IdentityServiceClient
	Posts       postsv1connect.PostServiceClient
	Media       mediav1connect.MediaServiceClient
	Communities communitiesv1connect.CommunityServiceClient
	Lists       listsv1connect.ListServiceClient
	Articles    articlesv1connect.ArticleServiceClient
	Graph       graphv1connect.GraphServiceClient
	Engagement  engagementv1connect.EngagementServiceClient
}

// AuthManager provisions Firebase Auth accounts, acquires/refreshes password ID tokens,
// and mints App Check tokens for dev/prod.
type AuthManager struct {
	vault      *Vault
	httpClient *http.Client

	// fbMu serializes building Firebase Admin Auth clients: the emulator host is a process environment variable
	// (FIREBASE_AUTH_EMULATOR_HOST) that auth.NewClient reads once, so two environments provisioning at the same time
	// could otherwise build a client against the other one's backend.
	fbMu sync.Mutex

	mu            sync.Mutex
	appCheckToken string
	appCheckExp   time.Time
	appCheckEnv   EnvName
}

func NewAuthManager(vault *Vault) *AuthManager {
	return &AuthManager{
		vault:      vault,
		httpClient: &http.Client{Timeout: 30 * time.Second},
	}
}

// authClient builds the Firebase Admin Auth client of prof. The emulator profile always targets the Auth emulator
// (its URL, or the default 127.0.0.1:9099), so it can never fall through to a real project; dev and prod never do.
// The client keeps the endpoint it was built with, so the lock covers only the build.
func (a *AuthManager) authClient(ctx context.Context, prof EnvProfile) (*fbauth.Client, error) {
	a.fbMu.Lock()
	defer a.fbMu.Unlock()
	var (
		app *firebase.App
		err error
	)
	if prof.Name == EnvEmulator {
		host := strings.TrimPrefix(strings.TrimPrefix(strings.TrimRight(prof.AuthEmulatorURL, "/"), "http://"), "https://")
		if host == "" {
			host = "127.0.0.1:9099"
		}
		if err := os.Setenv("FIREBASE_AUTH_EMULATOR_HOST", host); err != nil {
			return nil, fmt.Errorf("set auth emulator host: %w", err)
		}
		app, err = firebase.NewApp(ctx, &firebase.Config{ProjectID: prof.ProjectID}, option.WithoutAuthentication())
	} else {
		if err := os.Unsetenv("FIREBASE_AUTH_EMULATOR_HOST"); err != nil {
			return nil, fmt.Errorf("unset auth emulator host: %w", err)
		}
		app, err = firebase.NewApp(ctx, &firebase.Config{ProjectID: prof.ProjectID})
	}
	if err != nil {
		return nil, fmt.Errorf("init firebase app: %w", err)
	}
	c, err := app.Auth(ctx)
	if err != nil {
		return nil, fmt.Errorf("init firebase auth: %w", err)
	}
	return c, nil
}

// EnsureFirebaseUser creates or updates the email/password Firebase Auth account (with EmailVerified=true)
// and stores its generated password + UID in the local vault.
func (a *AuthManager) EnsureFirebaseUser(ctx context.Context, prof EnvProfile, row AccountRow) (VaultAccount, error) {
	acc, exists, secErr := a.vault.GetAccountWithSecret(prof.Name, row.AccountKey)
	if secErr != nil {
		return VaultAccount{}, fmt.Errorf("cannot sync %s: %w (unlock your OS keychain before syncing; refusing to generate a replacement password)", row.AccountKey, secErr)
	}
	if exists && acc.Password == "" && (acc.PasswordStored || acc.UID != "") {
		return VaultAccount{}, fmt.Errorf("cannot sync %s (%s): password is missing from this machine's OS keychain for an already-provisioned account; restore keychain access or use Set password in the Accounts tab (refusing to reset the account password automatically)", row.AccountKey, acc.Email)
	}
	// The accounts are the founder's real accounts, used daily in the app: an existing provisioned account's
	// password is never pushed again (one changed in the app stays; Set password changes both). Only a password
	// generated here for an account that has never been provisioned (no UID and no stored password) is pushed.
	pushPassword := !exists || (acc.Password == "" && acc.UID == "" && !acc.PasswordStored)
	if !exists {
		pw, err := generateRandomPassword()
		if err != nil {
			return VaultAccount{}, fmt.Errorf("generate password: %w", err)
		}
		acc = VaultAccount{
			AccountKey:  row.AccountKey,
			Email:       row.Email,
			Password:    pw,
			Handle:      row.Handle,
			DisplayName: row.DisplayName,
			Niche:       row.Niche,
		}
	} else {
		acc.Email = row.Email
		acc.Handle = row.Handle
		acc.DisplayName = row.DisplayName
		acc.Niche = row.Niche
		if acc.Password == "" {
			pw, err := generateRandomPassword()
			if err != nil {
				return VaultAccount{}, err
			}
			acc.Password = pw
		}
	}

	fbClient, err := a.authClient(ctx, prof)
	if err != nil {
		return VaultAccount{}, err
	}

	// Only ever update a Firebase user this vault created (matched by its stored UID). An email that already
	// belongs to someone else — a real user, or a typo that hits one — must never have its password reset
	// or be marked verified, so refuse instead of adopting it.
	var u *fbauth.UserRecord
	if acc.UID != "" {
		u, err = fbClient.GetUser(ctx, acc.UID)
		if err != nil && !fbauth.IsUserNotFound(err) {
			return VaultAccount{}, fmt.Errorf("look up firebase user %s: %w", acc.UID, err)
		}
	}
	if u == nil {
		existing, lookupErr := fbClient.GetUserByEmail(ctx, acc.Email)
		switch {
		case lookupErr == nil && existing != nil:
			return VaultAccount{}, fmt.Errorf("email %s already belongs to Firebase user %s, which this Seed Studio vault did not create; refusing to change its password", acc.Email, existing.UID)
		case lookupErr != nil && !fbauth.IsUserNotFound(lookupErr):
			return VaultAccount{}, fmt.Errorf("look up firebase user by email %s: %w", acc.Email, lookupErr)
		}
	}
	if u == nil {
		params := (&fbauth.UserToCreate{}).
			Email(acc.Email).
			Password(acc.Password).
			EmailVerified(true).
			DisplayName(acc.DisplayName)
		u, err = fbClient.CreateUser(ctx, params)
		if err != nil {
			return VaultAccount{}, fmt.Errorf("create firebase user %s: %w", acc.Email, err)
		}
		acc.ProfilePending = true
	} else {
		params := (&fbauth.UserToUpdate{}).
			EmailVerified(true).
			DisplayName(acc.DisplayName)
		if pushPassword {
			params = params.Password(acc.Password)
		}
		// The sheet's email changed for an account this vault created: move the Firebase user to it too, or the
		// next signInWithPassword (which uses the vault's email) fails. Refuse an email someone else already has.
		if !strings.EqualFold(u.Email, acc.Email) {
			existing, lookupErr := fbClient.GetUserByEmail(ctx, acc.Email)
			switch {
			case lookupErr == nil && existing != nil && existing.UID != u.UID:
				return VaultAccount{}, fmt.Errorf("cannot change %s's email to %s: it already belongs to Firebase user %s", u.UID, acc.Email, existing.UID)
			case lookupErr != nil && !fbauth.IsUserNotFound(lookupErr):
				return VaultAccount{}, fmt.Errorf("look up firebase user by email %s: %w", acc.Email, lookupErr)
			}
			params = params.Email(acc.Email)
			// The cached ID token names the old email; sign in again with the new one.
			acc.IDToken = ""
			acc.TokenExpiry = time.Time{}
		}
		u, err = fbClient.UpdateUser(ctx, u.UID, params)
		if err != nil {
			return VaultAccount{}, fmt.Errorf("update firebase user %s: %w", acc.Email, err)
		}
	}

	acc.UID = u.UID
	acc.LastSyncAt = time.Now().UTC()
	if err := a.vault.UpsertAccount(prof.Name, acc); err != nil {
		return VaultAccount{}, err
	}
	return acc, nil
}

// GetIDToken returns a valid Firebase ID token (sign_in_provider = "password", email_verified = true)
// for the given account, refreshing via Firebase Auth REST API as needed.
func (a *AuthManager) GetIDToken(ctx context.Context, prof EnvProfile, accountKey string) (string, VaultAccount, error) {
	acc, ok, secErr := a.vault.GetAccountWithSecret(prof.Name, accountKey)
	if secErr != nil {
		return "", VaultAccount{}, fmt.Errorf("sign in %s: %w", accountKey, secErr)
	}
	if !ok {
		return "", VaultAccount{}, fmt.Errorf("account %q is not provisioned in %s yet", accountKey, prof.Name)
	}
	if acc.IDToken != "" && time.Now().Add(2*time.Minute).Before(acc.TokenExpiry) {
		return acc.IDToken, acc, nil
	}
	if acc.Password == "" && (acc.PasswordStored || acc.UID != "") {
		return "", VaultAccount{}, fmt.Errorf("password for %q (%s) is missing from this machine's OS keychain; unlock/restore keychain access or use Set password in the Accounts tab", accountKey, acc.Email)
	}
	if acc.Email == "" || acc.Password == "" {
		return "", VaultAccount{}, fmt.Errorf("account %q missing email/password in vault", accountKey)
	}

	endpoint := fmt.Sprintf("https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=%s", prof.WebAPIKey)
	if prof.Name == EnvEmulator {
		base := strings.TrimRight(prof.AuthEmulatorURL, "/")
		if base == "" {
			base = "http://127.0.0.1:9099"
		}
		key := prof.WebAPIKey
		if key == "" {
			key = "fake-emulator-api-key"
		}
		endpoint = fmt.Sprintf("%s/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=%s", base, key)
	} else if prof.WebAPIKey == "" {
		return "", VaultAccount{}, fmt.Errorf("webApiKey is required for %s environment (set it in Environment Settings)", prof.Name)
	}

	payload, _ := json.Marshal(map[string]any{
		"email":             acc.Email,
		"password":          acc.Password,
		"returnSecureToken": true,
	})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(payload))
	if err != nil {
		return "", VaultAccount{}, err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := a.httpClient.Do(req)
	if err != nil {
		return "", VaultAccount{}, fmt.Errorf("signInWithPassword request: %w", err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != http.StatusOK {
		if passwordRefused(body) {
			return "", VaultAccount{}, fmt.Errorf("%w: %s's password was changed outside Seed Studio (in the app?). Use Set password in the Accounts tab to set one both know", errPasswordChanged, acc.Email)
		}
		return "", VaultAccount{}, fmt.Errorf("signInWithPassword HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	var parsed struct {
		IDToken   string `json:"idToken"`
		ExpiresIn string `json:"expiresIn"`
		LocalID   string `json:"localId"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil {
		return "", VaultAccount{}, fmt.Errorf("parse signInWithPassword: %w", err)
	}
	secs, _ := strconv.Atoi(parsed.ExpiresIn)
	if secs <= 0 {
		secs = 3600
	}
	// Only the short-lived ID token is kept: an expired one is replaced by signing in again with the vault password,
	// so the long-lived refresh token is never written to disk.
	acc.IDToken = parsed.IDToken
	acc.TokenExpiry = time.Now().Add(time.Duration(secs) * time.Second)
	if acc.UID == "" && parsed.LocalID != "" {
		acc.UID = parsed.LocalID
	}
	_ = a.vault.UpsertAccount(prof.Name, acc)
	return acc.IDToken, acc, nil
}

// passwordRefused reports a signInWithPassword error body whose reason is the password (INVALID_PASSWORD, or
// INVALID_LOGIN_CREDENTIALS where email enumeration protection merges it with an unknown email).
func passwordRefused(body []byte) bool {
	var parsed struct {
		Error struct {
			Message string `json:"message"`
		} `json:"error"`
	}
	if json.Unmarshal(body, &parsed) != nil {
		return false
	}
	m := parsed.Error.Message
	return strings.HasPrefix(m, "INVALID_PASSWORD") || strings.HasPrefix(m, "INVALID_LOGIN_CREDENTIALS")
}

// GetAppCheckToken exchanges a Firebase Console App Check debug token for a real signed
// Firebase App Check JWT when AppCheckAppID and AppCheckDebugToken are configured (dev/prod).
func (a *AuthManager) GetAppCheckToken(ctx context.Context, prof EnvProfile) (string, error) {
	if prof.Name == EnvEmulator || prof.AppCheckAppID == "" || prof.AppCheckDebugToken == "" {
		return "", nil
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.appCheckEnv == prof.Name && a.appCheckToken != "" && time.Now().Add(5*time.Minute).Before(a.appCheckExp) {
		return a.appCheckToken, nil
	}
	endpoint := fmt.Sprintf(
		"https://firebaseappcheck.googleapis.com/v1/projects/%s/apps/%s:exchangeDebugToken?key=%s",
		prof.ProjectID, prof.AppCheckAppID, prof.WebAPIKey,
	)
	payload, _ := json.Marshal(map[string]any{"debugToken": prof.AppCheckDebugToken})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(payload))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := a.httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("exchangeDebugToken request: %w", err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("exchangeDebugToken HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	var parsed struct {
		Token string `json:"token"`
		TTL   string `json:"ttl"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil {
		return "", fmt.Errorf("parse exchangeDebugToken: %w", err)
	}
	ttl := time.Hour
	if d, err := time.ParseDuration(parsed.TTL); err == nil && d > 0 {
		ttl = d
	}
	a.appCheckToken = parsed.Token
	a.appCheckExp = time.Now().Add(ttl)
	a.appCheckEnv = prof.Name
	return parsed.Token, nil
}

// ClientFor builds a PersonaClient with valid Authorization, X-Firebase-AppCheck, and x-dz-client headers.
func (a *AuthManager) ClientFor(ctx context.Context, prof EnvProfile, accountKey string) (*PersonaClient, error) {
	idToken, acc, err := a.GetIDToken(ctx, prof, accountKey)
	if err != nil {
		return nil, err
	}
	appCheckTok, err := a.GetAppCheckToken(ctx, prof)
	if err != nil {
		return nil, err
	}

	clientHeader := prof.ClientHeader
	if clientHeader == "" {
		clientHeader = "web/1"
	}

	interceptor := connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			req.Header().Set("Authorization", "Bearer "+idToken)
			req.Header().Set("x-dz-client", clientHeader)
			if appCheckTok != "" {
				req.Header().Set("X-Firebase-AppCheck", appCheckTok)
			}
			resp, err := next(ctx, req)
			if connect.CodeOf(err) == connect.CodeUnauthenticated {
				// The API refused this token: most likely the app changed the password, which ends the account's
				// other sessions. Drop it, so the next call signs in again (and explains a changed password).
				_ = a.vault.DropAccountToken(prof.Name, accountKey, idToken)
			}
			return resp, err
		}
	})

	baseURL := strings.TrimRight(prof.APIURL, "/")
	opts := []connect.ClientOption{connect.WithInterceptors(interceptor)}
	httpClient := &http.Client{Timeout: 60 * time.Second}

	return &PersonaClient{
		Account:     acc,
		Profile:     prof,
		Identity:    identityv1connect.NewIdentityServiceClient(httpClient, baseURL, opts...),
		Posts:       postsv1connect.NewPostServiceClient(httpClient, baseURL, opts...),
		Media:       mediav1connect.NewMediaServiceClient(httpClient, baseURL, opts...),
		Communities: communitiesv1connect.NewCommunityServiceClient(httpClient, baseURL, opts...),
		Lists:       listsv1connect.NewListServiceClient(httpClient, baseURL, opts...),
		Articles:    articlesv1connect.NewArticleServiceClient(httpClient, baseURL, opts...),
		Graph:       graphv1connect.NewGraphServiceClient(httpClient, baseURL, opts...),
		Engagement:  engagementv1connect.NewEngagementServiceClient(httpClient, baseURL, opts...),
	}, nil
}
