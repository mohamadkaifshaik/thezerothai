import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../data/communities_repository.dart';
import '../../domain/moderation_log.dart';
import '../bloc/community_moderation_cubit.dart';
import '../bloc/community_moderation_log_cubit.dart';
import '../communities_error_messages.dart';
import 'manage_list.dart';

/// What moderators did, newest first, as sentences under their day, each with
/// the reason given. A post hidden can be restored and a ban lifted from its
/// line.
class LogTab extends StatefulWidget {
  const LogTab({
    super.key,
    required this.communityId,
    required this.viewerUserId,
    this.now,
  });

  final String communityId;
  final String? viewerUserId;
  final DateTime? now;

  @override
  State<LogTab> createState() => _LogTabState();
}

class _LogTabState extends State<LogTab> {
  late final CommunityModerationCubit _moderation = CommunityModerationCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
  );
  late final CommunityModerationLogCubit _log = CommunityModerationLogCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
    moderation: _moderation,
  )..load();

  /// Null: everything.
  ModerationLogKind? _kind;

  @override
  void dispose() {
    unawaited(_log.close());
    unawaited(_moderation.close());
    super.dispose();
  }

  Future<void> _undo(Future<AppException?> Function() call, String done) async {
    final error = await call();
    if (!mounted) return;
    showAppSnack(
      context,
      error == null ? done : communitiesErrorMessage(error),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ManageChips<ModerationLogKind?>(
        values: const [null, ...ModerationLogKind.values],
        selected: _kind,
        label: (kind) => kind?.label ?? 'Everything',
        onSelected: (kind) => setState(() => _kind = kind),
      ),
      Expanded(
        child: BlocBuilder<CommunityModerationLogCubit, ModerationLogState>(
          bloc: _log,
          builder: (context, state) => ManageList(
            loading: state.status == ModerationLogStatus.loading,
            loadingLabel: 'Loading log',
            error: state.status == ModerationLogStatus.error
                ? state.error
                : null,
            empty: const AppEmptyView(
              icon: DzIcons.shield,
              title: 'Nothing here yet',
              subtitle:
                  'Hidden posts, bans, role changes and edits will be listed '
                  'here.',
            ),
            onLoad: _log.load,
            onMore: () => unawaited(_log.loadMore()),
            hasMore: state.hasMore,
            loadingMore: state.status == ModerationLogStatus.loadingMore,
            moreFailed: state.loadMoreFailed,
            rows: _rows(state),
          ),
        ),
      ),
    ],
  );

  List<Widget> _rows(ModerationLogState state) {
    final now = widget.now ?? DateTime.now();
    final rows = <Widget>[];
    String? day;
    for (final entry in state.entries) {
      if (_kind != null && moderationLogKind(entry.action) != _kind) continue;
      final at = entry.hasAt() ? entry.at.toDateTime() : null;
      final heading = at == null ? 'Earlier' : formatPastDay(at, now);
      if (heading != day) {
        day = heading;
        rows.add(ManageHeading(heading));
      }
      rows.add(
        BlocSelector<CommunityModerationCubit, CommunityModerationState, bool>(
          key: ValueKey('log-${entry.seq}'),
          bloc: _moderation,
          selector: (busy) =>
              busy.isBusy(entry.postId) || busy.isBusy(entry.target.userId),
          builder: (context, busy) => ModerationLogRow(
            entry: entry,
            viewerUserId: widget.viewerUserId,
            undone: state.isUndone(entry),
            undo: state.canRestore(entry)
                ? 'Restore'
                : state.canUnban(entry)
                ? 'Unban'
                : null,
            onUndo: busy ? null : () => _undoEntry(entry),
          ),
        ),
      );
    }
    return rows;
  }

  void _undoEntry(pb.ModerationLogEntry entry) => unawaited(
    entry.action == pb.ModerationLogAction.MODERATION_LOG_ACTION_BAN
        ? _undo(
            () => _log.unban(entry.target.userId),
            'Unbanned @${entry.target.handle}.',
          )
        : _undo(() => _log.restore(entry.postId), 'Restored to the community.'),
  );
}

/// One thing a moderator did: a mark in the colour of its kind, the sentence
/// with its names in bold, the reason, the time and, where there is one, the
/// way back.
class ModerationLogRow extends StatelessWidget {
  const ModerationLogRow({
    super.key,
    required this.entry,
    required this.viewerUserId,
    this.undone = false,
    this.undo,
    this.onUndo,
  });

  final pb.ModerationLogEntry entry;
  final String? viewerUserId;

  /// It was undone from this page.
  final bool undone;

  /// "Restore" or "Unban"; null where there is no way back.
  final String? undo;
  final VoidCallback? onUndo;

  static const double _mark = 36;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final parts = moderationLogSegments(entry, viewerUserId: viewerUserId);
    final time = entry.hasAt()
        ? DateFormat.jm().format(entry.at.toDateTime().toLocal())
        : '';
    // At large text the time and the way back go under the sentence.
    final beside = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    final way = undo == null
        ? null
        : AppPillButton(
            label: undo!,
            semanticsLabel: undo == 'Unban'
                ? 'Unban @${entry.target.handle}'
                : 'Restore post',
            compact: true,
            variant: AppButtonVariant.text,
            onPressed: onUndo,
          );
    final colors = context.appColors;
    final (fill, ink) = switch (moderationLogTone(entry.action)) {
      ModerationLogTone.warning => (colors.warningTint, colors.warning),
      ModerationLogTone.danger => (colors.dangerTint, theme.colorScheme.error),
      ModerationLogTone.plain => (
        theme.colorScheme.surfaceContainerHigh,
        theme.colorScheme.onSurface,
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.smd,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: _mark,
              height: _mark,
              decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
              child: DzIcon(
                moderationLogIcon(entry.action),
                size: 18,
                color: ink,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: [
                    parts.map((p) => p.$1).join(),
                    if (entry.reason.isNotEmpty) entry.reason,
                    if (time.isNotEmpty) time,
                    if (undone) 'undone',
                  ].join(', '),
                  excludeSemantics: true,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSpacing.minTapTarget,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              for (final (text, name) in parts)
                                TextSpan(
                                  text: text,
                                  style: name
                                      ? const TextStyle(
                                          fontWeight: AppTypeTokens.weightUi,
                                        )
                                      : null,
                                ),
                            ],
                          ),
                          style: theme.textTheme.bodyLarge,
                        ),
                        if (entry.reason.isNotEmpty)
                          Text(entry.reason, style: muted),
                        if (undone) Text('Undone', style: muted),
                        if (!beside && time.isNotEmpty)
                          Text(time, style: muted),
                      ],
                    ),
                  ),
                ),
                if (!beside) ?way,
              ],
            ),
          ),
          if (beside) ...[
            ?way,
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.smd),
              child: ExcludeSemantics(child: Text(time, style: muted)),
            ),
          ],
        ],
      ),
    );
  }
}
