import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/session/user_ids.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../engagement/domain/engagement_feature_flag.dart';
import '../../../../graph/presentation/graph_feature_flags.dart';
import '../../../../moderation/domain/reports_feature_flag.dart';
import '../../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../../timeline/presentation/widgets/feed_post_row.dart';
import '../../../data/search_repository.dart';
import '../explore/explore_trends_section.dart';

/// The end of the trends: the newest post with a hashtag, under "Just
/// posted". Until it is there, and when it cannot be read, the hashtag's own
/// row stands for it.
class JustPosted extends StatefulWidget {
  const JustPosted({super.key, required this.latest});

  final Trend latest;

  @override
  State<JustPosted> createState() => _JustPostedState();
}

class _JustPostedState extends State<JustPosted> {
  pb.PostView? _post;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final repository = context.read<SearchRepository>();
    try {
      final page = await repository.searchPosts(
        '#${widget.latest.tag}',
        tab: SearchTab.SEARCH_TAB_LATEST,
        pageSize: 1,
      );
      if (mounted) setState(() => _post = page.posts.firstOrNull);
    } on Exception {
      // The hashtag's row stays.
    }
  }

  @override
  Widget build(BuildContext context) {
    final graphEnabled = isGraphEnabled(context);
    final reportsEnabled = isFeatureEnabled(context, kFeatureReports);
    final engagementEnabled = isFeatureEnabled(context, kFeatureEngagement);
    final viewerUserId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    final post = _post;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(
          height: AppSpacing.md,
          indent: AppSpacing.md,
          endIndent: AppSpacing.md,
        ),
        if (post == null)
          exploreTrendRow(context, widget.latest)
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Semantics(
              header: true,
              child: Text(
                'Just posted',
                style: AppTextStyles.dzHeadingS(Theme.of(context)),
              ),
            ),
          ),
          FeedPostRow(
            view: post,
            viewerUserId: viewerUserId,
            graphEnabled: graphEnabled,
            reportsEnabled: reportsEnabled,
            engagementEnabled: engagementEnabled,
          ),
        ],
      ],
    );
  }
}
