import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockHomeTabs extends Mock implements HomeTabsRepository {}

/// A [HomeTabsRepository] with no Home tabs and no changes, for the pages
/// that only read the pinned Lists from it.
HomeTabsRepository noPinnedTabs() {
  registerFallbackValue(HomeTabKind.list);
  final tabs = _MockHomeTabs();
  when(() => tabs.tabs).thenReturn(const []);
  when(() => tabs.changes).thenAnswer((_) => const Stream.empty());
  when(() => tabs.saving).thenReturn(false);
  when(() => tabs.writeUnavailable).thenReturn(false);
  when(() => tabs.isFull).thenReturn(false);
  when(() => tabs.isPinned(any(), any())).thenReturn(false);
  return tabs;
}

/// Scrolls the Lists page itself (its box of Home tabs is a list too) until
/// [finder] shows.
Future<void> scrollListsPageTo(WidgetTester tester, Finder finder) => tester
    .scrollUntilVisible(finder, 160, scrollable: find.byType(Scrollable).first);
