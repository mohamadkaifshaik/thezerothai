import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';

import '../../../../core/telemetry/analytics_event.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../bloc/suggestions_cubit.dart';
import '../bloc/suggestions_state.dart';
import '../graph_feature_flags.dart';
import 'user_list_row.dart';
import '../../../../core/session/user_ids.dart';

/// How many rows the card shows before "Show more".
const kWhoToFollowCollapsedRows = 3;

/// The "Who to follow" card: an [AppSurface] with a
/// [title], up to [kWhoToFollowCollapsedRows] [UserListRow]s (each with a
/// follow button and a local "x"), and "Show more" opening the full 5. Used
/// twice with one list behind it: titled "Who to follow" in Home's
/// `headerSlivers`, and "You might like" in the desktop right column.
///
/// Renders nothing (and asks for nothing) unless `follow_suggestions` and
/// `graph` are both on and the viewer is known; nothing too while the list is
/// loading, empty, or unavailable (a limit, a failure, FEATURE_DISABLED): it
/// never explains itself. A followed row disappears once the server confirms
/// the follow, and when that was the last visible row the list is asked for
/// again, once per session ([SuggestionsCubit.followed]); the "x" hides a row
/// for the session only and never asks again. A row the server
/// says is gone (NOT_FOUND: it blocked the viewer, was suspended or deleted)
/// is dropped silently, from the cached list too (L-1). Not a sliver:
/// wrap it in a `SliverToBoxAdapter`. Needs [SuggestionsCubit] and
/// `GraphRepository` in scope (only once the flag check passes).
class WhoToFollowCard extends StatelessWidget {
  const WhoToFollowCard({
    super.key,
    this.title = 'Who to follow',
    this.margin = EdgeInsets.zero,
    this.homeReferenceStyle = false,
    this.allowExpand = false,
  });

  final String title;
  final EdgeInsetsGeometry margin;
  final bool homeReferenceStyle;
  final bool allowExpand;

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
      child: _Card(
        title: title,
        margin: margin,
        homeReferenceStyle: homeReferenceStyle,
        allowExpand: allowExpand,
      ),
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
    required this.homeReferenceStyle,
    required this.allowExpand,
  });

  final bool homeReferenceStyle;
  final bool allowExpand;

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
        final referenceStyle = widget.homeReferenceStyle;
        final singleItemMode = referenceStyle && !widget.allowExpand;
        final collapsed =
            !singleItemMode &&
            !_expanded &&
            items.length > kWhoToFollowCollapsedRows;
        final shown = singleItemMode
            ? items.take(1).toList()
            : collapsed
            ? items.take(kWhoToFollowCollapsedRows).toList()
            : items;
        final cubit = context.read<SuggestionsCubit>();
        final theme = Theme.of(context);
        return AppSurface(
          margin: widget.margin,
          padding: referenceStyle
              ? const EdgeInsets.only(bottom: AppSpacing.sm)
              : EdgeInsets.zero,
          borderColor: referenceStyle && theme.brightness == Brightness.light
              ? AppPalette.lightContainerHighest
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: referenceStyle
                    ? const EdgeInsetsDirectional.fromSTEB(
                        AppSpacing.md,
                        AppSpacing.smd + 2,
                        AppSpacing.smd,
                        AppSpacing.sm,
                      )
                    : const EdgeInsetsDirectional.fromSTEB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.xs,
                      ),
                child: Semantics(
                  header: true,
                  child: Text(
                    widget.title,
                    style: referenceStyle
                        ? AppTextStyles.dzHeadingS(theme)
                        : AppTextStyles.cardTitleFor(context),
                  ),
                ),
              ),
              // A stable key per account: each row owns the cubit of its
              // follow button, so removing one row must not hand its cubit to
              // the account that moved up.
              for (var i = 0; i < shown.length; i++)
                UserListRow(
                  key: userRowKey(shown[i].user.userId, i),
                  followSource: FollowSource.suggestions,
                  homeSuggestion: referenceStyle,
                  verticalInset: referenceStyle ? 0 : AppSpacing.sm,
                  avatarGap: referenceStyle ? 4 : AppSpacing.md,
                  handleStyle: referenceStyle
                      ? const TextStyle(fontWeight: FontWeight.w400)
                      : null,
                  item: shown[i],
                  onProfileTap: shown[i].user.userId.isEmpty
                      ? null
                      : () => context.push(
                          AppRouter.profileByIdPath(shown[i].user.userId),
                        ),
                  showDivider: collapsed || i < shown.length - 1,
                  onFollowed: () =>
                      unawaited(cubit.followed(shown[i].user.userId)),
                  onGone: () => cubit.drop(shown[i].user.userId),
                  onDismiss: () => cubit.hide(shown[i].user.userId),
                ),
              if (collapsed)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, AppSpacing.minTapTarget),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                    ),
                    onPressed: () => setState(() => _expanded = true),
                    child: const Text('Show more'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
