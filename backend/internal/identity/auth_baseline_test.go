package identity

import (
	"bytes"
	"context"
	"log/slog"
	"reflect"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"
	fbauth "firebase.google.com/go/v4/auth"
	"google.golang.org/protobuf/proto"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

const (
	auditUID     = "uid-audit-1"
	auditEmail   = "Alice@Example.com"
	auditGoogle  = "g-sub-1"
	auditPwEmail = "alice@example.com"
)

type auditHarness struct {
	svc  *service
	repo *fakeRepo
	auth *fakeAuthClient
	out  *bytes.Buffer
}

func newAuditHarness(t *testing.T, audit bool, withSignup bool, providers ...*fbauth.UserInfo) *auditHarness {
	t.Helper()
	h := &auditHarness{repo: newFakeRepo(), auth: newFakeAuthClient(&opLog{}), out: &bytes.Buffer{}}
	log := slog.New(slog.NewJSONHandler(h.out, &slog.HandlerOptions{Level: slog.LevelDebug}))
	opts := []Option{WithAuthIdentityAudit(audit, log)}
	if withSignup {
		opts = append(opts, WithSignupAuth(h.auth, log))
	}
	h.svc = New(h.repo, NewCache(time.Minute), time.Hour, opts...).(*service)
	// A fixed clock: the harnesses are compared field for field, so CreatedAt must not depend on when each ran.
	h.svc.now = func() time.Time { return time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC) }
	if providers == nil {
		providers = []*fbauth.UserInfo{
			{ProviderID: "google.com", UID: auditGoogle},
			{ProviderID: "password", UID: auditPwEmail},
		}
	}
	h.auth.users[auditUID] = &fbauth.UserRecord{
		UserInfo:         &fbauth.UserInfo{UID: auditUID, Email: auditEmail},
		ProviderUserInfo: providers,
	}
	if _, err := h.svc.CreateProfile(context.Background(), auditUID, validKey, "alice", "Alice"); err != nil {
		t.Fatalf("CreateProfile: %v", err)
	}
	// CreateProfile warmed the cache; evict so the first GetMe reads users/{uid} like a fresh session does.
	h.svc.cache.InvalidateProfile(auditUID)
	h.out.Reset() // drop the sign-up lines; only GetMe output matters below
	return h
}

func claimsCtx(c authn.Claims) context.Context {
	c.UID = auditUID
	return authn.WithClaims(context.Background(), c)
}

func googleClaims(subject string) authn.Claims {
	return authn.Claims{SignInProvider: "google.com", Identities: map[string][]string{"google.com": {subject}}}
}

func TestCreateProfile_WritesAuthBaseline(t *testing.T) {
	t.Parallel()
	oplog := &opLog{}
	repo := newFakeRepo()
	auth := newFakeAuthClient(oplog)
	auth.users[auditUID] = &fbauth.UserRecord{
		UserInfo: &fbauth.UserInfo{UID: auditUID, Email: auditEmail},
		ProviderUserInfo: []*fbauth.UserInfo{
			{ProviderID: "google.com", UID: auditGoogle},
			{ProviderID: "password", UID: auditPwEmail},
		},
	}
	svc := New(repo, NewCache(time.Minute), time.Hour, WithSignupAuth(auth, slog.New(slog.NewJSONHandler(&bytes.Buffer{}, nil)))).(*service)
	if _, err := svc.CreateProfile(context.Background(), auditUID, validKey, "alice", "Alice"); err != nil {
		t.Fatal(err)
	}
	// 0 extra reads: the one Auth GetUser the sign-up check always made, and no repo read at all.
	oplog.mu.Lock()
	authGets := 0
	for _, op := range oplog.ops {
		if op == "auth.GetUser" {
			authGets++
		}
	}
	oplog.mu.Unlock()
	if authGets != 1 || repo.getProfileCalls != 0 || repo.createCalls != 1 {
		t.Fatalf("auth GetUser=%d repo gets=%d creates=%d, want 1/0/1", authGets, repo.getProfileCalls, repo.createCalls)
	}
	enc := repo.profiles[auditUID].AuthBaselineEnc
	if enc == "" {
		t.Fatal("no baseline stored")
	}
	// No email in any form (hashed or raw) and no password subject: only federated subjects are baselined.
	for _, raw := range []string{auditGoogle, auditPwEmail, strings.ToLower(auditEmail), auditEmail, sha256Hex(auditPwEmail), sha256Hex(strings.ToLower(auditEmail))} {
		if strings.Contains(enc, raw) {
			t.Fatalf("baseline holds a value it must not (%q): %s", raw, enc)
		}
	}
	b := decodeAuthBaseline(enc)
	if b.V != AuthBaselineVersionV2 || !b.IsV2() || b.Version() != AuthBaselineVersionV2 {
		t.Errorf("version = %d (IsV2=%v), want 2", b.V, b.IsV2())
	}
	if !b.Password {
		t.Error("expected Password=true when password provider is present")
	}
	if _, hasPw := b.Subjects["password"]; hasPw {
		t.Errorf("baseline must not keep the password provider (its subject is the email): %v", b.Subjects)
	}
	if !reflect.DeepEqual(b.Subjects["google.com"], []string{sha256Hex(auditGoogle)}) {
		t.Errorf("subjects = %v", b.Subjects)
	}
}

func TestCreateProfile_WritesAuthBaselineV2(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name         string
		providers    []*fbauth.UserInfo
		claims       *authn.Claims
		wantPassword bool
		wantGoogle   bool
	}{
		{
			name:         "google only sets v2 and password=false",
			providers:    []*fbauth.UserInfo{{ProviderID: "google.com", UID: auditGoogle}},
			wantPassword: false,
			wantGoogle:   true,
		},
		{
			name:         "password only sets v2 and password=true",
			providers:    []*fbauth.UserInfo{{ProviderID: "password", UID: auditPwEmail}},
			wantPassword: true,
			wantGoogle:   false,
		},
		{
			name: "google + password sets both",
			providers: []*fbauth.UserInfo{
				{ProviderID: "google.com", UID: auditGoogle},
				{ProviderID: "password", UID: auditPwEmail},
			},
			wantPassword: true,
			wantGoogle:   true,
		},
		{
			name:         "sign_in_provider password in claims sets password=true even without provider entry",
			providers:    []*fbauth.UserInfo{{ProviderID: "google.com", UID: auditGoogle}},
			claims:       &authn.Claims{UID: auditUID, SignInProvider: authn.SignInProviderPassword},
			wantPassword: true,
			wantGoogle:   true,
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			repo := newFakeRepo()
			auth := newFakeAuthClient(&opLog{})
			auth.users[auditUID] = &fbauth.UserRecord{
				UserInfo:         &fbauth.UserInfo{UID: auditUID, Email: auditEmail},
				ProviderUserInfo: tt.providers,
			}
			svc := New(repo, NewCache(time.Minute), time.Hour, WithSignupAuth(auth, slog.New(slog.NewJSONHandler(&bytes.Buffer{}, nil)))).(*service)
			ctx := context.Background()
			if tt.claims != nil {
				ctx = authn.WithClaims(ctx, *tt.claims)
			}
			if _, err := svc.CreateProfile(ctx, auditUID, validKey, "alice", "Alice"); err != nil {
				t.Fatalf("CreateProfile: %v", err)
			}
			p := repo.profiles[auditUID]
			b := p.AuthBaseline()
			if b == nil || !b.IsV2() || b.V != AuthBaselineVersionV2 {
				t.Fatalf("baseline = %+v, want v2", b)
			}
			if b.Password != tt.wantPassword {
				t.Errorf("Password = %v, want %v", b.Password, tt.wantPassword)
			}
			if gotGoogle := len(b.Subjects["google.com"]) == 1; gotGoogle != tt.wantGoogle {
				t.Errorf("has google subject = %v, want %v (subjects=%v)", gotGoogle, tt.wantGoogle, b.Subjects)
			}
			if b.ConfirmedAt != nil {
				t.Errorf("ConfirmedAt = %v, want nil at signup", b.ConfirmedAt)
			}
		})
	}
}

func TestAuthBaseline_EncodeDecodeAndEquality(t *testing.T) {
	t.Parallel()
	loc := time.FixedZone("IST", 5*3600+30*60)
	tIST := time.Date(2026, 11, 29, 15, 30, 0, 0, loc)
	tUTC := tIST.UTC()
	zeroTime := time.Time{}

	// Nil encodes to empty string and decodes back to nil.
	if enc := encodeAuthBaseline(nil); enc != "" {
		t.Fatalf("encode(nil) = %q, want empty", enc)
	}
	if dec := decodeAuthBaseline(""); dec != nil {
		t.Fatalf("decode('') = %+v, want nil", dec)
	}
	if dec := decodeAuthBaseline("{not-json"); dec != nil {
		t.Fatalf("decode(bad) = %+v, want nil", dec)
	}

	// v1 baseline preserves V=0 across encode/decode/userDoc round-trip (no silent v:1 mutation).
	v1 := &AuthBaseline{Subjects: map[string][]string{"google.com": {sha256Hex("g1")}}}
	v1Enc := encodeAuthBaseline(v1)
	v1Dec := decodeAuthBaseline(v1Enc)
	if v1Dec.V != 0 || v1Dec.Version() != AuthBaselineVersionV1 || v1Dec.IsV2() {
		t.Fatalf("v1 decode = %+v (Version=%d IsV2=%v)", v1Dec, v1Dec.Version(), v1Dec.IsV2())
	}
	pV1 := Profile{UserID: "u", AuthBaselineEnc: v1Enc}
	if got := profileToDoc(pV1).toProfile("u"); got != pV1 {
		t.Fatalf("v1 Profile equality failed after round trip: %q vs %q", got.AuthBaselineEnc, pV1.AuthBaselineEnc)
	}

	// v2 baseline with ConfirmedAt normalizes timezone to UTC so Profile == Profile holds.
	v2IST := &AuthBaseline{Subjects: map[string][]string{"apple.com": {sha256Hex("a1")}}, Password: true, V: 2, ConfirmedAt: &tIST}
	v2UTC := &AuthBaseline{Subjects: map[string][]string{"apple.com": {sha256Hex("a1")}}, Password: true, V: 2, ConfirmedAt: &tUTC}
	if encodeAuthBaseline(v2IST) != encodeAuthBaseline(v2UTC) {
		t.Fatalf("UTC normalization mismatch: %q vs %q", encodeAuthBaseline(v2IST), encodeAuthBaseline(v2UTC))
	}
	pV2 := Profile{UserID: "u", AuthBaselineEnc: encodeAuthBaseline(v2UTC)}
	if got := profileToDoc(pV2).toProfile("u"); got != pV2 {
		t.Fatalf("v2 Profile equality failed after round trip: %q vs %q", got.AuthBaselineEnc, pV2.AuthBaselineEnc)
	}

	// Zero *time.Time is dropped during encoding.
	v2Zero := &AuthBaseline{V: 2, ConfirmedAt: &zeroTime}
	if dec := decodeAuthBaseline(encodeAuthBaseline(v2Zero)); dec.ConfirmedAt != nil {
		t.Errorf("zero ConfirmedAt should encode as omitted, got %v", dec.ConfirmedAt)
	}
}

func TestAuthBaseline_TrustsMethod(t *testing.T) {
	t.Parallel()
	v1 := &AuthBaseline{Subjects: map[string][]string{"google.com": {sha256Hex("g1")}}}
	v2PwTrue := &AuthBaseline{V: 2, Password: true, Subjects: map[string][]string{"google.com": {sha256Hex("g1")}}}
	v2PwFalse := &AuthBaseline{V: 2, Password: false, Subjects: map[string][]string{"apple.com": {sha256Hex("a1")}}}

	tests := []struct {
		name     string
		b        *AuthBaseline
		provider string
		subjects []string
		want     bool
	}{
		{"nil baseline password", nil, authn.SignInProviderPassword, nil, false},
		{"nil baseline google", nil, authn.SignInProviderGoogle, []string{"g1"}, false},
		{"v1 trusts password", v1, authn.SignInProviderPassword, nil, true},
		{"v1 trusts known google", v1, authn.SignInProviderGoogle, []string{"g1"}, true},
		{"v1 rejects unknown google", v1, authn.SignInProviderGoogle, []string{"g-thief"}, false},
		{"v2 password=true trusts password", v2PwTrue, authn.SignInProviderPassword, nil, true},
		{"v2 password=false rejects password", v2PwFalse, authn.SignInProviderPassword, nil, false},
		{"v2 trusts known apple", v2PwFalse, authn.SignInProviderApple, []string{"a1"}, true},
		{"v2 rejects unknown apple", v2PwFalse, authn.SignInProviderApple, []string{"a-thief"}, false},
		{"v2 rejects mixed known+unknown subjects", v2PwTrue, authn.SignInProviderGoogle, []string{"g1", "g-thief"}, false},
		{"v2 rejects empty subjects for federated", v2PwTrue, authn.SignInProviderGoogle, nil, false},
		{"v2 rejects empty string subject", v2PwTrue, authn.SignInProviderGoogle, []string{""}, false},
		{"v2 rejects anonymous", v2PwTrue, authn.SignInProviderAnonymous, []string{"x"}, false},
		{"v2 rejects phone", v2PwTrue, "phone", []string{"+15551234567"}, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			if got := tt.b.TrustsMethod(tt.provider, tt.subjects); got != tt.want {
				t.Errorf("TrustsMethod(%q, %v) = %v, want %v", tt.provider, tt.subjects, got, tt.want)
			}
		})
	}
}

func TestAuthBaseline_MethodRef(t *testing.T) {
	t.Parallel()
	if got := MethodRef(authn.SignInProviderPassword, "alice@example.com"); got != "password" {
		t.Errorf("password MethodRef = %q, want password", got)
	}
	if got := MethodRef(authn.SignInProviderPassword, ""); got != "password" {
		t.Errorf("password empty subject MethodRef = %q, want password", got)
	}
	gRef := MethodRef(authn.SignInProviderGoogle, "g-sub-1")
	wantG := "google.com:" + sha256Hex("g-sub-1")[:16]
	if gRef != wantG || len(gRef) != len("google.com:")+16 {
		t.Errorf("google MethodRef = %q, want %q", gRef, wantG)
	}
	if aRef := MethodRef(authn.SignInProviderApple, "a-sub-1"); aRef != "apple.com:"+sha256Hex("a-sub-1")[:16] {
		t.Errorf("apple MethodRef = %q", aRef)
	}
	if MethodRef(authn.SignInProviderGoogle, "") != "" {
		t.Error("empty federated subject must return empty MethodRef")
	}
	if MethodRef("phone", "+1555") != "" || MethodRef(authn.SignInProviderAnonymous, "anon") != "" {
		t.Error("unsupported provider must return empty MethodRef")
	}
}

func TestGetMe_AuthIdentityAudit(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name     string
		claims   authn.Claims
		wantWarn bool
	}{
		{name: "matching google identity", claims: googleClaims(auditGoogle)},
		{name: "a password sign-in is not audited", claims: authn.Claims{
			SignInProvider: "password", Identities: map[string][]string{"email": {auditPwEmail}}}},
		{name: "unknown google subject (an attacker-linked identity signs in)", claims: googleClaims("g-attacker"), wantWarn: true},
		{name: "a federated provider with no baseline entry", claims: authn.Claims{
			SignInProvider: "apple.com", Identities: map[string][]string{"apple.com": {"a-sub"}}}, wantWarn: true},
		{name: "a google sign-in with no identities cannot be judged", claims: authn.Claims{SignInProvider: "google.com"}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			h := newAuditHarness(t, true, true)
			getsBefore := h.repo.getProfileCalls
			if _, err := h.svc.GetMe(claimsCtx(tt.claims), auditUID); err != nil {
				t.Fatalf("GetMe must never fail on a mismatch: %v", err)
			}
			if h.repo.getProfileCalls-getsBefore != 1 {
				t.Errorf("GetMe profile reads = %d, want exactly 1 (the audit adds none)", h.repo.getProfileCalls-getsBefore)
			}
			out := h.out.String()
			gotWarn := strings.Contains(out, `"msg":"auth_identity_unrecognized"`)
			if gotWarn != tt.wantWarn {
				t.Fatalf("warn = %v, want %v; log: %s", gotWarn, tt.wantWarn, out)
			}
			if !tt.wantWarn {
				if strings.Contains(out, `"level":"WARN"`) {
					t.Fatalf("unexpected warning: %s", out)
				}
				return
			}
			if strings.Count(out, "auth_identity_unrecognized") != 1 || !strings.Contains(out, `"level":"WARN"`) {
				t.Errorf("want exactly one WARN line: %s", out)
			}
			if !strings.Contains(out, `"token_subject_hash"`) || !strings.Contains(out, `"uid_hash"`) {
				t.Errorf("missing hashed fields: %s", out)
			}
			for _, raw := range []string{auditUID, auditGoogle, "g-attacker", "a-sub", auditPwEmail, "example.com"} {
				if strings.Contains(out, raw) {
					t.Errorf("log leaks raw value %q: %s", raw, out)
				}
			}
		})
	}
}

// The headline attack: a password-only account (empty baseline, no federated subjects) has an attacker's Google
// identity linked via a stolen token. The later google.com sign-in must warn — the empty baseline reads as "known, no
// federated subjects", so any federated subject is unrecognized.
func TestGetMe_AuthIdentityAudit_PasswordOnlyVictim(t *testing.T) {
	t.Parallel()
	h := newAuditHarness(t, true, true, &fbauth.UserInfo{ProviderID: "password", UID: auditPwEmail})
	if h.repo.profiles[auditUID].AuthBaselineEnc == "" {
		t.Fatal("a password-only account must still get a present (empty) baseline")
	}
	if _, err := h.svc.GetMe(claimsCtx(googleClaims("g-attacker")), auditUID); err != nil {
		t.Fatal(err)
	}
	out := h.out.String()
	if strings.Count(out, "auth_identity_unrecognized") != 1 || !strings.Contains(out, `"level":"WARN"`) {
		t.Errorf("a federated link onto a password-only account must warn: %s", out)
	}
}

// The audit runs after the cache-or-repo lookup, so a cache hit is audited too: a second GetMe (served from cache)
// still warns. This guards against the audit being moved into the repo-read branch only.
func TestGetMe_AuthIdentityAudit_WarnsOnCacheHit(t *testing.T) {
	t.Parallel()
	h := newAuditHarness(t, true, true)
	before := h.repo.getProfileCalls
	for i := 0; i < 2; i++ {
		if _, err := h.svc.GetMe(claimsCtx(googleClaims("g-attacker")), auditUID); err != nil {
			t.Fatal(err)
		}
	}
	if got := h.repo.getProfileCalls - before; got != 1 {
		t.Fatalf("profile reads = %d, want 1 (second GetMe is a cache hit)", got)
	}
	if n := strings.Count(h.out.String(), "auth_identity_unrecognized"); n != 2 {
		t.Errorf("want a warn on both the repo-read and the cache-hit GetMe, got %d", n)
	}
}

// Warn-only: the same GetMe answer with a matching and a hostile token, and with the audit off.
func TestGetMe_AuthIdentityAudit_ResponseUnchanged(t *testing.T) {
	t.Parallel()
	good := newAuditHarness(t, true, true)
	bad := newAuditHarness(t, true, true)
	off := newAuditHarness(t, false, true)
	wantRes, err := good.svc.GetMe(claimsCtx(googleClaims(auditGoogle)), auditUID)
	if err != nil {
		t.Fatal(err)
	}
	// The wire answer too: the serialized GetMeResponse must be byte-identical.
	wire := func(h *auditHarness, c authn.Claims) []byte {
		resp, err := NewServer(h.svc).GetMe(claimsCtx(c), connect.NewRequest(&identityv1.GetMeRequest{}))
		if err != nil {
			t.Fatalf("Server.GetMe: %v", err)
		}
		b, err := proto.MarshalOptions{Deterministic: true}.Marshal(resp.Msg)
		if err != nil {
			t.Fatal(err)
		}
		return b
	}
	wantWire := wire(good, googleClaims(auditGoogle))
	for name, h := range map[string]*auditHarness{"mismatch": bad, "audit off": off} {
		hostile := googleClaims("g-attacker")
		res, err := h.svc.GetMe(claimsCtx(hostile), auditUID)
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		if !reflect.DeepEqual(res, wantRes) {
			t.Errorf("%s: GetMe answer changed:\n got %+v\nwant %+v", name, res, wantRes)
		}
		if got := wire(h, hostile); !bytes.Equal(got, wantWire) {
			t.Errorf("%s: serialized GetMeResponse differs from the matching-token answer", name)
		}
	}
	if !strings.Contains(bad.out.String(), "auth_identity_unrecognized") {
		t.Error("mismatch run should have warned")
	}
}

func TestGetMe_AuthIdentityAudit_OffNeverLogsOrReads(t *testing.T) {
	t.Parallel()
	h := newAuditHarness(t, false, true)
	before := h.repo.getProfileCalls
	if _, err := h.svc.GetMe(claimsCtx(googleClaims("g-attacker")), auditUID); err != nil {
		t.Fatal(err)
	}
	if h.out.Len() != 0 {
		t.Errorf("audit off must log nothing, got %s", h.out.String())
	}
	if h.repo.getProfileCalls-before != 1 {
		t.Errorf("profile reads = %d, want 1", h.repo.getProfileCalls-before)
	}
}

// An account created before the baseline existed (or without the sign-up check wired) is never warned about.
func TestGetMe_AuthIdentityAudit_NoBaselineNoWarn(t *testing.T) {
	t.Parallel()
	h := newAuditHarness(t, true, false)
	if h.repo.profiles[auditUID].AuthBaselineEnc != "" {
		t.Fatal("no sign-up check wired, so no baseline expected")
	}
	if _, err := h.svc.GetMe(claimsCtx(googleClaims("g-attacker")), auditUID); err != nil {
		t.Fatal(err)
	}
	out := h.out.String()
	if strings.Contains(out, `"level":"WARN"`) || strings.Contains(out, "auth_identity_unrecognized") {
		t.Errorf("no baseline must not warn: %s", out)
	}
	if !strings.Contains(out, "auth_baseline_absent") || !strings.Contains(out, `"level":"DEBUG"`) {
		t.Errorf("want a debug auth_baseline_absent: %s", out)
	}
}

// A request with no claims in the context (not reachable through the interceptor chain) is skipped, not an error.
func TestGetMe_AuthIdentityAudit_NoClaimsSkipped(t *testing.T) {
	t.Parallel()
	h := newAuditHarness(t, true, true)
	if _, err := h.svc.GetMe(context.Background(), auditUID); err != nil {
		t.Fatal(err)
	}
	if h.out.Len() != 0 {
		t.Errorf("no claims must log nothing: %s", h.out.String())
	}
}

// UpdateProfile rewrites the whole document; the baseline must survive it (userDoc round trip).
func TestAuthBaseline_SurvivesProfileRoundTrip(t *testing.T) {
	t.Parallel()
	p := Profile{UserID: "u", AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{Subjects: map[string][]string{"google.com": {"x"}}})}
	if got := profileToDoc(p).toProfile("u").AuthBaselineEnc; got != p.AuthBaselineEnc {
		t.Fatalf("baseline lost on a whole-doc rewrite: %q vs %q", got, p.AuthBaselineEnc)
	}
}
