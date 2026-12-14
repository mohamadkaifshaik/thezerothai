import 'package:flutter/widgets.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../domain/account_feature_flag.dart';

/// Reactive check for widgets (rebuilds when the flag changes).
bool isAccountLifecycleEnabled(BuildContext context) =>
    isFeatureEnabled(context, kFeatureAccountLifecycle);

/// Reactive check for the Delete account entry (rebuilds when the flags
/// change): see [accountDeleteOffered].
bool isAccountDeleteEnabled(BuildContext context) =>
    isFeatureEnabled(context, kFeatureAccountDelete) ||
    isFeatureEnabled(context, kFeatureAccountLifecycle);

/// Reactive check for the "Download as ZIP" option (rebuilds when the flag changes).
bool isExportZipEnabled(BuildContext context) =>
    isFeatureEnabled(context, kFeatureExportZip);
