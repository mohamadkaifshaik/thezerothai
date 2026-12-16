//go:build integration

package apiserver

// The revocation check (auth audit P1-2) over the real Build chain (Firestore and Auth emulators) with a token that
// production still accepts: Firebase revoked the account's tokens out of band (a password reset, the console's
// "revoke sessions", an Admin SDK RevokeRefreshTokens) and the ID token, issued before that, has not expired yet.
// unrevokedVerifier accepts such a token as production's VerifyIDToken does, so what refuses it here is the
// RevocationInterceptor alone: on the sensitive procedures always, everywhere else only with AUTH_REVOCATION_CHECK=all.

import (
	"context"
	"fmt"
	"testing"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// revokeOutOfBand moves the account's Firebase validSince to `at` (unix seconds) the way an Admin SDK
// RevokeRefreshTokens does, without touching the API's own session cut.
func revokeOutOfBand(t *testing.T, projectID, uid string, at int64) {
	t.Helper()
	authEmulatorPost(t, fmt.Sprintf("/identitytoolkit.googleapis.com/v1/projects/%s/accounts:update", projectID),
		map[string]any{"localId": uid, "validSince": fmt.Sprint(at)}, true)
}

func TestRevocationChain_RevokedTokenOnSensitiveRPC(t *testing.T) {
	ctx := context.Background()
	skipIfNoEmulators(t)
	cfg, err := config.Load()
	if err != nil {
		t.Fatal(err)
	}
	uid, email, stolen := passwordAccount(t, cfg.ProjectID)
	deviceSignOutOn := func(c *config.Config) {
		c.FeatureDeviceSignOut = flags.Spec{Name: "device_sign_out", Mode: flags.Allowlist, Allowlist: map[string]struct{}{uid: {}}}
	}
	e := newDMChainUnrevoked(t, deviceSignOutOn)
	e.createProfile(t, stolen.idToken)

	endOthers := func(env *dmChain, idToken string) error {
		_, err := env.identity.EndOtherSessions(ctx, authed(idToken, &identityv1.EndOtherSessionsRequest{
			Reason: identityv1.EndSessionsReason_END_SESSIONS_REASON_USER_REQUESTED,
		}))
		return err
	}

	// Firebase revokes every token issued before the next second; the API's own session cut is untouched.
	revokedAt := stolen.authTime + 1
	revokeOutOfBand(t, cfg.ProjectID, uid, revokedAt)

	// Production's verifier is local, so an ordinary call with the old token still passes (the gap that
	// AUTH_REVOCATION_CHECK=all closes, pinned below)...
	if _, err := e.identity.GetMe(ctx, authed(stolen.idToken, &identityv1.GetMeRequest{})); err != nil {
		t.Fatalf("GetMe with the revoked token, sensitive mode = %v, want it through (production verifies locally)", err)
	}
	// ...but a sensitive procedure reads the revocation state fresh and refuses it before the handler runs.
	wantSessionEnded(t, "EndOtherSessions with the revoked token", endOthers(e, stolen.idToken))

	// The owner signs in again after the revoke: the same sensitive call goes through.
	fresh := signInAfter(t, email, revokedAt-1)
	if err := endOthers(e, fresh.idToken); err != nil {
		t.Fatalf("EndOtherSessions with a post-revoke token = %v, want success", err)
	}

	t.Run("AUTH_REVOCATION_CHECK=all refuses the old token on every procedure", func(t *testing.T) {
		all := newDMChainUnrevoked(t, func(c *config.Config) {
			deviceSignOutOn(c)
			c.AuthRevocationCheck = config.AuthRevocationCheckAll
		})
		_, err := all.identity.GetMe(ctx, authed(stolen.idToken, &identityv1.GetMeRequest{}))
		wantSessionEnded(t, "GetMe with the revoked token, all mode", err)
	})
}
