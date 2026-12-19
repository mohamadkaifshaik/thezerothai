import 'package:dzeroth/features/profile/domain/social_links.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sanitizeSocialHandle', () {
    test('strips protocol, www, domain, @, query params and trailing slash', () {
      expect(
        sanitizeSocialHandle(
          identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM,
          'https://www.instagram.com/kaif/?hl=en',
        ),
        'kaif',
      );
      expect(
        sanitizeSocialHandle(
          identity.SocialPlatform.SOCIAL_PLATFORM_X,
          'https://twitter.com/@DzerothApp/',
        ),
        'DzerothApp',
      );
      expect(
        sanitizeSocialHandle(
          identity.SocialPlatform.SOCIAL_PLATFORM_X,
          '@kaif',
        ),
        'kaif',
      );
      expect(
        sanitizeSocialHandle(
          identity.SocialPlatform.SOCIAL_PLATFORM_YOUTUBE,
          'https://www.youtube.com/@dzeroth?sub_confirmation=1',
        ),
        'dzeroth',
      );
      expect(
        sanitizeSocialHandle(
          identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN,
          'https://www.linkedin.com/in/mohamad-kaif/#experience',
        ),
        'mohamad-kaif',
      );
      expect(
        sanitizeSocialHandle(
          identity.SocialPlatform.SOCIAL_PLATFORM_FACEBOOK,
          'https://m.facebook.com/dzeroth/',
        ),
        'dzeroth',
      );
    });

    test('returns empty string for blank input', () {
      expect(
        sanitizeSocialHandle(
          identity.SocialPlatform.SOCIAL_PLATFORM_X,
          '   ',
        ),
        '',
      );
    });
  });

  group('buildSocialLinksPayload', () {
    test('builds canonical https URLs and omits empty fields', () {
      final payload = buildSocialLinksPayload({
        identity.SocialPlatform.SOCIAL_PLATFORM_X: '@kaif',
        identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM: '',
        identity.SocialPlatform.SOCIAL_PLATFORM_YOUTUBE:
            'https://youtube.com/@dzeroth/',
        identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN: 'mohamad-kaif',
        identity.SocialPlatform.SOCIAL_PLATFORM_FACEBOOK: '   ',
      });
      expect(payload, hasLength(3));
      expect(payload[0].platform, identity.SocialPlatform.SOCIAL_PLATFORM_X);
      expect(payload[0].url, 'https://x.com/kaif');
      expect(
        payload[1].platform,
        identity.SocialPlatform.SOCIAL_PLATFORM_YOUTUBE,
      );
      expect(payload[1].url, 'https://youtube.com/@dzeroth');
      expect(
        payload[2].platform,
        identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN,
      );
      expect(payload[2].url, 'https://linkedin.com/in/mohamad-kaif');
    });
  });

  group('handlesFromSocialLinks', () {
    test('extracts clean handles for pre-populating inputs', () {
      final handles = handlesFromSocialLinks([
        identity.SocialLink(
          platform: identity.SocialPlatform.SOCIAL_PLATFORM_X,
          url: 'https://x.com/kaif',
        ),
        identity.SocialLink(
          platform: identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN,
          url: 'https://linkedin.com/in/kaif',
        ),
      ]);
      expect(handles[identity.SocialPlatform.SOCIAL_PLATFORM_X], 'kaif');
      expect(
        handles[identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN],
        'kaif',
      );
    });
  });

  group('summary helpers', () {
    test('formats website host and social platform names', () {
      final links = [
        identity.SocialLink(
          platform: identity.SocialPlatform.SOCIAL_PLATFORM_X,
          url: 'https://x.com/kaif',
        ),
        identity.SocialLink(
          platform: identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM,
          url: 'https://instagram.com/kaif',
        ),
      ];
      expect(
        formatLinksSummary(
          website: 'https://dzeroth.com',
          socialLinks: links,
        ),
        'dzeroth.com • X • Instagram',
      );
      expect(
        totalLinksCount(website: 'https://dzeroth.com', socialLinks: links),
        3,
      );
      expect(totalLinksCount(website: '', socialLinks: const []), 0);
    });
  });
}
