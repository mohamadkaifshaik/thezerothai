import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// One count of the profile header: `followers`, `following` or `hosted`.
Finder heroStat(String name) => find.byKey(ValueKey('profile-stat-$name'));
