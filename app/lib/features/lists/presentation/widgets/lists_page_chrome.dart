import 'package:flutter/widgets.dart';

import '../../../../core/theme/app_theme.dart';

/// Whether the window is a phone. Only presentation reads this.
bool isListsPhone(BuildContext context) =>
    MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
