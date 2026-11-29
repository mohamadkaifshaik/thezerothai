//go:build integration

package apiserver

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math/rand"
	"net/http"
	"net/url"
	"strings"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	keysv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/keys/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/keys/v1/keysv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

func wantSignInMethodUnconfirmed(t *testing.T, label string, err error) {
	t.Helper()
	if err == nil {
		t.Fatalf("%s = nil, want FAILED_PRECONDITION + SIGN_IN_METHOD_UNCONFIRMED", label)
	}
	if connect.CodeOf(err) != connect.CodeFailedPrecondition {
		t.Fatalf("%s code = %v (%v), want FAILED_PRECONDITION", label, connect.CodeOf(err), err)
	}
	var ce *connect.Error
	if !errors.As(err, &ce) {
		t.Fatalf("%s not a *connect.Error: %v", label, err)
	}
	for _, d := range ce.Details() {
		if v, verr := d.Value(); verr == nil {
			if ed, ok := v.(*commonv1.ErrorDetail); ok && ed.GetReason() == commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED {
				return
			}
		}
	}
	t.Fatalf("%s missing ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED detail: %v", label, err)
}

func signInIdp(t *testing.T, providerID, sub, email, linkToIDToken string) (uid, idToken string) {
	t.Helper()
	claimsJSON, _ := json.Marshal(map[string]any{"sub": sub, "email": email, "email_verified": true})
	req := map[string]any{
		"requestUri":        "http://localhost",
		"returnSecureToken": true,
		"postBody":          url.Values{"id_token": {string(claimsJSON)}, "providerId": {providerID}}.Encode(),
	}
	if linkToIDToken != "" {
		req["idToken"] = linkToIDToken
	}
	code, body := authEmulatorTry(t, "/identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=fake-api-key", req)
	if code != http.StatusOK {
		t.Fatalf("signInWithIdp(%s, link=%v) = %d %s, want 200", providerID, linkToIDToken != "", code, body)
	}
	var resp struct {
		LocalID string `json:"localId"`
		IDToken string `json:"idToken"`
	}
	if err := json.Unmarshal([]byte(body), &resp); err != nil || resp.LocalID == "" || resp.IDToken == "" {
		t.Fatalf("signInWithIdp(%s) decode = %v (%s)", providerID, err, body)
	}
	return resp.LocalID, resp.IDToken
}

// signInIdpAfter signs in with a federated provider until the minted token's auth_time is strictly after `after`
// (matching signInAfter's pattern for Firebase Auth's 1-second validSince/auth_time granularity, with no sleep).
func signInIdpAfter(t *testing.T, providerID, sub, email string, after int64) string {
	t.Helper()
	for range 2000 {
		_, tok := signInIdp(t, providerID, sub, email, "")
		if tokenAuthTime(t, tok) > after {
			return tok
		}
	}
	t.Fatalf("signInIdp(%s) auth_time never moved past %d", providerID, after)
	return ""
}

// TestSignInQuarantineChain_FullFlow exercises the §7 pre-removal sign-in methods quarantine chain end to end over
// the real apiserver Build handler against the Firestore and Auth emulators:
//  1. victim signs up with fake Google G1 (baseline v2);
//  2. victim's token links fake Apple A_t through signInWithIdp (as the thief);
//  3. before any cut, A_t's REMOTE RemoveKeyDevice is refused by keys' SignInTrust in enforce mode before MarkRemovedCut;
//  4. victim (G1) performs a REMOTE removal -> cut + revoke;
//  5. thief signs in as A_t: monitor passes with WARN sign_in_method_unconfirmed; enforce refuses GetMe,
//     RegisterKeyDevice, and RemoveKeyDevice with SIGN_IN_METHOD_UNCONFIRMED;
//  6. victim (G1) lists sign-in methods (A_t is UNCONFIRMED) and removes A_t -> Auth record has no apple.com,
//     cut moves, and the old A_t ID token gets TOKEN_EXPIRED on accounts:update.
func TestSignInQuarantineChain_FullFlow(t *testing.T) {
	ctx := context.Background()
	skipIfNoEmulators(t)
	cfg, err := config.Load()
	if err != nil {
		t.Fatal(err)
	}

	gSub := fmt.Sprintf("sq-google-%d", rand.Int63())
	gEmail := gSub + "@google.test"
	aSub := fmt.Sprintf("sq-apple-%d", rand.Int63())
	aEmail := aSub + "@apple.test"

	// 1. Victim signs up with fake Google G1 (baseline v2).
	uid, g1Token := signInIdp(t, "google.com", gSub, gEmail, "")

	baseFlags := func(mode config.SignInQuarantineMode) func(*config.Config) {
		return func(c *config.Config) {
			messagingOn(c)
			c.FeatureE2EEDM = flags.Spec{Name: "e2ee_dm", Mode: flags.Allowlist, Allowlist: map[string]struct{}{uid: {}}}
			c.FeatureDeviceSignOut = flags.Spec{Name: "device_sign_out", Mode: flags.Allowlist, Allowlist: map[string]struct{}{uid: {}}}
			c.FeatureSignInMethods = flags.Spec{Name: "sign_in_methods", Mode: flags.Allowlist, Allowlist: map[string]struct{}{uid: {}}}
			c.FeatureSignInQuarantine = flags.Spec{Name: "sign_in_quarantine", Mode: flags.Allowlist, Allowlist: map[string]struct{}{uid: {}}}
			c.SignInQuarantineMode = mode
		}
	}

	enforceEnv := newChainWith(t, baseFlags(config.SignInQuarantineEnforce), newUnrevokedVerifier(t))
	enforceEnv.createProfile(t, g1Token)
	enforceKeys := keysv1connect.NewKeyServiceClient(http.DefaultClient, enforceEnv.url)

	const lostDev = "sq-lost-device-0001"
	if _, err := enforceKeys.RegisterKeyDevice(ctx, authed(g1Token, &keysv1.RegisterKeyDeviceRequest{
		IdempotencyKey:     contractKey("sq-reg-lost"),
		DeviceId:           lostDev,
		SignaturePublicKey: bytes.Repeat([]byte{7}, 32),
	})); err != nil {
		t.Fatalf("register lost device: %v", err)
	}

	// 2. Thief links fake Apple A_t using the victim's live token before any removal.
	if linkedUID, _ := signInIdp(t, "apple.com", aSub, aEmail, g1Token); linkedUID != uid {
		t.Fatalf("linked uid = %q, want %q", linkedUID, uid)
	}

	// 3. Before any session cut: thief signs in as A_t and tries REMOTE RemoveKeyDevice in enforce mode -> refused
	// before MarkRemovedCut by keys' SignInTrust, with no mark written.
	_, aPreCutToken := signInIdp(t, "apple.com", aSub, aEmail, "")
	_, err = enforceKeys.RemoveKeyDevice(ctx, authed(aPreCutToken, &keysv1.RemoveKeyDeviceRequest{
		IdempotencyKey: contractKey("sq-thief-precut-rm"),
		DeviceId:       lostDev,
		Reason:         keysv1.RemoveReason_REMOVE_REASON_REMOTE,
	}))
	wantSignInMethodUnconfirmed(t, "pre-cut REMOTE RemoveKeyDevice by unconfirmed A_t", err)
	if _, merr := enforceEnv.fs.Doc("users/" + uid + "/keyDeviceRemovals/" + lostDev).Get(ctx); merr == nil {
		t.Fatal("pre-cut refused REMOTE removal wrote a removal mark")
	}

	// 4. Victim (G1) performs REMOTE removal of the lost device -> writes session cut + revokes refresh tokens.
	_, g1FreshToken := signInIdp(t, "google.com", gSub, gEmail, "")
	rmResp, err := enforceKeys.RemoveKeyDevice(ctx, authed(g1FreshToken, &keysv1.RemoveKeyDeviceRequest{
		IdempotencyKey: contractKey("sq-owner-rm"),
		DeviceId:       lostDev,
		Reason:         keysv1.RemoveReason_REMOVE_REASON_REMOTE,
	}))
	if err != nil || !rmResp.Msg.GetOtherSessionsEnded() {
		t.Fatalf("victim REMOTE removal = %v, %v; want other_sessions_ended=true", rmResp, err)
	}

	// 5. Thief signs in freshly as A_t (auth_time >= cut).
	_, aPostCutToken := signInIdp(t, "apple.com", aSub, aEmail, "")

	// 5a. Monitor mode: GetMe, RegisterKeyDevice, RemoveKeyDevice pass and emit WARN sign_in_method_unconfirmed.
	monitorEnv := newChainWith(t, baseFlags(config.SignInQuarantineMonitor), newUnrevokedVerifier(t))
	monitorKeys := keysv1connect.NewKeyServiceClient(http.DefaultClient, monitorEnv.url)
	if _, err := monitorEnv.identity.GetMe(ctx, authed(aPostCutToken, &identityv1.GetMeRequest{})); err != nil {
		t.Fatalf("monitor GetMe(A_t): %v", err)
	}
	if !strings.Contains(monitorEnv.logs.String(), "sign_in_method_unconfirmed") {
		t.Errorf("monitor mode did not log sign_in_method_unconfirmed: %s", monitorEnv.logs.String())
	}
	const thiefDev = "sq-thief-device-001"
	if _, err := monitorKeys.RegisterKeyDevice(ctx, authed(aPostCutToken, &keysv1.RegisterKeyDeviceRequest{
		IdempotencyKey:     contractKey("sq-mon-reg"),
		DeviceId:           thiefDev,
		SignaturePublicKey: bytes.Repeat([]byte{8}, 32),
	})); err != nil {
		t.Fatalf("monitor RegisterKeyDevice(A_t): %v", err)
	}
	if _, err := monitorKeys.RemoveKeyDevice(ctx, authed(aPostCutToken, &keysv1.RemoveKeyDeviceRequest{
		IdempotencyKey: contractKey("sq-mon-rm"),
		DeviceId:       thiefDev,
		Reason:         keysv1.RemoveReason_REMOVE_REASON_SIGN_OUT,
	})); err != nil {
		t.Fatalf("monitor RemoveKeyDevice(A_t): %v", err)
	}

	// 5b. Enforce mode: GetMe, RegisterKeyDevice, RemoveKeyDevice all refuse with SIGN_IN_METHOD_UNCONFIRMED.
	_, err = enforceEnv.identity.GetMe(ctx, authed(aPostCutToken, &identityv1.GetMeRequest{}))
	wantSignInMethodUnconfirmed(t, "enforce GetMe(A_t)", err)

	_, err = enforceKeys.RegisterKeyDevice(ctx, authed(aPostCutToken, &keysv1.RegisterKeyDeviceRequest{
		IdempotencyKey:     contractKey("sq-enf-reg"),
		DeviceId:           "sq-thief-device-002",
		SignaturePublicKey: bytes.Repeat([]byte{9}, 32),
	}))
	wantSignInMethodUnconfirmed(t, "enforce RegisterKeyDevice(A_t)", err)

	_, err = enforceKeys.RemoveKeyDevice(ctx, authed(aPostCutToken, &keysv1.RemoveKeyDeviceRequest{
		IdempotencyKey: contractKey("sq-enf-rm"),
		DeviceId:       "sq-thief-device-002",
		Reason:         keysv1.RemoveReason_REMOVE_REASON_REMOTE,
	}))
	wantSignInMethodUnconfirmed(t, "enforce RemoveKeyDevice(A_t)", err)

	// 6. Victim signs in freshly with G1 strictly after A_t's auth_time (so RemoveSignInMethod's RevokeRefreshTokens
	// moves validSince strictly past A_t's token second), lists sign-in methods -> A_t is UNCONFIRMED, then removes A_t.
	g1ReviewToken := signInIdpAfter(t, "google.com", gSub, gEmail, tokenAuthTime(t, aPostCutToken))
	listResp, err := enforceEnv.identity.ListSignInMethods(ctx, authed(g1ReviewToken, &identityv1.ListSignInMethodsRequest{}))
	if err != nil {
		t.Fatalf("ListSignInMethods: %v", err)
	}
	var appleRef string
	for _, m := range listResp.Msg.GetMethods() {
		if m.GetProviderId() == "apple.com" {
			appleRef = m.GetMethodRef()
			if m.GetState() != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_UNCONFIRMED {
				t.Errorf("apple.com state = %v, want UNCONFIRMED", m.GetState())
			}
		}
	}
	if appleRef == "" {
		t.Fatalf("apple.com missing from ListSignInMethods: %+v", listResp.Msg.GetMethods())
	}

	beforeVS := validSince(t, cfg.ProjectID, uid)
	remMethodResp, err := enforceEnv.identity.RemoveSignInMethod(ctx, authed(g1ReviewToken, &identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: contractKey("sq-rm-apple"),
		MethodRef:      appleRef,
	}))
	if err != nil {
		t.Fatalf("RemoveSignInMethod(apple.com): %v", err)
	}
	if !remMethodResp.Msg.GetOtherSessionsEnded() {
		t.Error("other_sessions_ended = false, want true")
	}
	for _, m := range remMethodResp.Msg.GetMethods() {
		if m.GetProviderId() == "apple.com" {
			t.Fatalf("apple.com still present after RemoveSignInMethod: %+v", remMethodResp.Msg.GetMethods())
		}
	}
	if afterVS := validSince(t, cfg.ProjectID, uid); afterVS < beforeVS {
		t.Errorf("validSince moved backwards: %d -> %d", beforeVS, afterVS)
	}
	// Old A_t ID token is rejected by Identity Toolkit after revoke.
	if updCode, updBody := authEmulatorTry(t, "/identitytoolkit.googleapis.com/v1/accounts:update?key=fake-api-key", map[string]any{
		"idToken": aPostCutToken, "displayName": "thief-after-unlink",
	}); updCode == http.StatusOK || !strings.Contains(updBody, "TOKEN_EXPIRED") {
		t.Errorf("A_t token accounts:update after RemoveSignInMethod = %d %s, want TOKEN_EXPIRED", updCode, updBody)
	}
}
