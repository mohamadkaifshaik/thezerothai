import 'package:flutter/widgets.dart';

import '../../../features/articles/presentation/articles_screen.dart'
    deferred as articles;
import '../../../features/creator_studio/presentation/creator_studio_screen.dart'
    deferred as studio;
import '../../../features/moderation/presentation/console/moderation_console_screen.dart'
    deferred as console;
import '../../../features/rankings/domain/ranking_models.dart';
import '../../../features/rankings/presentation/screens/creator_rank_screen.dart'
    deferred as creator_rank;
import '../../../features/rankings/presentation/screens/rankings_screen.dart'
    deferred as rankings;
import '../../widgets/states/deferred_page.dart';

final _articles = DeferredLibrary(articles.loadLibrary);
final _studio = DeferredLibrary(studio.loadLibrary);
final _console = DeferredLibrary(console.loadLibrary);
final _creatorRank = DeferredLibrary(creator_rank.loadLibrary);
final _rankings = DeferredLibrary(rankings.loadLibrary);

Widget articlesPage({
  String? articleId,
  bool preview = false,
  bool focus = false,
  bool reader = false,
  bool update = false,
}) => DeferredPage(
  library: _articles,
  builder: (_) => articles.ArticlesScreen(
    articleId: articleId,
    preview: preview,
    focus: focus,
    reader: reader,
    update: update,
  ),
);

Widget rankingsPage({RankingsBoardLink? link}) => DeferredPage(
  library: _rankings,
  builder: (_) => rankings.RankingsScreen(link: link),
);

Widget creatorRankPage({
  Key? key,
  required String handle,
  required RankingWindow window,
}) => DeferredPage(
  key: key,
  library: _creatorRank,
  builder: (_) =>
      creator_rank.CreatorRankScreen(handle: handle, window: window),
);

Widget creatorStudioPage() => DeferredPage(
  library: _studio,
  builder: (_) => studio.CreatorStudioScreen(),
);

Widget moderationConsolePage() => DeferredPage(
  library: _console,
  builder: (_) => console.ModerationConsoleScreen(),
);

Widget moderationCasePage({required String caseId}) => DeferredPage(
  library: _console,
  builder: (_) => console.ModerationCaseScreen(caseId: caseId),
);
