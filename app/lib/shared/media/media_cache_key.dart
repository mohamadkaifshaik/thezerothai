/// Content-addressed cache key for immutable signed GCS serving media URLs.
///
/// The API signs immutable objects (`m/<snowflake>[-<32hex>][_t].<ext>`) with
/// short-lived V4 query parameters (`X-Goog-Signature`, `X-Goog-Date`, ...).
/// Without a stable [cacheKey], `cached_network_image` treats every rotated
/// signature as a brand-new URL, re-downloading the exact same bytes and
/// failing offline reads on cached timelines.
///
/// Stripping the query and fragment for matching immutable paths lets the disk
/// cache serve already-fetched bytes across URL rotations and offline opens,
/// while replaced avatars (which mint a new object ID) naturally miss and fetch
/// the new bytes.
final RegExp _immutableServingPath = RegExp(
  r'/m/[0-9]{19}(?:-[0-9a-f]{32})?(?:_t)?\.(?:jpg|jpeg|png|webp|gif|mp4)$',
);

/// Returns a query-free cache key for immutable Dzeroth media URLs, or `null`
/// for non-matching / unparseable URLs so `cached_network_image` falls back to
/// its default URL-based key.
String? stableMediaCacheKey(String url) {
  if (url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme || !uri.hasAuthority) return null;
  if (!_immutableServingPath.hasMatch(uri.path)) return null;
  return uri.replace(query: '', fragment: '').toString().replaceAll(
    RegExp(r'[?#]+$'),
    '',
  );
}
