import 'package:dzeroth/features/profile/presentation/bloc/user_summary_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserSummaryCubit', () {
    test('stores profiles, deduplicates identical emits, and resets', () async {
      final cubit = UserSummaryCubit();
      addTearDown(cubit.close);

      final emissions = <Map<String, UserSummary>>[];
      final sub = cubit.stream.listen(emissions.add);
      addTearDown(sub.cancel);

      final p1 = identity.Profile(
        userId: 'u1',
        handle: 'alice',
        displayName: 'Alice',
        avatarUrl: 'https://cdn/full.jpg',
        avatarThumbUrl: 'https://cdn/thumb.jpg',
      );
      cubit.putProfile(p1);
      cubit.putProfile(p1); // duplicate: no emit
      await Future<void>.delayed(Duration.zero);

      expect(emissions, hasLength(1));
      expect(cubit.state['u1']?.preferredThumbUrl, 'https://cdn/thumb.jpg');

      final p2 = identity.Profile(
        userId: 'u1',
        handle: 'alice',
        displayName: 'Alice Updated',
        avatarUrl: 'https://cdn/new-full.jpg',
        avatarThumbUrl: 'https://cdn/new-thumb.jpg',
      );
      cubit.putProfile(p2);
      await Future<void>.delayed(Duration.zero);
      expect(emissions, hasLength(2));
      expect(cubit.state['u1']?.displayName, 'Alice Updated');
      expect(cubit.state['u1']?.preferredThumbUrl, 'https://cdn/new-thumb.jpg');

      cubit.reset();
      expect(cubit.state, isEmpty);
    });

    test('evicts oldest entry when maxEntries is exceeded', () {
      final cubit = UserSummaryCubit(maxEntries: 2);
      addTearDown(cubit.close);

      cubit.putProfile(identity.Profile(userId: 'u1', handle: 'a'));
      cubit.putProfile(identity.Profile(userId: 'u2', handle: 'b'));
      cubit.putProfile(identity.Profile(userId: 'u3', handle: 'c'));

      expect(cubit.state.keys, ['u2', 'u3']);
    });

    test('applyUserSummaryOverlay patches avatar, displayName, and handle', () {
      final snapshot = common.AuthorSnapshot(
        userId: 'u1',
        handle: 'old_handle',
        displayName: 'Old Name',
        avatarUrl: 'https://cdn/old.jpg',
        verified: true,
        isPrivate: true,
      );
      final overlay = UserSummary(
        userId: 'u1',
        handle: 'new_handle',
        displayName: 'New Name',
        avatarUrl: 'https://cdn/new-full.jpg',
        avatarThumbUrl: 'https://cdn/new-thumb.jpg',
      );

      final patched = applyUserSummaryOverlay(snapshot, overlay);
      expect(patched.displayName, 'New Name');
      expect(patched.handle, 'new_handle');
      expect(patched.avatarUrl, 'https://cdn/new-thumb.jpg');
      expect(patched.verified, isTrue);
      expect(patched.isPrivate, isTrue);
    });

    testWidgets('watchUserSummary rebuilds only matching userId and is safe without provider', (
      tester,
    ) async {
      // Safe without provider:
      UserSummary? outside;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            outside = watchUserSummary(context, 'u1');
            return const SizedBox.shrink();
          },
        ),
      );
      expect(outside, isNull);

      // Selective rebuild with provider:
      final cubit = UserSummaryCubit();
      addTearDown(cubit.close);
      var u1Builds = 0;
      var u2Builds = 0;

      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                Builder(
                  builder: (context) {
                    u1Builds++;
                    final s = watchUserSummary(context, 'u1');
                    return Text(s?.displayName ?? 'none');
                  },
                ),
                Builder(
                  builder: (context) {
                    u2Builds++;
                    final s = watchUserSummary(context, 'u2');
                    return Text(s?.displayName ?? 'none');
                  },
                ),
              ],
            ),
          ),
        ),
      );

      expect(u1Builds, 1);
      expect(u2Builds, 1);

      cubit.putProfile(
        identity.Profile(userId: 'u1', handle: 'alice', displayName: 'Alice 2'),
      );
      await tester.pumpAndSettle();

      expect(u1Builds, 2);
      expect(u2Builds, 1);
      expect(find.text('Alice 2'), findsOneWidget);
    });
  });
}
