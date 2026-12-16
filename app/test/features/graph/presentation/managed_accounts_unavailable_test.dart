import 'package:dzeroth/core/session/user_ids.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/managed_accounts_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockGraph extends Mock implements GraphRepository {}

/// A blocked or muted account that has since blocked the viewer comes back
/// as an `unavailable` row (only its id): named "Unavailable account", no
/// handle, no profile, and it can still be unblocked or unmuted.
void main() {
  late _MockGraph repo;
  final hiddenRow = graph.UserListItem(
    user: common.AuthorSnapshot(userId: 'hid'),
    unavailable: true,
  );
  final shownRow = graph.UserListItem(
    user: common.AuthorSnapshot(userId: 'u1', handle: 'one'),
  );

  setUp(() {
    repo = _MockGraph();
    when(
      () => repo.listBlockedUsers(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async => GraphPage(items: [hiddenRow, shownRow], nextPageToken: ''),
    );
    when(
      () => repo.listMutedUsers(
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => GraphPage(items: [hiddenRow], nextPageToken: ''));
  });

  Future<void> open(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      RepositoryProvider<GraphRepository>.value(
        value: repo,
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Blocked: the row is named, has no handle, and unblocks', (
    tester,
  ) async {
    when(
      () => repo.unblock(
        userId: 'hid',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => graph.Relationship(userId: 'hid'));
    await open(tester, const BlockedAccountsScreen());

    expect(find.text(kHiddenAccountName), findsOneWidget);
    expect(find.text('@'), findsNothing);
    expect(find.text('Unblock'), findsNWidgets(2));

    await tester.tap(find.text('Unblock').first);
    await tester.pumpAndSettle();
    expect(find.text(kHiddenAccountName), findsNothing);
    expect(find.text('Unblocked the account'), findsOneWidget);
    verify(
      () => repo.unblock(
        userId: 'hid',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
  });

  testWidgets('Muted: the same row unmutes', (tester) async {
    when(
      () => repo.unmute(
        userId: 'hid',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => graph.Relationship(userId: 'hid'));
    await open(tester, const MutedAccountsScreen());
    expect(find.text(kHiddenAccountName), findsOneWidget);
    await tester.tap(find.text('Unmute'));
    await tester.pumpAndSettle();
    expect(find.text('Unmuted the account'), findsOneWidget);
  });
}
