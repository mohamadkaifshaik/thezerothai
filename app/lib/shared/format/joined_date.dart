import 'package:intl/intl.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as pb;

/// The month and year of [time] in the device zone and the app's default intl
/// locale, for example `Oct 2026`.
String formatJoinedMonth(pb.Timestamp time) =>
    DateFormat.yMMM().format(time.toDateTime().toLocal());
