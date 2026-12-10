package keys

import (
	"context"
	"errors"
)

// A request's group_id (GetKeyDevicesRequest / ClaimKeyPackagesRequest) travels to the service in the context, so the
// permission check of both lookups (permit) can use the group rule without a second signature for each method.

type groupKey struct{}

// MaxGroupIDLength bounds group_id; the characters are those of a messaging group id ([A-Za-z0-9_-]).
const MaxGroupIDLength = 128

// ValidGroupID reports whether gid is a well-formed group id. The messaging rule decides membership; a malformed id
// is refused before any check so it never reaches a read.
func ValidGroupID(gid string) bool {
	if gid == "" || len(gid) > MaxGroupIDLength {
		return false
	}
	for _, r := range gid {
		lower, upper, digit := r >= 'a' && r <= 'z', r >= 'A' && r <= 'Z', r >= '0' && r <= '9'
		if !lower && !upper && !digit && r != '-' && r != '_' {
			return false
		}
	}
	return true
}

// WithGroup scopes the lookups made with ctx to the encrypted group gid ("" leaves ctx unchanged).
func WithGroup(ctx context.Context, gid string) context.Context {
	if gid == "" {
		return ctx
	}
	return context.WithValue(ctx, groupKey{}, gid)
}

func groupOf(ctx context.Context) string {
	gid, _ := ctx.Value(groupKey{}).(string)
	return gid
}

// permitGroup is permit with a group_id: both users must be members of that encrypted group (GroupPermission).
// Not a member, a plaintext or missing group, or a Permission without the group rule is the one CANNOT_MESSAGE.
func (s *service) permitGroup(ctx context.Context, op, uid, target, gid string) error {
	gp, ok := s.perm.(GroupPermission)
	if !ok {
		return cannotMessage(ctx)
	}
	shared, err := gp.SharesEncryptedGroup(ctx, uid, target, gid)
	switch {
	case errors.Is(err, ErrCannotMessage):
		return cannotMessage(ctx)
	case err != nil:
		return s.mapErr(ctx, op, uid, sealPermissionErr(err, uid, target))
	case !shared:
		return cannotMessage(ctx)
	}
	return nil
}
