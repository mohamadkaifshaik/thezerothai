package identity

import (
	"errors"
	"strings"
	"testing"

	"connectrpc.com/connect"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func TestValidateAndNormalizeSocialLinks_ValidAndNormalize(t *testing.T) {
	in := []SocialLink{
		{Platform: SocialPlatformX, URL: "https://twitter.com/DzerothApp"},
		{Platform: SocialPlatformInstagram, URL: "https://www.instagram.com/dzeroth/"},
		{Platform: SocialPlatformFacebook, URL: "https://facebook.com/dzeroth"},
		{Platform: SocialPlatformYouTube, URL: "https://youtube.com/@dzeroth"},
		{Platform: SocialPlatformLinkedIn, URL: "https://www.linkedin.com/in/dzeroth"},
	}
	got, err := validateAndNormalizeSocialLinks(in)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if len(got) != 5 {
		t.Fatalf("want 5 links, got %d", len(got))
	}
	if got[0].URL != "https://x.com/DzerothApp" {
		t.Errorf("twitter.com should normalize to x.com, got %q", got[0].URL)
	}
	if got[1].URL != "https://instagram.com/dzeroth/" {
		t.Errorf("www.instagram.com should normalize to instagram.com, got %q", got[1].URL)
	}
	if got[4].URL != "https://linkedin.com/in/dzeroth" {
		t.Errorf("www.linkedin.com should normalize to linkedin.com, got %q", got[4].URL)
	}
}

func TestValidateAndNormalizeSocialLinks_RejectsInvalid(t *testing.T) {
	tooLong := "https://x.com/" + strings.Repeat("a", 200)
	cases := []struct {
		name  string
		links []SocialLink
	}{
		{
			name: "more than 5 entries",
			links: []SocialLink{
				{Platform: SocialPlatformX, URL: "https://x.com/a"},
				{Platform: SocialPlatformInstagram, URL: "https://instagram.com/a"},
				{Platform: SocialPlatformFacebook, URL: "https://facebook.com/a"},
				{Platform: SocialPlatformYouTube, URL: "https://youtube.com/@a"},
				{Platform: SocialPlatformLinkedIn, URL: "https://linkedin.com/in/a"},
				{Platform: SocialPlatformX, URL: "https://x.com/b"},
			},
		},
		{
			name: "duplicate platform",
			links: []SocialLink{
				{Platform: SocialPlatformX, URL: "https://x.com/a"},
				{Platform: SocialPlatformX, URL: "https://twitter.com/b"},
			},
		},
		{
			name:  "unknown platform",
			links: []SocialLink{{Platform: "tiktok", URL: "https://tiktok.com/@a"}},
		},
		{
			name:  "empty url",
			links: []SocialLink{{Platform: SocialPlatformX, URL: "   "}},
		},
		{
			name:  "http scheme rejected",
			links: []SocialLink{{Platform: SocialPlatformX, URL: "http://x.com/a"}},
		},
		{
			name:  "javascript scheme rejected",
			links: []SocialLink{{Platform: SocialPlatformX, URL: "javascript:alert(1)"}},
		},
		{
			name:  "data scheme rejected",
			links: []SocialLink{{Platform: SocialPlatformX, URL: "data:text/html,hi"}},
		},
		{
			name:  "mismatched host for platform",
			links: []SocialLink{{Platform: SocialPlatformInstagram, URL: "https://x.com/a"}},
		},
		{
			name:  "lookalike host rejected",
			links: []SocialLink{{Platform: SocialPlatformX, URL: "https://notx.com/a"}},
		},
		{
			name:  "userinfo rejected",
			links: []SocialLink{{Platform: SocialPlatformX, URL: "https://user@x.com/a"}},
		},
		{
			name:  "port rejected",
			links: []SocialLink{{Platform: SocialPlatformX, URL: "https://x.com:8443/a"}},
		},
		{
			name:  "url over 200 chars rejected",
			links: []SocialLink{{Platform: SocialPlatformX, URL: tooLong}},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := validateAndNormalizeSocialLinks(tc.links)
			if err == nil {
				t.Fatalf("expected validation error for %s", tc.name)
			}
			var ae *apierr.Error
			if !errors.As(err, &ae) || ae.Code != connect.CodeInvalidArgument {
				t.Errorf("want apierr.Error with CodeInvalidArgument, got %T (%v)", err, err)
			}
		})
	}
}

func TestSocialLinksFromProto_RejectsUnspecified(t *testing.T) {
	_, err := socialLinksFromProto([]*identityv1.SocialLink{
		{Platform: identityv1.SocialPlatform_SOCIAL_PLATFORM_UNSPECIFIED, Url: "https://x.com/a"},
	})
	if err == nil {
		t.Fatal("expected error for unspecified platform")
	}
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeInvalidArgument {
		t.Errorf("want apierr.Error with CodeInvalidArgument, got %T (%v)", err, err)
	}
}

func TestEncodeDecodeSocialLinks_RoundTrip(t *testing.T) {
	orig := []SocialLink{
		{Platform: SocialPlatformX, URL: "https://x.com/kaif"},
		{Platform: SocialPlatformLinkedIn, URL: "https://linkedin.com/in/kaif"},
	}
	enc := encodeSocialLinks(orig)
	if enc == "" {
		t.Fatal("expected non-empty encoding")
	}
	got := decodeSocialLinks(enc)
	if len(got) != 2 || got[0] != orig[0] || got[1] != orig[1] {
		t.Fatalf("round-trip mismatch: got %+v, want %+v", got, orig)
	}
	if encodeSocialLinks(nil) != "" {
		t.Error("nil slice should encode to empty string")
	}
}
