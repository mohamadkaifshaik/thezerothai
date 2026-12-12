import 'package:intl/intl.dart';

import '../../../core/network/app_exception.dart';

/// The server's `metadata["reason"]` when a city change is refused because
/// the 30-day cooldown is still running.
const kGeoCooldownReason = 'geo_cooldown_active';

/// Friendly text for a failed join, change or leave of the ranking region.
/// Never the raw server message. [cooldownUntil] is the viewer's last known
/// cooldown end, used to name the date a change is possible again.
String rankingsRegionErrorMessage(
  AppException error, {
  DateTime? cooldownUntil,
  DateTime? now,
}) {
  return switch (error) {
    StateConflictException(reason: kGeoCooldownReason) => cooldownMessage(
      cooldownUntil,
      now: now,
    ),
    StateConflictException() =>
      'Your ranking region changed elsewhere. Refresh and try again.',
    ValidationException() =>
      "That city isn't available any more. Pick another one.",
    RateLimitedException(isDaily: true) =>
      "You've reached today's limit for ranking changes. Try again tomorrow.",
    RateLimitedException() =>
      'Too many changes in a short time. Try again in a minute.',
    NetworkException() =>
      "You're offline or the connection dropped. Try again.",
    FeatureDisabledException() => 'Rankings are paused right now.',
    _ => 'Unable to update your ranking region. Try again.',
  };
}

/// "You can change your city again on 12 Jan." when the cooldown end is
/// known and still ahead, else a dateless line.
String cooldownMessage(DateTime? cooldownUntil, {DateTime? now}) {
  final at = now ?? DateTime.now();
  if (cooldownUntil == null || !cooldownUntil.isAfter(at)) {
    return 'You can change your city once every 30 days.';
  }
  return 'You can change your city again on '
      '${DateFormat('d MMM').format(cooldownUntil.toLocal())}.';
}
