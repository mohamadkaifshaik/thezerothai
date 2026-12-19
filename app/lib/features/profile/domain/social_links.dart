import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../domain/profile_extras_rules.dart';

/// Supported social platforms in display order for the Edit Links screen.
const kSupportedSocialPlatforms = <identity.SocialPlatform>[
  identity.SocialPlatform.SOCIAL_PLATFORM_X,
  identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM,
  identity.SocialPlatform.SOCIAL_PLATFORM_YOUTUBE,
  identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN,
  identity.SocialPlatform.SOCIAL_PLATFORM_FACEBOOK,
];

/// Prefix shown in the prefix-locked handle input for each platform.
String socialPlatformPrefix(identity.SocialPlatform platform) =>
    switch (platform) {
      identity.SocialPlatform.SOCIAL_PLATFORM_X => 'x.com/',
      identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM => 'instagram.com/',
      identity.SocialPlatform.SOCIAL_PLATFORM_YOUTUBE => 'youtube.com/@',
      identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN => 'linkedin.com/in/',
      identity.SocialPlatform.SOCIAL_PLATFORM_FACEBOOK => 'facebook.com/',
      _ => '',
    };

/// Human-readable label for a protobuf [identity.SocialPlatform].
String socialProtoPlatformLabel(identity.SocialPlatform platform) =>
    switch (platform) {
      identity.SocialPlatform.SOCIAL_PLATFORM_X => 'X',
      identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM => 'Instagram',
      identity.SocialPlatform.SOCIAL_PLATFORM_YOUTUBE => 'YouTube',
      identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN => 'LinkedIn',
      identity.SocialPlatform.SOCIAL_PLATFORM_FACEBOOK => 'Facebook',
      _ => 'Link',
    };

/// Strips protocol, `www.`, matching platform domain/prefix, leading `@`,
/// query params, fragments, and trailing slashes so only the clean handle
/// remains.
String sanitizeSocialHandle(identity.SocialPlatform platform, String raw) {
  var value = raw.trim();
  if (value.isEmpty) return '';

  // Strip query string and fragment first.
  final queryIdx = value.indexOf('?');
  if (queryIdx >= 0) value = value.substring(0, queryIdx);
  final hashIdx = value.indexOf('#');
  if (hashIdx >= 0) value = value.substring(0, hashIdx);

  // Strip protocol.
  value = value.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
  // Strip leading www.
  value = value.replaceFirst(RegExp(r'^www\.', caseSensitive: false), '');
  // Strip mobile subdomain m.
  value = value.replaceFirst(RegExp(r'^m\.', caseSensitive: false), '');

  // Strip known host/path prefixes for the platform.
  final domains = switch (platform) {
    identity.SocialPlatform.SOCIAL_PLATFORM_X => [
      'x.com/',
      'twitter.com/',
    ],
    identity.SocialPlatform.SOCIAL_PLATFORM_INSTAGRAM => ['instagram.com/'],
    identity.SocialPlatform.SOCIAL_PLATFORM_YOUTUBE => [
      'youtube.com/@',
      'youtube.com/',
    ],
    identity.SocialPlatform.SOCIAL_PLATFORM_LINKEDIN => [
      'linkedin.com/in/',
      'linkedin.com/',
    ],
    identity.SocialPlatform.SOCIAL_PLATFORM_FACEBOOK => ['facebook.com/'],
    _ => const <String>[],
  };

  final lower = value.toLowerCase();
  for (final prefix in domains) {
    if (lower.startsWith(prefix)) {
      value = value.substring(prefix.length);
      break;
    }
  }

  // Remove leading @ and slashes, and trailing slashes.
  value = value.replaceFirst(RegExp(r'^[@/]+'), '');
  value = value.replaceFirst(RegExp(r'/+$'), '');
  return value.trim();
}

/// Builds the canonical `https://` URL for [platform] and [rawHandle], or null
/// when the sanitized handle is empty.
String? buildCanonicalSocialUrl(
  identity.SocialPlatform platform,
  String rawHandle,
) {
  final handle = sanitizeSocialHandle(platform, rawHandle);
  if (handle.isEmpty) return null;
  final prefix = socialPlatformPrefix(platform);
  if (prefix.isEmpty) return null;
  return 'https://$prefix$handle';
}

/// Converts a list of [identity.SocialLink]s into a map of platform -> clean
/// handle for pre-populating the prefix-locked inputs.
Map<identity.SocialPlatform, String> handlesFromSocialLinks(
  Iterable<identity.SocialLink> links,
) {
  final result = <identity.SocialPlatform, String>{};
  for (final link in links) {
    final handle = sanitizeSocialHandle(link.platform, link.url);
    if (handle.isNotEmpty) {
      result[link.platform] = handle;
    }
  }
  return result;
}

/// Builds the ordered list of canonical [identity.SocialLink] entries from the
/// editor's handle map, omitting empty fields.
List<identity.SocialLink> buildSocialLinksPayload(
  Map<identity.SocialPlatform, String> handles,
) {
  final out = <identity.SocialLink>[];
  for (final platform in kSupportedSocialPlatforms) {
    final url = buildCanonicalSocialUrl(platform, handles[platform] ?? '');
    if (url != null) {
      out.add(identity.SocialLink(platform: platform, url: url));
    }
  }
  return out;
}

/// Whether two lists of [identity.SocialLink] contain the same platform/URL
/// entries in order.
bool socialLinksEqual(
  List<identity.SocialLink> a,
  List<identity.SocialLink> b,
) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].platform != b[i].platform || a[i].url != b[i].url) return false;
  }
  return true;
}

/// Builds a concise count + summary string for the Edit Profile Links row,
/// e.g. `dzeroth.com • X • Instagram` (or `Add website or social profiles`).
String formatLinksSummary({
  required String website,
  required List<identity.SocialLink> socialLinks,
}) {
  final parts = <String>[];
  final host = websiteHostPreview(normalizeEditedProfileWebsite(website));
  if (host != null && host.isNotEmpty) {
    parts.add(host);
  }
  for (final link in socialLinks) {
    parts.add(socialProtoPlatformLabel(link.platform));
  }
  return parts.join(' • ');
}

/// Total number of configured links (personal website if non-empty + social links).
int totalLinksCount({
  required String website,
  required List<identity.SocialLink> socialLinks,
}) {
  final hasWebsite = normalizeEditedProfileWebsite(website).isNotEmpty;
  return (hasWebsite ? 1 : 0) + socialLinks.length;
}
