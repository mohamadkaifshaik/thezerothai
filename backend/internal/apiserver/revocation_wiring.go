package apiserver

import (
	"time"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/keys/v1/keysv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1/moderationv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

// maxCutToRevoke is how long after the account's session cut one of the API's own refresh-token revokes may come and
// still be explained by it (authn.TokenValidity.Revoked): the cut is the asker's auth_time, at most the longest reauth
// window (config.MaxAccountDeleteReauthMaxAge) before the revoke, plus two minutes of slack for retries and skew.
const maxCutToRevoke = config.MaxAccountDeleteReauthMaxAge + 2*time.Minute

// revocationCheckedProcedures are the RPCs whose every call is checked against Firebase Auth's revocation state with a
// fresh read, failing closed (auth audit P1-2): they delete or export the account (or hand out the export's download
// link), change its handle, how it signs in, or which devices, encryption keys and sessions it has, or apply a moderation
// decision. All are rare, so the Auth read costs nothing that
// matters. revocation_wiring_test.go pins the list; adding one is a reviewed change.
func revocationCheckedProcedures() map[string]struct{} {
	return authn.ProfileExemptProcedures(
		identityv1connect.IdentityServiceDeleteAccountProcedure,
		identityv1connect.IdentityServiceRequestAccountExportProcedure,
		identityv1connect.IdentityServiceGetAccountExportProcedure,
		identityv1connect.IdentityServiceChangeHandleProcedure,
		identityv1connect.IdentityServiceConfirmSignInMethodsProcedure,
		identityv1connect.IdentityServiceRemoveSignInMethodProcedure,
		identityv1connect.IdentityServiceEndOtherSessionsProcedure,
		identityv1connect.IdentityServiceEndSessionProcedure,
		keysv1connect.KeyServiceRegisterKeyDeviceProcedure,
		keysv1connect.KeyServiceApproveKeyDeviceProcedure,
		keysv1connect.KeyServiceUploadKeyPackagesProcedure,
		keysv1connect.KeyServiceRemoveKeyDeviceProcedure,
		moderationv1connect.ModerationAdminServiceResolveCaseProcedure,
		moderationv1connect.ModerationAdminServiceEnforceAccountProcedure,
		moderationv1connect.ModerationAdminServiceResolveAppealProcedure,
		moderationv1connect.ModerationAdminServiceSetContentLockdownProcedure,
	)
}

// revocationDeletionReplay lets DeleteAccount through with a revoked token while the account is already DELETING: the
// deletion job disables the Auth user and revokes every refresh token, and a retry of the accepted request (a lost
// response, a double-submit) must still get its original deletion_requested_at. The handler starts nothing new for a
// replay, so a revoked token can only re-ask for a deletion that is under way.
func revocationDeletionReplay() authn.RevocationOption {
	return authn.DeletionReplayProcedures(identityv1connect.IdentityServiceDeleteAccountProcedure)
}
