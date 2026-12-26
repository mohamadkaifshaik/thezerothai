import 'package:dzeroth/shared/widgets/primitives/layout/app_form_column.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The column of a Settings page or a form: its cap and place in the page.
Finder findFormColumn() => find
    .descendant(
      of: find.byType(AppFormColumn),
      matching: find.byType(ConstrainedBox),
    )
    .first;
