import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/managed_accounts_screen.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/format/calendar_day.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

class MockGraphRepository extends Mock implements GraphRepository {}

graph.UserListItem _item(String id, String handle, {DateTime? since}) {
  return graph.UserListItem(
    since: since == null ? null : Timestamp.fromDateTime(since),
    user: common.AuthorSnapshot(
      userId: id,
      handle: handle,
      displayName: 'Display $handle',
    ),
  );
}

void main() {
  late MockGraphRepository graphRepository;

  setUp(() {
    graphRepository = MockGraphRepository();
  });

  Widget wrap(Widget child) {
    return RepositoryProvider<GraphRepository>.value(
      value: graphRepository,
      child: MaterialApp(home: child),
    );
  }

  group('BlockedAccountsScreen', () {
    testWidgets('shows an empty state', (tester) async {
      when(
        () => graphRepository.listBlockedUsers(
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));

      await tester.pumpWidget(wrap(const BlockedAccountsScreen()));
      await tester.pumpAndSettle();

      expect(find.text("You haven't blocked anyone."), findsOneWidget);
    });

    testWidgets('lists blocked accounts and unblocks with undo', (
      tester,
    ) async {
      when(
        () => graphRepository.listBlockedUsers(
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer(
        (_) async => GraphPage(
          items: [_item('u1', 'one'), _item('u2', 'two')],
          nextPageToken: '',
        ),
      );
      when(
        () => graphRepository.unblock(
          userId: 'u1',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async => graph.Relationship(userId: 'u1', blocking: false),
      );
      when(
        () => graphRepository.block(
          userId: 'u1',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer(
        (_) async => graph.Relationship(userId: 'u1', blocking: true),
      );

      await tester.pumpWidget(wrap(const BlockedAccountsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('@one'), findsOneWidget);
      expect(find.text('@two'), findsOneWidget);

      await tester.tap(find.widgetWithText(AppPillButton, 'Unblock').first);
      await tester.pump();

      expect(find.text('@one'), findsNothing);
      expect(find.text('Unblocked @one'), findsOneWidget);

      // Invoke the SnackBarAction's callback directly rather than tapping a
      // screen coordinate: the SnackBar can render partly below the default
      // test surface once an AppBar and rows are also on screen, which is a
      // test-harness layout detail, not something worth asserting on.
      final undoAction = tester.widget<SnackBarAction>(
        find.byType(SnackBarAction),
      );
      undoAction.onPressed();
      await tester.pumpAndSettle();

      verify(
        () => graphRepository.block(
          userId: 'u1',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      expect(find.text('@one'), findsOneWidget);
    });
  });

  testWidgets('says since when, where the server knows; no bio', (
    tester,
  ) async {
    final at = DateTime(2026, 12, 12, 12);
    final known = _item('u1', 'one', since: at)..bio = 'Runs a bakery';
    for (final (screen, verb) in const [
      (BlockedAccountsScreen(), 'blocked'),
      (MutedAccountsScreen(), 'muted'),
    ]) {
      final page = GraphPage(
        items: [
          known,
          _item('u2', 'two'),
          graph.UserListItem(
            user: common.AuthorSnapshot(userId: 'u3'),
            since: Timestamp.fromDateTime(at),
            unavailable: true,
          ),
        ],
        nextPageToken: '',
      );
      for (final list in [
        graphRepository.listBlockedUsers,
        graphRepository.listMutedUsers,
      ]) {
        when(
          () => list(
            pageSize: any(named: 'pageSize'),
            pageToken: any(named: 'pageToken'),
          ),
        ).thenAnswer((_) async => page);
      }
      await tester.pumpWidget(wrap(screen));
      await tester.pumpAndSettle();
      expect(find.text('Blocked and muted'), findsOneWidget);
      expect(find.text('@one, $verb ${formatDay(at)}'), findsOneWidget);
      expect(find.text('@two'), findsOneWidget);
      expect(
        find.text('${verb == 'muted' ? 'Muted' : 'Blocked'} ${formatDay(at)}'),
        findsOneWidget,
      );
      expect(find.text('Runs a bakery'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('MutedAccountsScreen', () {
    testWidgets('lists muted accounts with an Unmute action', (tester) async {
      when(
        () => graphRepository.listMutedUsers(
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer(
        (_) async =>
            GraphPage(items: [_item('u3', 'three')], nextPageToken: ''),
      );

      await tester.pumpWidget(wrap(const MutedAccountsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('@three'), findsOneWidget);
      expect(find.widgetWithText(AppPillButton, 'Unmute'), findsOneWidget);
    });
  });
}
