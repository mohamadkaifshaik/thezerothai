import 'package:flutter/widgets.dart';

import '../../../features/articles/presentation/articles_screen.dart';
import '../../../features/creator_studio/presentation/creator_studio_screen.dart';
import '../../../features/moderation/presentation/console/moderation_console_screen.dart';
import '../../../features/rankings/domain/ranking_models.dart';
import '../../../features/rankings/presentation/screens/creator_rank_screen.dart';
import '../../../features/rankings/presentation/screens/rankings_screen.dart';

Widget articlesPage({
  String? articleId,
  bool preview = false,
  bool focus = false,
  bool reader = false,
  bool update = false,
}) => ArticlesScreen(
  articleId: articleId,
  preview: preview,
  focus: focus,
  reader: reader,
  update: update,
);

Widget rankingsPage({RankingsBoardLink? link}) => RankingsScreen(link: link);

Widget creatorRankPage({
  Key? key,
  required String handle,
  required RankingWindow window,
}) => CreatorRankScreen(key: key, handle: handle, window: window);

Widget creatorStudioPage() => const CreatorStudioScreen();

Widget moderationConsolePage() => const ModerationConsoleScreen();

Widget moderationCasePage({required String caseId}) =>
    ModerationCaseScreen(caseId: caseId);
