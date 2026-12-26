import 'package:dzeroth/features/moderation/presentation/report_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The open report sheet about [subject] ("@alice's post"). The sheet asks its
/// question without repeating the subject; it is the sheet's spoken name.
Finder findReportSheet(String subject) => find.ancestor(
  of: find.byType(ReportSheet),
  matching: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Report $subject',
  ),
);
