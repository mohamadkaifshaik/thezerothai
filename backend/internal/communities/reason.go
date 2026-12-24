package communities

import (
	"strconv"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// MaxReasonRunes is the longest reason a moderator may give for a hide, a ban, a removal or a decline. It lives in the community's
// moderation log and nowhere else: not in the notification of the person it is about, not in anyone's data export.
const MaxReasonRunes = 160

// validateReason normalizes s; allowed is false for an action that takes none.
func validateReason(s string, allowed bool) (string, error) {
	reason, ok := identity.SingleLineText(s, 0, MaxReasonRunes)
	if !ok {
		return "", apierr.Validation("reason", "reason must be at most 160 characters on one line, without control, invisible or direction characters")
	}
	if reason != "" && !allowed {
		return "", apierr.Validation("reason", "this action takes no reason")
	}
	return reason, nil
}

func (a RoleAction) takesReason() bool {
	return a == RoleActionBan || a == RoleActionRemoveMember || a == RoleActionDeclineRequest
}

// reasonHash is what a reason adds to a request's hash: nothing when none was sent, so such a request hashes as it did before reasons.
func reasonHash(reason string) string {
	if reason == "" {
		return ""
	}
	return "|reason=" + strconv.Quote(reason)
}
