package beacons

import (
	"context"
	"errors"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// PublicBeaconView is the sanitized, unauthenticated web-preview projection of a public plan.
// It deliberately omits OrganiserID, PublicID, and any participant identifiers.
type PublicBeaconView struct {
	BeaconID                      string
	Title                         string
	Details                       string
	Activity                      Activity
	Venue                         string
	AreaLabel                     string
	StartAt                       time.Time
	EndAt                         time.Time
	DurationMin                   int
	OpenSpots                     int
	AcceptedCount                 int
	Cost                          Cost
	ChatPref                      ChatPref
	Status                        Status
	OrganiserHandle               string
	OrganiserDisplayName          string
	OrganiserAvatarURL            string
	OrganiserVerified             bool
	OrganiserSubscriptionVerified bool
}

// PublicReader is the consumer-side seam for unauthenticated web previews of public plans.
type PublicReader interface {
	GetPublicBeacon(ctx context.Context, beaconID string) (PublicBeaconView, error)
}

var _ PublicReader = (*service)(nil)

// GetPublicBeacon returns a sanitized public plan preview, or ErrNotFound for any invalid id,
// missing, hidden, community-scoped plan, or one whose organiser is not ACTIVE or has a protected account (fail-closed,
// byte-identical).
func (s *service) GetPublicBeacon(ctx context.Context, beaconID string) (PublicBeaconView, error) {
	if err := GuardNotOff(ctx, s.d.Flags, ""); err != nil {
		return PublicBeaconView{}, ErrNotFound
	}
	if err := validateBeaconID(beaconID); err != nil {
		return PublicBeaconView{}, ErrNotFound
	}
	b, err := s.d.Repo.Get(ctx, beaconID)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return PublicBeaconView{}, ErrNotFound
		}
		return PublicBeaconView{}, err
	}
	// Community-scoped plans are strictly for JOINED members; hidden plans are organiser-only.
	if b.Hidden || b.CommunityID != "" {
		return PublicBeaconView{}, ErrNotFound
	}
	if s.d.Directory == nil {
		return PublicBeaconView{}, ErrNotFound
	}
	profiles, err := s.d.Directory.GetProfiles(ctx, []string{b.OrganiserID})
	if err != nil {
		return PublicBeaconView{}, err
	}
	org, ok := profiles[b.OrganiserID]
	if !ok || org.Status != identity.AccountStatusActive || org.IsPrivate {
		return PublicBeaconView{}, ErrNotFound
	}
	areaLabel := ""
	if b.Area.AreaID != "" && s.d.Areas != nil {
		if a, ok := s.d.Areas.Lookup(b.Area.AreaID); ok {
			areaLabel = a.Name
			if b.Area.CityID != "" && b.Area.CityID != b.Area.AreaID {
				if city, cok := s.d.Areas.Lookup(b.Area.CityID); cok && city.Name != "" && city.Name != a.Name {
					areaLabel = a.Name + ", " + city.Name
				}
			}
		}
	}
	avatarURL := org.AvatarThumbURL
	if avatarURL == "" {
		avatarURL = org.AvatarURL
	}
	return PublicBeaconView{
		BeaconID:                      b.ID,
		Title:                         b.Title,
		Details:                       b.Details,
		Activity:                      b.Activity,
		Venue:                         b.Venue,
		AreaLabel:                     areaLabel,
		StartAt:                       b.StartAt,
		EndAt:                         b.EndAt,
		DurationMin:                   b.DurationMin,
		OpenSpots:                     b.OpenSpots,
		AcceptedCount:                 b.AcceptedCount,
		Cost:                          b.Cost,
		ChatPref:                      b.ChatPref,
		Status:                        b.EffectiveStatus(s.now()),
		OrganiserHandle:               org.Handle,
		OrganiserDisplayName:          org.DisplayName,
		OrganiserAvatarURL:            avatarURL,
		OrganiserVerified:             org.Verified,
		OrganiserSubscriptionVerified: org.SubscriptionVerified,
	}, nil
}
