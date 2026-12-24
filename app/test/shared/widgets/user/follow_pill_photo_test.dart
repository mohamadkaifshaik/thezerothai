import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/presentation/bloc/relationship_cubit.dart';
import 'package:dzeroth/features/graph/presentation/bloc/relationship_state.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/shared/widgets/user/follow_button.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockRelationshipCubit extends MockCubit<RelationshipState>
    implements RelationshipCubit {}

/// The photo viewer's Follow: X's grey pill with white text.
Future<void> _pump(WidgetTester tester, Widget child, {ThemeData? theme}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: theme ?? appDarkTheme,
        home: Scaffold(body: Center(child: child)),
      ),
    );

BoxDecoration _decoration(WidgetTester tester) =>
    tester
            .widget<DecoratedBox>(
              find
                  .descendant(
                    of: find.byType(FollowPill),
                    matching: find.byType(DecoratedBox),
                  )
                  .first,
            )
            .decoration
        as BoxDecoration;

void main() {
  for (final theme in [appDarkTheme, appLightTheme]) {
    testWidgets('photoViewer Follow is the grey pill with white text '
        '(${theme.brightness.name})', (tester) async {
      await _pump(
        tester,
        FollowPill(
          label: 'Follow',
          style: FollowPillStyle.filled,
          photoViewer: true,
          onPressed: () {},
        ),
        theme: theme,
      );
      expect(_decoration(tester).color, AppPhotoPanel.pill);
      expect(
        tester.widget<Text>(find.text('Follow')).style?.color,
        AppColors.onPhotoBackground,
      );
    });

    testWidgets('photoViewer Following is drawn as on dark '
        '(${theme.brightness.name})', (tester) async {
      await _pump(
        tester,
        FollowPill(
          label: 'Following',
          style: FollowPillStyle.outlined,
          photoViewer: true,
          onPressed: () {},
        ),
        theme: theme,
      );
      final photo = _decoration(tester);
      final photoInk = tester.widget<Text>(find.text('Following')).style?.color;
      await _pump(
        tester,
        FollowPill(
          label: 'Following',
          style: FollowPillStyle.outlined,
          onPressed: () {},
        ),
        theme: appDarkTheme,
      );
      await tester.pumpAndSettle();
      expect(photo, _decoration(tester));
      expect(
        photoInk,
        tester.widget<Text>(find.text('Following')).style?.color,
      );
    });
  }

  testWidgets('without photoViewer the filled pill is unchanged', (
    tester,
  ) async {
    await _pump(tester, FollowPill(label: 'Follow', onPressed: () {}));
    expect(_decoration(tester).color, AppFollowButton.darkFill);
  });

  testWidgets('FollowButton forwards photoViewer', (tester) async {
    final cubit = _MockRelationshipCubit();
    whenListen(
      cubit,
      const Stream<RelationshipState>.empty(),
      initialState: RelationshipState(
        relationship: graph.Relationship(
          followState: graph.FollowState.FOLLOW_STATE_NONE,
        ),
      ),
    );
    await _pump(
      tester,
      BlocProvider<RelationshipCubit>.value(
        value: cubit,
        child: const FollowButton(photoViewer: true),
      ),
    );
    expect(
      tester.widget<FollowPill>(find.byType(FollowPill)).photoViewer,
      true,
    );
    expect(_decoration(tester).color, AppPhotoPanel.pill);
  });
}
