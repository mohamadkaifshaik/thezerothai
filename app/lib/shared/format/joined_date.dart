import 'package:fixnum/fixnum.dart';
import 'package:intl/intl.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as pb;

/// The month and year of [time] in the device zone and the app's default intl
/// locale, for example `October 2026`. [time] may be UTC (the wire value),
/// like the other date formatters.
String formatJoinedMonth(DateTime time) =>
    DateFormat.yMMMM().format(time.toLocal());

/// `Joined Oct 2026`, in the device zone: the profile's meta row. Null when
/// [createdAt] is unset (an unset protobuf timestamp reads as 1970) or not
/// after the epoch (the server sends year 1 for a profile document without a
/// `createdAt`): none of those may be shown, so the row leaves it out.
String? joinedText(pb.Timestamp? createdAt) {
  if (createdAt == null || createdAt.seconds <= Int64.ZERO) return null;
  return 'Joined ${DateFormat.yMMM().format(createdAt.toDateTime().toLocal())}';
}
