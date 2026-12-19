package authn

// Real-JWT verifier tests (audit Phase E). Every other token test uses a fake verifier, and every emulator test runs
// the Admin SDK in emulator mode, which skips the signature and the key fetch. These tests run the production path:
// NewIDTokenVerifier with FIREBASE_AUTH_EMULATOR_HOST unset, RS256 tokens signed with a test key, and the SDK's own
// fetch of Google's signing certificates answered by a local server. They pin what production refuses (a wrong
// audience or issuer, an expired or unsigned token, a forged signature, an unknown key) and how each refusal is
// classified for the auth_fail log field.

import (
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"math/big"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"google.golang.org/api/option"
)

const signedTestProject = "demo-signed-tokens"

// signingKey is one RSA key with its id and the self-signed certificate Google's endpoint would publish for it.
type signingKey struct {
	kid  string
	priv *rsa.PrivateKey
	cert string // PEM
}

func newSigningKey(t *testing.T, kid string) signingKey {
	t.Helper()
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	tmpl := &x509.Certificate{
		SerialNumber: big.NewInt(1),
		Subject:      pkix.Name{CommonName: "securetoken.system.gserviceaccount.com"},
		NotBefore:    time.Now().Add(-time.Hour),
		NotAfter:     time.Now().Add(24 * time.Hour),
	}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &priv.PublicKey, priv)
	if err != nil {
		t.Fatal(err)
	}
	return signingKey{kid: kid, priv: priv, cert: string(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}))}
}

// certServer stands in for https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com.
type certServer struct {
	srv   *httptest.Server
	hits  atomic.Int64
	fail  atomic.Bool
	certs map[string]string
}

func newCertServer(t *testing.T, keys ...signingKey) *certServer {
	t.Helper()
	cs := &certServer{certs: map[string]string{}}
	for _, k := range keys {
		cs.certs[k.kid] = k.cert
	}
	cs.srv = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		cs.hits.Add(1)
		if !strings.Contains(r.URL.Path, "securetoken@system.gserviceaccount.com") {
			http.NotFound(w, r)
			return
		}
		if cs.fail.Load() {
			http.Error(w, "unavailable", http.StatusServiceUnavailable)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "public, max-age=3600")
		_ = json.NewEncoder(w).Encode(cs.certs)
	}))
	t.Cleanup(cs.srv.Close)
	return cs
}

// newProductionVerifier builds the verifier exactly as cmd/api does outside the emulator, except that the SDK's
// certificate fetch is answered by cs. The SDK clones http.DefaultTransport when it builds its key client, so the
// swap lasts only for the build: every connection the clone opens goes to cs (plain HTTP over the dial; the fetch
// never leaves the machine). Not parallel: it touches process-wide state for that moment.
func newProductionVerifier(t *testing.T, cs *certServer) IDTokenVerifier {
	t.Helper()
	t.Setenv("FIREBASE_AUTH_EMULATOR_HOST", "")
	// Pin the transport path the swap relies on (google.golang.org/api's own default today).
	t.Setenv("GOOGLE_API_GO_EXPERIMENTAL_ENABLE_NEW_AUTH_LIB", "false")
	addr := cs.srv.Listener.Addr().String()
	dial := func(ctx context.Context, _, _ string) (net.Conn, error) {
		var d net.Dialer
		return d.DialContext(ctx, "tcp", addr)
	}
	orig := http.DefaultTransport
	http.DefaultTransport = &http.Transport{DialContext: dial, DialTLSContext: dial}
	defer func() { http.DefaultTransport = orig }()
	v, err := NewIDTokenVerifier(context.Background(), signedTestProject, option.WithoutAuthentication())
	if err != nil {
		t.Fatalf("NewIDTokenVerifier: %v", err)
	}
	return v
}

type tokenSpec struct {
	alg    string // "" = RS256
	kid    string
	key    *rsa.PrivateKey
	aud    string
	iss    string
	sub    string
	iat    time.Time
	exp    time.Time
	authAt time.Time
	unsign bool
	tamper bool
	extras map[string]any
	noKid  bool
}

func validSpec(k signingKey) tokenSpec {
	now := time.Now()
	return tokenSpec{
		kid: k.kid, key: k.priv,
		aud: signedTestProject, iss: "https://securetoken.google.com/" + signedTestProject,
		sub: "user-123", iat: now.Add(-time.Minute), exp: now.Add(time.Hour), authAt: now.Add(-2 * time.Minute),
		extras: map[string]any{
			"email":          "user@example.test",
			"email_verified": true,
			"firebase": map[string]any{
				"sign_in_provider": "password",
				"identities":       map[string]any{"email": []any{"user@example.test"}},
			},
		},
	}
}

func mintToken(t *testing.T, s tokenSpec) string {
	t.Helper()
	alg := s.alg
	if alg == "" {
		alg = "RS256"
	}
	header := map[string]any{"alg": alg, "typ": "JWT"}
	if !s.noKid {
		header["kid"] = s.kid
	}
	claims := map[string]any{
		"aud": s.aud, "iss": s.iss, "sub": s.sub, "user_id": s.sub,
		"iat": s.iat.Unix(), "exp": s.exp.Unix(), "auth_time": s.authAt.Unix(),
	}
	for k, v := range s.extras {
		claims[k] = v
	}
	enc := func(v any) string {
		raw, err := json.Marshal(v)
		if err != nil {
			t.Fatal(err)
		}
		return base64.RawURLEncoding.EncodeToString(raw)
	}
	signingInput := enc(header) + "." + enc(claims)
	if s.unsign {
		return signingInput + "."
	}
	sum := sha256.Sum256([]byte(signingInput))
	sig, err := rsa.SignPKCS1v15(rand.Reader, s.key, crypto.SHA256, sum[:])
	if err != nil {
		t.Fatal(err)
	}
	if s.tamper {
		sig[len(sig)-1] ^= 0xff
	}
	return signingInput + "." + base64.RawURLEncoding.EncodeToString(sig)
}

func TestFirebaseVerifier_SignedToken_Accepted(t *testing.T) {
	key := newSigningKey(t, "key-1")
	cs := newCertServer(t, key)
	v := newProductionVerifier(t, cs)

	spec := validSpec(key)
	claims, err := v.VerifyIDToken(context.Background(), mintToken(t, spec))
	if err != nil {
		t.Fatalf("a correctly signed token was refused: %v", err)
	}
	if cs.hits.Load() == 0 {
		t.Fatal("the signing keys were never fetched from the test server: the verifier did not run its production path")
	}
	if claims.UID != "user-123" || !claims.EmailVerified || claims.SignInProvider != "password" {
		t.Errorf("claims = %+v", claims)
	}
	if got := claims.Identities["email"]; len(got) != 1 || got[0] != "user@example.test" {
		t.Errorf("identities = %v", claims.Identities)
	}
	if !claims.AuthTime.Equal(time.Unix(spec.authAt.Unix(), 0)) {
		t.Errorf("auth time = %v, want %v", claims.AuthTime, spec.authAt)
	}
}

func TestFirebaseVerifier_SignedToken_Refusals(t *testing.T) {
	key := newSigningKey(t, "key-1")
	other := newSigningKey(t, "key-other") // never published
	cs := newCertServer(t, key)
	v := newProductionVerifier(t, cs)

	cases := []struct {
		name   string
		edit   func(*tokenSpec)
		reason string
	}{
		{"another project's audience", func(s *tokenSpec) { s.aud = "some-other-project" }, authFailInvalid},
		{"another project's issuer", func(s *tokenSpec) { s.iss = "https://securetoken.google.com/some-other-project" }, authFailInvalid},
		{"expired", func(s *tokenSpec) { s.iat, s.exp = time.Now().Add(-3*time.Hour), time.Now().Add(-2*time.Hour) }, authFailExpired},
		{"issued in the future", func(s *tokenSpec) { s.iat = time.Now().Add(time.Hour) }, authFailInvalid},
		{"empty subject", func(s *tokenSpec) { s.sub = "" }, authFailInvalid},
		{"subject over 128 characters", func(s *tokenSpec) { s.sub = strings.Repeat("u", 129) }, authFailInvalid},
		{"unsigned (alg none), as the emulator issues", func(s *tokenSpec) { s.alg, s.unsign = "none", true }, authFailInvalid},
		{"forged signature", func(s *tokenSpec) { s.tamper = true }, authFailInvalid},
		{"signed with an unpublished key under a published kid", func(s *tokenSpec) { s.key = other.priv }, authFailInvalid},
		{"signed with an unpublished key", func(s *tokenSpec) { s.key, s.kid = other.priv, other.kid }, authFailInvalid},
		{"no key id", func(s *tokenSpec) { s.noKid = true }, authFailInvalid},
		{"HS256 header", func(s *tokenSpec) { s.alg = "HS256" }, authFailInvalid},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			spec := validSpec(key)
			tc.edit(&spec)
			_, err := v.VerifyIDToken(context.Background(), mintToken(t, spec))
			if err == nil {
				t.Fatal("token accepted, want refused")
			}
			var tf *TokenFailure
			if !errors.As(err, &tf) {
				t.Fatalf("err = %T %v, want *TokenFailure", err, err)
			}
			if got := tokenFailReason(err); got != tc.reason {
				t.Errorf("auth_fail = %q, want %q (%v)", got, tc.reason, err)
			}
		})
	}

	if _, err := v.VerifyIDToken(context.Background(), ""); err == nil {
		t.Error("an empty token was accepted")
	}
}

// TestFirebaseVerifier_SignedToken_KeyFetchFailsClosed: with Google's certificates unreachable, a correctly signed
// token is refused (never waved through), and is accepted once the certificates can be fetched again.
func TestFirebaseVerifier_SignedToken_KeyFetchFailsClosed(t *testing.T) {
	key := newSigningKey(t, "key-1")
	cs := newCertServer(t, key)
	cs.fail.Store(true)
	v := newProductionVerifier(t, cs)

	tok := mintToken(t, validSpec(key))
	_, err := v.VerifyIDToken(context.Background(), tok)
	if err == nil {
		t.Fatal("a token was accepted while the signing keys could not be fetched")
	}
	if got := tokenFailReason(err); got != authFailInvalid {
		t.Errorf("auth_fail = %q, want %q", got, authFailInvalid)
	}

	cs.fail.Store(false)
	if _, err := v.VerifyIDToken(context.Background(), tok); err != nil {
		t.Fatalf("after the keys came back: %v", err)
	}
}

// TestFirebaseVerifier_SignedToken_NoRevocationCheck pins the gap the session cut covers: production verification is
// local, so a token whose user was disabled or signed out everywhere still verifies until it expires. Refusing it is
// the job of the session cut (SessionCutInterceptor) and the account status gate, not of this verifier.
func TestFirebaseVerifier_SignedToken_NoRevocationCheck(t *testing.T) {
	key := newSigningKey(t, "key-1")
	cs := newCertServer(t, key)
	v := newProductionVerifier(t, cs)
	before := cs.hits.Load()

	tok := mintToken(t, validSpec(key))
	for i := 0; i < 3; i++ {
		if _, err := v.VerifyIDToken(context.Background(), tok); err != nil {
			t.Fatalf("verify %d: %v", i, err)
		}
	}
	// The keys are cached (max-age), and no other call is made per token: nothing asks Firebase about the user.
	if got := cs.hits.Load() - before; got > 1 {
		t.Errorf("%d requests for 3 verifications, want at most 1 (the key fetch)", got)
	}
}
