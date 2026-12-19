package authn

import (
	"context"
	"fmt"
	"sync"
	"time"

	firebase "firebase.google.com/go/v4"
	"firebase.google.com/go/v4/appcheck"
	fbauth "firebase.google.com/go/v4/auth"
	"google.golang.org/api/option"
)

// firebaseIDTokenVerifier wraps the Firebase Admin Go SDK's *auth.Client. The SDK caches Google's
// public signing keys in-process and automatically verifies emulator-issued (unsigned) tokens when
// FIREBASE_AUTH_EMULATOR_HOST is set, so no branching is needed here for local dev.
type firebaseIDTokenVerifier struct {
	client *fbauth.Client
}

// NewIDTokenVerifierFromClient wraps an existing *fbauth.Client so callers that already
// constructed one (such as apiserver.Build) avoid creating a second Firebase App and Auth client.
func NewIDTokenVerifierFromClient(client *fbauth.Client) IDTokenVerifier {
	return &firebaseIDTokenVerifier{client: client}
}

// NewIDTokenVerifier builds a verifier for the given project. ctx is only used for the initial client
// construction (cheap: no network call happens until the first VerifyIDToken).
func NewIDTokenVerifier(ctx context.Context, projectID string, opts ...option.ClientOption) (IDTokenVerifier, error) {
	app, err := firebase.NewApp(ctx, &firebase.Config{ProjectID: projectID}, opts...)
	if err != nil {
		return nil, fmt.Errorf("authn: init firebase app: %w", err)
	}
	client, err := app.Auth(ctx)
	if err != nil {
		return nil, fmt.Errorf("authn: init firebase auth client: %w", err)
	}
	return NewIDTokenVerifierFromClient(client), nil
}

func (v *firebaseIDTokenVerifier) VerifyIDToken(ctx context.Context, idToken string) (Claims, error) {
	tok, err := v.client.VerifyIDToken(ctx, idToken)
	if err != nil {
		return Claims{}, &TokenFailure{Reason: classifyFirebaseTokenError(err), Err: err}
	}
	return claimsFromToken(tok), nil
}

// claimsFromToken is the pure, local parse of a verified token: no network, no reads.
func claimsFromToken(tok *fbauth.Token) Claims {
	claims := Claims{UID: tok.UID}
	if ev, ok := tok.Claims["email_verified"].(bool); ok {
		claims.EmailVerified = ev
	}
	if firebaseClaim, ok := tok.Claims["firebase"].(map[string]interface{}); ok {
		if provider, ok := firebaseClaim["sign_in_provider"].(string); ok {
			claims.SignInProvider = provider
		}
	}
	claims.Identities = normalizeIdentities(tok.Firebase.Identities)
	if authTime, ok := tok.Claims["auth_time"].(float64); ok {
		claims.AuthTime = time.Unix(int64(authTime), 0)
	}
	if tok.IssuedAt > 0 {
		claims.IssuedAt = time.Unix(tok.IssuedAt, 0)
	}
	return claims
}

// normalizeIdentities turns the SDK's untyped firebase.identities ({provider: [subject, ...]}) into a typed map.
// Anything that is not a list of strings is dropped; an empty result is nil.
func normalizeIdentities(raw map[string]interface{}) map[string][]string {
	var out map[string][]string
	for provider, v := range raw {
		list, ok := v.([]interface{})
		if !ok {
			continue
		}
		var subjects []string
		for _, item := range list {
			if s, ok := item.(string); ok && s != "" {
				subjects = append(subjects, s)
			}
		}
		if len(subjects) == 0 {
			continue
		}
		if out == nil {
			out = map[string][]string{}
		}
		out[provider] = subjects
	}
	return out
}

// newAppCheckClient builds the SDK's App Check client. app.AppCheck fetches Google's signing keys (JWKS), so this
// is the one place that needs the network.
//
// It never uses credentials. Since firebase-admin-go 4.23, app.AppCheck also builds an authenticated HTTP client
// from the app's options, which would resolve Application Default Credentials at build time. That client is used
// only by VerifyOneTimeToken (replay protection); we call only VerifyToken, which verifies locally against the
// fetched keys. So option.WithoutAuthentication() always goes first, restoring the 4.22 behaviour for every caller
// (no ADC needed in cmd/api, apiserver or local dev). Caller opts are appended after it but cannot turn
// authentication back on: any credential option (API key, token source, credentials file or JSON) conflicts with
// it in the options validation, so the build fails, and CheckAppCheck stops startup. Options never affect the key
// fetch or VerifyToken; the SDK uses them only for that HTTP client. Revisit this if we ever adopt
// VerifyOneTimeToken: that call needs real credentials.
func newAppCheckClient(ctx context.Context, projectID string, opts ...option.ClientOption) (*appcheck.Client, error) {
	opts = append([]option.ClientOption{option.WithoutAuthentication()}, opts...)
	app, err := firebase.NewApp(ctx, &firebase.Config{ProjectID: projectID}, opts...)
	if err != nil {
		return nil, fmt.Errorf("authn: init firebase app: %w", err)
	}
	client, err := app.AppCheck(ctx)
	if err != nil {
		return nil, fmt.Errorf("authn: init app check client: %w", err)
	}
	return client, nil
}

// firebaseAppCheckVerifier wraps the Firebase Admin Go SDK's *appcheck.Client, built on first use: constructing
// the client fetches Google's signing keys, and a request that carries no token is rejected before the verifier
// is called, so a process (or a test) that never sees a token never needs the network. A failed build is not
// cached, so a transient outage heals on the next call. It fails closed: every error is returned to
// AppCheckInterceptor, which rejects the request in enforce mode exactly as it rejects an invalid token.
type firebaseAppCheckVerifier struct {
	build func(context.Context) (*appcheck.Client, error)

	mu     sync.Mutex
	client *appcheck.Client
}

// NewAppCheckVerifier returns an App Check verifier for the given project. It validates static
// configuration immediately without making a network call; the JWKS client is built lazily on the
// first VerifyToken or when WarmAppCheck is called asynchronously after ListenAndServe.
func NewAppCheckVerifier(_ context.Context, projectID string, opts ...option.ClientOption) (AppCheckVerifier, error) {
	if projectID == "" {
		return nil, fmt.Errorf("authn: app check projectID is required")
	}
	return &firebaseAppCheckVerifier{build: func(ctx context.Context) (*appcheck.Client, error) {
		return newAppCheckClient(ctx, projectID, opts...)
	}}, nil
}

// WarmAppCheck eagerly initializes the underlying App Check JWKS client on v (if supported) so
// the first request does not pay the HTTPS JWKS fetch, without leaking a throwaway keyfunc goroutine.
func WarmAppCheck(ctx context.Context, v AppCheckVerifier) error {
	if fv, ok := v.(*firebaseAppCheckVerifier); ok {
		_, err := fv.get(ctx)
		return err
	}
	return nil
}

// CheckAppCheck builds the App Check client now and returns the error if it cannot, so cmd/api refuses to start
// with App Check unusable (the eager behaviour NewAppCheckVerifier had before it became lazy).
func CheckAppCheck(ctx context.Context, projectID string, opts ...option.ClientOption) error {
	_, err := newAppCheckClient(ctx, projectID, opts...)
	return err
}

func (v *firebaseAppCheckVerifier) get(ctx context.Context) (*appcheck.Client, error) {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.client != nil {
		return v.client, nil
	}
	// Detach from the first caller's context and never cancel it: the SDK hands this context to the key fetch, the
	// credential lookup and (as keyfunc's Options.Ctx) the 6 h key refresh, so a request ending mid-build must not
	// break the shared client. (keyfunc v1.9.0 actually runs the refresh on context.Background(); detaching keeps us
	// safe if that changes.) The lock is held meanwhile, so concurrent first calls wait for one build instead of
	// racing; the SDK's own HTTP client bounds the fetch.
	c, err := v.build(context.WithoutCancel(ctx))
	if err != nil {
		return nil, err
	}
	v.client = c
	return c, nil
}

func (v *firebaseAppCheckVerifier) VerifyToken(ctx context.Context, token string) error {
	client, err := v.get(ctx)
	if err != nil {
		return err
	}
	if _, err := client.VerifyToken(token); err != nil {
		return fmt.Errorf("authn: verify app check token: %w", err)
	}
	return nil
}
