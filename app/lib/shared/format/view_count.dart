import 'package:intl/intl.dart';

/// The compact count used beside every action ("1.2K"), as likes and replies.
String formatCompactCount(int count) => _compact.format(count);

/// Every digit of a count, grouped ("24,500"): points and exact totals.
String formatFullCount(int count) => _full.format(count);

/// `1 post`, `1.2K posts`.
String postsCountText(int count) =>
    count == 1 ? '1 post' : '${formatCompactCount(count)} posts';

// Building a NumberFormat parses its locale data, so each is built once.
final NumberFormat _compact = NumberFormat.compact();
final NumberFormat _full = NumberFormat.decimalPattern();

/// What a screen reader says for a view count: "1.2K views", "1 view".
String viewsSemanticsLabel(int count) =>
    '${formatCompactCount(count)} ${count == 1 ? 'view' : 'views'}';
