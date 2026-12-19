package identity

import (
	"encoding/json"
	"net/url"
	"strings"
	"unicode/utf8"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

const (
	// maxSocialLinks is the maximum number of structured social links allowed on a profile (one per platform).
	maxSocialLinks = 5
	// maxSocialLinkURLRunes is the maximum allowed length of a single social link URL.
	maxSocialLinkURLRunes = 200
)

// Stored social platform strings on users/{uid}.socialLinks.
const (
	SocialPlatformX         = "x"
	SocialPlatformInstagram = "instagram"
	SocialPlatformFacebook  = "facebook"
	SocialPlatformYouTube   = "youtube"
	SocialPlatformLinkedIn  = "linkedin"
)

// SocialLink is one structured social profile link stored on users/{uid}.socialLinks.
// Kept free of proto imports so the domain layer stays plain Go (converted at server.go).
type SocialLink struct {
	Platform string `firestore:"platform" json:"p"`
	URL      string `firestore:"url" json:"u"`
}

// encodeSocialLinks is the comparable, immutable form Profile carries (a slice would make Profile incomparable and
// share a backing array between cached copies). "" = no social links.
func encodeSocialLinks(links []SocialLink) string {
	if len(links) == 0 {
		return ""
	}
	b, err := json.Marshal(links)
	if err != nil {
		return ""
	}
	return string(b)
}

func decodeSocialLinks(enc string) []SocialLink {
	if enc == "" {
		return nil
	}
	var out []SocialLink
	if err := json.Unmarshal([]byte(enc), &out); err != nil {
		return nil
	}
	return out
}

// SocialLinks returns the profile's structured social links in order (a fresh slice; nil = none).
func (p Profile) SocialLinks() []SocialLink { return decodeSocialLinks(p.SocialLinksEnc) }

func socialPlatformFromProto(p identityv1.SocialPlatform) (string, bool) {
	switch p {
	case identityv1.SocialPlatform_SOCIAL_PLATFORM_X:
		return SocialPlatformX, true
	case identityv1.SocialPlatform_SOCIAL_PLATFORM_INSTAGRAM:
		return SocialPlatformInstagram, true
	case identityv1.SocialPlatform_SOCIAL_PLATFORM_FACEBOOK:
		return SocialPlatformFacebook, true
	case identityv1.SocialPlatform_SOCIAL_PLATFORM_YOUTUBE:
		return SocialPlatformYouTube, true
	case identityv1.SocialPlatform_SOCIAL_PLATFORM_LINKEDIN:
		return SocialPlatformLinkedIn, true
	default:
		return "", false
	}
}

func socialPlatformToProto(p string) identityv1.SocialPlatform {
	switch p {
	case SocialPlatformX:
		return identityv1.SocialPlatform_SOCIAL_PLATFORM_X
	case SocialPlatformInstagram:
		return identityv1.SocialPlatform_SOCIAL_PLATFORM_INSTAGRAM
	case SocialPlatformFacebook:
		return identityv1.SocialPlatform_SOCIAL_PLATFORM_FACEBOOK
	case SocialPlatformYouTube:
		return identityv1.SocialPlatform_SOCIAL_PLATFORM_YOUTUBE
	case SocialPlatformLinkedIn:
		return identityv1.SocialPlatform_SOCIAL_PLATFORM_LINKEDIN
	default:
		return identityv1.SocialPlatform_SOCIAL_PLATFORM_UNSPECIFIED
	}
}

func socialLinksFromProto(links []*identityv1.SocialLink) ([]SocialLink, error) {
	if len(links) == 0 {
		return nil, nil
	}
	out := make([]SocialLink, 0, len(links))
	for _, l := range links {
		if l == nil {
			return nil, apierr.Validation("social_links", "social link entry must not be empty")
		}
		platform, ok := socialPlatformFromProto(l.GetPlatform())
		if !ok {
			return nil, apierr.Validation("social_links", "social link platform must be a supported platform")
		}
		out = append(out, SocialLink{
			Platform: platform,
			URL:      l.GetUrl(),
		})
	}
	return out, nil
}

func socialLinksToProto(links []SocialLink) []*identityv1.SocialLink {
	if len(links) == 0 {
		return nil
	}
	out := make([]*identityv1.SocialLink, 0, len(links))
	for _, l := range links {
		plat := socialPlatformToProto(l.Platform)
		if plat == identityv1.SocialPlatform_SOCIAL_PLATFORM_UNSPECIFIED || l.URL == "" {
			continue
		}
		out = append(out, &identityv1.SocialLink{
			Platform: plat,
			Url:      l.URL,
		})
	}
	return out
}

// validateAndNormalizeSocialLinks enforces all invariants on social_links writes:
//   - at most 5 entries, at most 1 per platform
//   - valid supported platform (no unspecified/unknown)
//   - non-empty HTTPS URL (rejects http://, javascript:, data:, malformed URLs)
//   - at most 200 characters, valid UTF-8, no control/whitespace/bidi characters
//   - host matches the declared platform (twitter.com normalizes to x.com)
func validateAndNormalizeSocialLinks(links []SocialLink) ([]SocialLink, error) {
	if len(links) == 0 {
		return nil, nil
	}
	if len(links) > maxSocialLinks {
		return nil, apierr.Validation("social_links", "at most 5 social links are allowed")
	}
	seen := make(map[string]struct{}, len(links))
	out := make([]SocialLink, 0, len(links))
	for _, l := range links {
		if _, ok := canonicalHostForPlatform(l.Platform); !ok {
			return nil, apierr.Validation("social_links", "social link platform must be a supported platform")
		}
		if _, dup := seen[l.Platform]; dup {
			return nil, apierr.Validation("social_links", "each social platform may appear at most once")
		}
		seen[l.Platform] = struct{}{}

		normalizedURL, err := normalizeSocialLinkURL(l.Platform, l.URL)
		if err != nil {
			return nil, err
		}
		out = append(out, SocialLink{
			Platform: l.Platform,
			URL:      normalizedURL,
		})
	}
	return out, nil
}

func canonicalHostForPlatform(platform string) (string, bool) {
	switch platform {
	case SocialPlatformX:
		return "x.com", true
	case SocialPlatformInstagram:
		return "instagram.com", true
	case SocialPlatformFacebook:
		return "facebook.com", true
	case SocialPlatformYouTube:
		return "youtube.com", true
	case SocialPlatformLinkedIn:
		return "linkedin.com", true
	default:
		return "", false
	}
}

func hostMatchesDomain(host, domain string) bool {
	return host == domain || strings.HasSuffix(host, "."+domain)
}

func normalizeSocialLinkURL(platform, raw string) (string, error) {
	s := trimProfileText(raw)
	if s == "" {
		return "", apierr.Validation("social_links", "social link url must not be empty")
	}
	if !utf8.ValidString(s) || utf8.RuneCountInString(s) > maxSocialLinkURLRunes {
		return "", apierr.Validation("social_links", "social link url must be at most 200 characters")
	}
	for _, r := range s {
		if websiteForbidden(r) {
			return "", apierr.Validation("social_links", "social link url contains invalid characters")
		}
	}
	u, err := url.Parse(s)
	if err != nil || !strings.EqualFold(u.Scheme, "https") {
		return "", apierr.Validation("social_links", "social link url must start with https://")
	}
	if u.User != nil || u.Opaque != "" {
		return "", apierr.Validation("social_links", "social link url is invalid")
	}
	host := strings.ToLower(strings.TrimSuffix(u.Hostname(), "."))
	if host == "" {
		return "", apierr.Validation("social_links", "social link url must include a valid host")
	}
	if u.Port() != "" {
		return "", apierr.Validation("social_links", "social link url must not specify a port")
	}

	canonicalHost, ok := canonicalHostForPlatform(platform)
	if !ok {
		return "", apierr.Validation("social_links", "social link platform must be a supported platform")
	}

	switch platform {
	case SocialPlatformX:
		if !hostMatchesDomain(host, "x.com") && !hostMatchesDomain(host, "twitter.com") {
			return "", apierr.Validation("social_links", "x link must use x.com or twitter.com")
		}
		u.Host = canonicalHost
	default:
		if !hostMatchesDomain(host, canonicalHost) {
			return "", apierr.Validation("social_links", platform+" link must use "+canonicalHost)
		}
		if host == "www."+canonicalHost {
			u.Host = canonicalHost
		} else {
			u.Host = host
		}
	}
	u.Scheme = "https"
	normalized := u.String()
	if utf8.RuneCountInString(normalized) > maxSocialLinkURLRunes {
		return "", apierr.Validation("social_links", "social link url must be at most 200 characters")
	}
	return normalized, nil
}
