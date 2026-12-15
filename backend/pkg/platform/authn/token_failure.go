package authn

import (
	"errors"

	fbauth "firebase.google.com/go/v4/auth"
)

// fieldAuthFail is the request-line field that says why IDTokenInterceptor refused a caller (audit P2-8): missing,
// expired, revoked, disabled, invalid or uid_format. Before it, every refusal logged the same bare 401, so a spike of
// expired tokens (a client clock or refresh bug) could not be told apart from forged or revoked ones.
const fieldAuthFail = "auth_fail"

// Token failure reasons. Low cardinality on purpose: the log-based counter in modules/monitoring filters on them.
const (
	authFailMissing   = "missing"
	authFailExpired   = "expired"
	authFailRevoked   = "revoked"
	authFailDisabled  = "disabled"
	authFailInvalid   = "invalid"
	authFailUIDFormat = "uid_format"
)

// TokenFailure is a verifier error that carries why the token was refused. A verifier that returns any other error
// is logged as invalid.
//
// Err is the verifier's own error (for the Firebase verifier, the SDK's), so one errors.Unwrap reaches it, as it did
// before this type existed; Error adds the "authn: verify id token" prefix.
type TokenFailure struct {
	Reason string
	Err    error
}

func (e *TokenFailure) Error() string { return "authn: verify id token: " + e.Err.Error() }
func (e *TokenFailure) Unwrap() error { return e.Err }

// tokenFailReason reads the reason off a verifier error, defaulting to invalid.
func tokenFailReason(err error) string {
	var tf *TokenFailure
	if errors.As(err, &tf) && tf.Reason != "" {
		return tf.Reason
	}
	return authFailInvalid
}

// classifyFirebaseTokenError maps a Firebase Admin SDK verify error to a reason. Production VerifyIDToken does not
// check revocation or disabled status, so revoked and disabled come only from the Auth emulator or a checkRevoked
// call; they are listed so the field means the same thing everywhere.
func classifyFirebaseTokenError(err error) string {
	switch {
	case fbauth.IsIDTokenExpired(err):
		return authFailExpired
	case fbauth.IsIDTokenRevoked(err):
		return authFailRevoked
	case fbauth.IsUserDisabled(err):
		return authFailDisabled
	default:
		return authFailInvalid
	}
}
