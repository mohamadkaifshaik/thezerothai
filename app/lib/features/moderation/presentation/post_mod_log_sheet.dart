import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/moderation/v1/challenges.pb.dart' as pb;
import '../../../shared/format/calendar_day.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_icon_disc.dart';
import '../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../shared/widgets/primitives/overlays/app_sheet_form.dart';
import '../data/moderation_repository.dart';
import '../domain/post_log.dart';

/// The title of the sheet and of the menu entry that opens it.
const kPostLogTitle = 'What happened to this post';

/// Opens the log of [postId]: what changed, who decided and when.
Future<void> showPostLogSheet(BuildContext context, {required String postId}) {
  final repository = context.read<ModerationRepository>();
  return showAppSheet<void>(
    context: context,
    semanticLabel: kPostLogTitle,
    tabletDialogMaxWidth: AppSize.sheetDialog,
    builder: (_) => PostLogSheet(load: () => repository.postLog(postId)),
  );
}

/// The log as a short timeline, oldest first; the last step is where it stands
/// now. It names roles, never a reporter, a challenger or a voter.
class PostLogSheet extends StatefulWidget {
  const PostLogSheet({super.key, required this.load, this.now = DateTime.now});

  final Future<pb.GetPostModLogResponse> Function() load;
  final DateTime Function() now;

  @override
  State<PostLogSheet> createState() => _PostLogSheetState();
}

class _PostLogSheetState extends State<PostLogSheet> {
  List<PostLogStep>? _steps;
  AppException? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final log = await widget.load();
      if (mounted) setState(() => _steps = postLogSteps(log));
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final steps = _steps;
    return AppSheetForm(
      title: kPostLogTitle,
      note: 'Open to everyone, so decisions can be checked.',
      cancel: false,
      action: AppPillButton(
        label: 'Close',
        variant: AppButtonVariant.outline,
        size: AppButtonSize.large,
        onPressed: () => Navigator.of(context).pop(),
      ),
      children: [
        const SizedBox(height: AppSpacing.md),
        if (_error case final error?)
          AppErrorView(error: error, onRetry: _load)
        else if (steps == null)
          const SizedBox(
            height: 120,
            child: AppLoadingView(label: 'Loading what happened'),
          )
        else if (steps.isEmpty)
          Text(
            'Nothing yet. Its label is the one the author chose.',
            style: theme.textTheme.bodyMedium,
          )
        else
          for (final (i, step) in steps.indexed)
            _Step(step, last: i == steps.length - 1, now: widget.now()),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.step, {required this.last, required this.now});

  final PostLogStep step;
  final bool last;
  final DateTime now;

  static const _disc = 36.0;

  /// "Mon, 9:10 AM" in the last week, else the day.
  String _when(DateTime at) => now.difference(at).inDays < 7
      ? '${DateFormat.E().format(at)}, ${DateFormat.jm().format(at)}'
      : formatDayNear(at, now);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final muted = theme.colorScheme.onSurfaceVariant;
    final when = switch (step.at) {
      final at? => Text(
        _when(at),
        style: theme.textTheme.bodySmall?.copyWith(color: muted),
      ),
      null => null,
    };
    // At large text the time needs a line of its own.
    final below = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                AppIconDisc(
                  icon: switch (step.mark) {
                    PostLogMark.label => last ? DzIcons.check : DzIcons.info,
                    PostLogMark.challenge => DzIcons.flag,
                    PostLogMark.author => DzIcons.person,
                    PostLogMark.moderator => DzIcons.shield,
                    PostLogMark.waiting => DzIcons.clock,
                  },
                  size: _disc,
                  fill: last
                      ? colors.tealTint
                      : theme.colorScheme.surfaceContainerHigh,
                  ink: last ? colors.accentText : theme.colorScheme.onSurface,
                ),
                if (!last)
                  Expanded(child: Container(width: 2, color: colors.hairline)),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  top: 6,
                  bottom: last ? AppSpacing.xs : 18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: 10,
                      children: [
                        Expanded(
                          child: Text(
                            step.title,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        if (!below) ?when,
                      ],
                    ),
                    if (step.detail.isNotEmpty)
                      Text(
                        step.detail,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    if (below) ?when,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
