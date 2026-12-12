package communities

import (
	"context"
	"errors"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// openGate is the open-mode CreateCommunity check, after the 0-read validation and before the transaction. It reads the caller's
// profile once through the Directory (cache-first, 60 s) and refuses, in this order: a protected account (FAILED_PRECONDITION
// PROTECTED_ACCOUNT, as CreatePost into a community does), then, unless the caller is in COMMUNITY_CREATORS, an account younger than
// Creation.MinAccountAge (FORBIDDEN account_too_new with metadata["eligible_at"]). It answers the gap the transaction enforces:
// CreateGap, or 0 for a creator.
func (s *service) openGate(ctx context.Context, uid string) (time.Duration, error) {
	p, err := s.creatorProfile(ctx, uid)
	if err != nil {
		return 0, mapErr(ctx, "create", uid, "", err)
	}
	if p.IsPrivate {
		logger.SetRequestField(ctx, fieldOutcome, "rejected:protected")
		return 0, errProtectedCreator()
	}
	if _, ok := s.creators[uid]; ok {
		return 0, nil
	}
	if at := s.eligibleAt(p.CreatedAt); s.now().Before(at) {
		logger.SetRequestField(ctx, fieldOutcome, "rejected:account_too_new")
		return 0, Forbidden(ReasonAccountTooNew).WithMeta("eligible_at", at.UTC().Format(time.RFC3339))
	}
	return CreateGap, nil
}

// canCreate is ListMyCommunities.can_create: in allowlist mode the caller is in COMMUNITY_CREATORS (no read); in open mode the
// caller passes openGate's profile guards (one cached profile read). A profile that cannot be read answers false: the list still
// loads and CreateCommunity gives the real answer. The owned cap and the 24 h gap are CreateCommunity's to answer.
func (s *service) canCreate(ctx context.Context, uid string) bool {
	_, creator := s.creators[uid]
	if !s.d.Creation.Open {
		return creator
	}
	p, err := s.creatorProfile(ctx, uid)
	if err != nil || p.IsPrivate {
		return false
	}
	return creator || !s.now().Before(s.eligibleAt(p.CreatedAt))
}

// creatorProfile is the caller's own profile from the Directory. A caller the Directory does not return (not ACTIVE) is
// errProfileUnavailable.
func (s *service) creatorProfile(ctx context.Context, uid string) (profileFacts, error) {
	if s.d.Directory == nil {
		return profileFacts{}, errProfileUnavailable
	}
	m, err := s.d.Directory.GetProfiles(ctx, []string{uid})
	if err != nil {
		return profileFacts{}, err
	}
	p, ok := m[uid]
	if !ok {
		return profileFacts{}, errProfileUnavailable
	}
	return profileFacts{IsPrivate: p.IsPrivate, CreatedAt: p.CreatedAt}, nil
}

// profileFacts are the two profile fields the creation guards read.
type profileFacts struct {
	IsPrivate bool
	CreatedAt time.Time
}

// eligibleAt is when an account created at createdAt may create a community. A zero createdAt (an old profile without the field)
// is treated as old enough.
func (s *service) eligibleAt(createdAt time.Time) time.Time {
	if createdAt.IsZero() {
		return time.Time{}
	}
	return createdAt.Add(s.d.Creation.MinAccountAge)
}

func errProtectedCreator() *apierr.Error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_PROTECTED_ACCOUNT,
		"a protected account cannot create a community")
}

// errProfileUnavailable: the caller's own profile could not be read for the open-creation guards. mapErr answers UNAVAILABLE.
var errProfileUnavailable = errors.New("communities: caller profile unavailable")
