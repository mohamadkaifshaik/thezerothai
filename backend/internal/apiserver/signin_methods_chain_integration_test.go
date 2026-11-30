//go:build integration

package apiserver

import (
	"context"
	"encoding/json"
	"fmt"
	"math/rand"
	"net/http"
	"net/url"
	"strings"
	"testing"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// TestSignInMethodsChain_ListConfirmRemove exercises ListSignInMethods, ConfirmSignInMethods, and RemoveSignInMethod
// (including session cut, baseline prune, refresh-token revoke, and retry when already gone) over the full wired
// apiserver Build chain against the Firestore and Firebase Auth emulators.
func TestSignInMethodsChain_ListConfirmRemove(t *testing.T) {
	ctx := context.Background()
	skipIfNoEmulators(t)
	cfg, err := config.Load()
	if err != nil {
		t.Fatal(err)
	}

	uid, email, sess := passwordAccount(t, cfg.ProjectID)
	env := newChainWith(t, func(c *config.Config) {
		c.FeatureSignInMethods = flags.Spec{
			Name:      "sign_in_methods",
			Mode:      flags.Allowlist,
			Allowlist: map[string]struct{}{uid: {}},
		}
	}, newUnrevokedVerifier(t))
	env.createProfile(t, sess.idToken)

	// Link a federated Google identity to the password account via accounts:signInWithIdp.
	gSub := fmt.Sprintf("sm-link-%d", rand.Int63())
	gEmail := gSub + "@google.test"
	claimsJSON, _ := json.Marshal(map[string]any{"sub": gSub, "email": gEmail, "email_verified": true})
	code, body := authEmulatorTry(t, "/identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=fake-api-key", map[string]any{
		"idToken":           sess.idToken,
		"requestUri":        "http://localhost",
		"returnSecureToken": true,
		"postBody":          url.Values{"id_token": {string(claimsJSON)}, "providerId": {"google.com"}}.Encode(),
	})
	if code != http.StatusOK {
		t.Fatalf("link google.com = %d %s, want 200", code, body)
	}

	// Sign in fresh with password so the new token carries both password and google.com in firebase.identities.
	fresh := signInAfter(t, email, sess.authTime)
	idClient := identityv1connect.NewIdentityServiceClient(http.DefaultClient, env.url)

	// 1. GetMe reports sign_in_methods_need_review=true because google.com is not in the sign-up baseline.
	meResp, err := idClient.GetMe(ctx, authed(fresh.idToken, &identityv1.GetMeRequest{}))
	if err != nil {
		t.Fatalf("GetMe: %v", err)
	}
	if !meResp.Msg.GetSignInMethodsNeedReview() {
		t.Error("GetMe.sign_in_methods_need_review = false, want true for unconfirmed linked google.com")
	}

	// 2. ListSignInMethods returns password (CONFIRMED, current) and google.com (UNCONFIRMED, not current, full email).
	listResp, err := idClient.ListSignInMethods(ctx, authed(fresh.idToken, &identityv1.ListSignInMethodsRequest{}))
	if err != nil {
		t.Fatalf("ListSignInMethods: %v", err)
	}
	if listResp.Msg.GetNextCursor() != "" {
		t.Errorf("next_cursor = %q, want empty", listResp.Msg.GetNextCursor())
	}
	var googleRef string
	for _, m := range listResp.Msg.GetMethods() {
		switch m.GetProviderId() {
		case "password":
			if m.GetState() != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_CONFIRMED || !m.GetCurrent() {
				t.Errorf("password method = %+v, want CONFIRMED + current", m)
			}
		case "google.com":
			googleRef = m.GetMethodRef()
			if m.GetState() != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_UNCONFIRMED || m.GetCurrent() || m.GetEmail() != gEmail {
				t.Errorf("google.com method = %+v, want UNCONFIRMED, !current, email=%q", m, gEmail)
			}
		}
	}
	if googleRef == "" {
		t.Fatalf("google.com missing from ListSignInMethods: %+v", listResp.Msg.GetMethods())
	}

	// 3. ConfirmSignInMethods confirms google.com; GetMe.sign_in_methods_need_review becomes false.
	confResp, err := idClient.ConfirmSignInMethods(ctx, authed(fresh.idToken, &identityv1.ConfirmSignInMethodsRequest{
		IdempotencyKey: contractKey("sm-confirm"),
		MethodRefs:     []string{googleRef},
	}))
	if err != nil {
		t.Fatalf("ConfirmSignInMethods: %v", err)
	}
	for _, m := range confResp.Msg.GetMethods() {
		if m.GetState() != identityv1.SignInMethodState_SIGN_IN_METHOD_STATE_CONFIRMED {
			t.Errorf("after confirm, %s state = %v, want CONFIRMED", m.GetProviderId(), m.GetState())
		}
	}
	meAfterConfirm, err := idClient.GetMe(ctx, authed(fresh.idToken, &identityv1.GetMeRequest{}))
	if err != nil {
		t.Fatalf("GetMe after confirm: %v", err)
	}
	if meAfterConfirm.Msg.GetSignInMethodsNeedReview() {
		t.Error("GetMe.sign_in_methods_need_review = true after confirming google.com, want false")
	}

	// 4. RemoveSignInMethod unlinks google.com, writes sessionsValidAfter cut, prunes baseline, and revokes refresh tokens.
	beforeVS := validSince(t, cfg.ProjectID, uid)
	remKey := contractKey("sm-remove")
	remResp, err := idClient.RemoveSignInMethod(ctx, authed(fresh.idToken, &identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: remKey,
		MethodRef:      googleRef,
	}))
	if err != nil {
		t.Fatalf("RemoveSignInMethod: %v", err)
	}
	if !remResp.Msg.GetOtherSessionsEnded() {
		t.Error("other_sessions_ended = false, want true")
	}
	if len(remResp.Msg.GetMethods()) != 1 || remResp.Msg.GetMethods()[0].GetProviderId() != "password" {
		t.Fatalf("remaining methods = %+v, want only password", remResp.Msg.GetMethods())
	}
	afterVS := validSince(t, cfg.ProjectID, uid)
	if afterVS < fresh.authTime || afterVS <= beforeVS {
		t.Errorf("validSince %d -> %d, want moved to >= %d", beforeVS, afterVS, fresh.authTime)
	}
	// Pre-removal token is rejected by Identity Toolkit after revoke.
	if updCode, updBody := authEmulatorTry(t, "/identitytoolkit.googleapis.com/v1/accounts:update?key=fake-api-key", map[string]any{
		"idToken": sess.idToken, "displayName": "stale-session",
	}); updCode == http.StatusOK || !strings.Contains(updBody, "TOKEN_EXPIRED") {
		t.Errorf("stale token accounts:update = %d %s, want TOKEN_EXPIRED", updCode, updBody)
	}

	// 5. Retry with the same idempotency_key after google.com is already gone: skips unlink, still succeeds.
	retryResp, err := idClient.RemoveSignInMethod(ctx, authed(fresh.idToken, &identityv1.RemoveSignInMethodRequest{
		IdempotencyKey: remKey,
		MethodRef:      googleRef,
	}))
	if err != nil {
		t.Fatalf("RemoveSignInMethod retry: %v", err)
	}
	if !retryResp.Msg.GetOtherSessionsEnded() || len(retryResp.Msg.GetMethods()) != 1 {
		t.Fatalf("retry response = %+v, want other_sessions_ended=true and 1 remaining method", retryResp.Msg)
	}
}
