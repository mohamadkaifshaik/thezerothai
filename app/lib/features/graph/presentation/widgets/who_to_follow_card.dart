import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';

import '../../../../core/telemetry/analytics_event.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../bloc/suggestions_cubit.dart';
import '../bloc/suggestions_state.dart';
import '../graph_feature_flags.dart';
import 'user_list_row.dart';
import '../../../../core/session/user_ids.dart';

/// How many rows the card shows before "Show more".
const kWhoToFollowCollapsedRows = 3;

/// People to follow, in a box: up to [kWhoToFollowCollapsedRows]
/// [UserListRow]s, each with a follow button, and "Show more" for the rest. In
/// the side column, and at the top of Home where there is none ([single]).
///
/// Renders nothing (and asks for nothing) unless `follow_suggestions` and
/// `graph` are both on and the viewer is known; nothing too while the list is
/// loading, empty, or unavailable (a limit, a failure, FEATURE_DISABLED): it
/// never explains itself. A followed row disappears once the server confirms
/// the follow, and when that was the last visible row the list is asked for
/// again, once per session ([SuggestionsCubit.followed]). A row the server
/// says is gone (NOT_FOUND: it blocked the viewer, was suspended or deleted)
/// is dropped silently, from the cached list too (L-1). Not a sliver:
/// wrap it in a `SliverToBoxAdapter`. Needs [SuggestionsCubit] and
/// `GraphRepository` in scope (only once the flag check passes).
class WhoToFollowCard extends StatelessWidget {
  const WhoToFollowCard({
    super.key,
    this.title = 'Who to follow',
    this.margin = const EdgeInsets.only(bottom: AppSize.sideGap),
    this.single = false,
  });

  final String title;
  final EdgeInsetsGeometry margin;

  /// One person, the first of the list.
  final bool single;

  @override
  Widget build(BuildContext context) {
    if (!isFollowSuggestionsEnabled(context)) return const SizedBox.shrink();
    final viewerUserId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    if (viewerUserId == null || viewerUserId.isEmpty) {
      return const SizedBox.shrink();
    }
    return _Loader(
      key: ValueKey(viewerUserId),
      viewerUserId: viewerUserId,
      child: _Card(title: title, margin: margin, single: single),
    );
  }
}

/// Asks the shared cubit for the list once per mount (a warm call is memory
/// only: the repository holds the 48 h answer).
class _Loader extends StatefulWidget {
  const _Loader({super.key, required this.viewerUserId, required this.child});

  final String viewerUserId;
  final Widget child;

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // After the first frame: an emit while the tree is building would mark
    // the other surface dirty mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<SuggestionsCubit>().ensureLoaded(widget.viewerUserId);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// A card that stays mounted for days (a desktop tab, a resumed phone) asks
  /// again on resume. Free while the entry is fresh (memory only, 0 RPCs); past
  /// its lifetime it is one call, shared by every surface in flight, and the
  /// stale rows go (up to 48 h). No timer, no polling.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    unawaited(
      context.read<SuggestionsCubit>().ensureLoaded(widget.viewerUserId),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Card extends StatefulWidget {
  const _Card({
    required this.title,
    required this.margin,
    required this.single,
  });

  final bool single;
  final String title;
  final EdgeInsetsGeometry margin;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SuggestionsCubit, SuggestionsState>(
      builder: (context, state) {
        final items = state.items;
        if (items.isEmpty) return const SizedBox.shrink();
        final collapsed =
            !widget.single &&
            !_expanded &&
            items.length > kWhoToFollowCollapsedRows;
        final shown = widget.single
            ? items.take(1)
            : collapsed
            ? items.take(kWhoToFollowCollapsedRows)
            : items;
        final cubit = context.read<SuggestionsCubit>();
        return ContextPaneCard(
          title: widget.title,
          margin: widget.margin,
          rows: 0,
          actionLabel: collapsed ? 'Show more' : null,
          onAction: collapsed ? () => setState(() => _expanded = true) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 2,
            children: [
              // A stable key per account: each row owns the cubit of its
              // follow button, so removing one row must not hand its cubit to
              // the account that moved up.
              for (final (i, item) in shown.indexed)
                UserListRow(
                  key: userRowKey(item.user.userId, i),
                  followSource: FollowSource.suggestions,
                  beside: true,
                  item: item,
                  onProfileTap: item.user.userId.isEmpty
                      ? null
                      : () => context.push(
                          AppRouter.profileByIdPath(item.user.userId),
                        ),
                  showDivider: false,
                  onFollowed: () => unawaited(cubit.followed(item.user.userId)),
                  onGone: () => cubit.drop(item.user.userId),
                ),
            ],
          ),
        );
      },
    );
  }
}
