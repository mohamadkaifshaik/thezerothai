import 'package:go_router/go_router.dart';

import '../../../features/articles/presentation/articles_screen.dart';
import '../../../features/auth/presentation/widgets/auth_gate.dart';
import '../app_router.dart';
import '../shell_framed_page.dart';

/// The article editor, preview, focus and reader routes. Root routes (the
/// editor opens over the composer too); on wide screens they keep the rail
/// ([ShellFramedPage]) except in focus mode. The editor keeps the whole
/// desktop window for its library pane.
List<RouteBase> articleRoutes() => [
  for (final suffix in [
    '',
    '/edit/:id',
    '/edit/:id/preview',
    '/edit/:id/focus',
    '/edit/:id/preview/focus',
    '/edit/:id/update',
  ])
    GoRoute(
      path: '${AppRouter.articlesPath}$suffix',
      builder: (context, state) => AuthGate(
        child: ShellFramedPage(
          location: state.matchedLocation,
          pageKey: state.pageKey,
          framed: !suffix.endsWith('/focus'),
          framedOnDesktop: false,
          child: ArticlesScreen(
            articleId: state.pathParameters['id'],
            preview: suffix.contains('/preview'),
            focus: suffix.endsWith('/focus'),
            update: suffix.endsWith('/update'),
          ),
        ),
      ),
    ),
  for (final suffix in ['', '/focus'])
    GoRoute(
      path: '/articles/:id$suffix',
      builder: (context, state) => AuthGate(
        child: ShellFramedPage(
          location: state.matchedLocation,
          pageKey: state.pageKey,
          framed: suffix.isEmpty,
          child: ArticlesScreen(
            articleId: state.pathParameters['id'],
            reader: true,
            focus: suffix.isNotEmpty,
          ),
        ),
      ),
    ),
];
