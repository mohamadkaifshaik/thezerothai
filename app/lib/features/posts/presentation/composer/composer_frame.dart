import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import 'composer_tool_button.dart';

/// The one layout of the post and the reply composer, full screen and in a
/// dialog: Close, [title], Drafts and [action] on top; [body], which scrolls;
/// then one row of [tools] with what is left of the length. A [panel] (emoji,
/// the recent photos) stands under the tools in place of the keyboard.
class ComposerFrame extends StatelessWidget {
  const ComposerFrame({
    super.key,
    required this.title,
    required this.onClose,
    this.onDrafts,
    required this.action,
    this.busy = false,
    required this.body,
    this.onBodyTap,
    required this.tools,
    this.problem,
    required this.remaining,
    required this.limit,
    this.panel,
  });

  final String title;

  /// Null while it is being sent.
  final VoidCallback? onClose;
  final VoidCallback? onDrafts;

  /// Post, Schedule or Reply.
  final Widget action;

  /// Draws a progress line under the header (the button announces it).
  final bool busy;
  final List<Widget> body;

  /// A tap under the last line of [body] (it goes on writing).
  final VoidCallback? onBodyTap;
  final List<Widget> tools;

  /// What is wrong with the words, above the tools; lays itself out as the
  /// child of a row.
  final Widget? problem;
  final int remaining;
  final int limit;
  final Widget? panel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => _frame(context, box.maxHeight),
    );
  }

  Widget _frame(BuildContext context, double height) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppHeaderRow(
          key: const ValueKey('composer-header'),
          title: title,
          // Smaller at very large text rather than cut.
          titleContent: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(title),
          ),
          close: true,
          onBack: onClose,
          actions: [
            if (onDrafts case final onDrafts?)
              // On a phone, large text has no room for the word beside the
              // title.
              if (phone && MediaQuery.textScalerOf(context).scale(1) >= 1.5)
                AppIconButton(
                  icon: DzIcons.compose,
                  tooltip: 'Drafts',
                  onPressed: onDrafts,
                )
              else
                AppPillButton(
                  label: 'Drafts',
                  variant: AppButtonVariant.text,
                  singleLine: true,
                  compact: true,
                  onPressed: onDrafts,
                ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .5,
              ),
              child: action,
            ),
          ],
        ),
        if (busy)
          const ExcludeSemantics(child: LinearProgressIndicator(minHeight: 2)),
        Expanded(
          key: const ValueKey('composer-body'),
          // Tab goes through the whole post, below the fold too, before the
          // tools.
          child: FocusTraversalGroup(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  excludeFromSemantics: true,
                  onTap: onBodyTap,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: body,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (problem case final problem?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(children: [problem]),
          ),
        DecoratedBox(
          key: const ValueKey('composer-tools'),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.appColors.hairline)),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: phone ? 6 : AppSpacing.smd,
              vertical: 6,
            ),
            child: Row(
              children: [
                Expanded(child: _ToolRow(tools: tools)),
                const SizedBox(width: AppSpacing.sm),
                CharacterCounter.ring(remaining: remaining, ringOf: limit),
                const SizedBox(width: 10),
              ],
            ),
          ),
        ),
        // The words keep their half of a short dialog.
        if (panel case final panel?)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height / 2),
            child: panel,
          ),
      ],
    );
  }
}

/// The tools side by side. When they do not all fit, they stand a little
/// apart so the edge cuts one in half: the row says that it scrolls.
class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.tools});

  final List<Widget> tools;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    key: const ValueKey('composer-tool-row'),
    builder: (context, box) {
      const size = ComposerToolButton.size;
      final whole = (box.maxWidth / size - .5).floor();
      final slot = tools.length * size <= box.maxWidth || whole < 1
          ? size
          : box.maxWidth / (whole + .5);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final tool in tools)
              SizedBox(
                width: slot,
                child: Center(child: tool),
              ),
          ],
        ),
      );
    },
  );
}

/// The viewer's photo with what they write beside it: the audience pills, the
/// field, and what is attached.
class ComposerWords extends StatelessWidget {
  const ComposerWords({
    super.key,
    required this.avatarUrl,
    required this.avatarName,
    required this.children,
    this.answers = false,
  });

  final String avatarUrl;
  final String avatarName;
  final List<Widget> children;

  /// Under the post it answers: the photo in line with that post's.
  final bool answers;

  /// Between the pills, the words and what is attached.
  static const double gap = 12;

  /// The words: 18 on 26 on a phone, 20 on 29 wider.
  static TextStyle style(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return AppTextStyles.dzBody(Theme.of(context))
        .copyWith(fontSize: phone ? 18 : 20, height: phone ? 26 / 18 : 29 / 20);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: answers
        ? const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            14,
          )
        : MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
        ? const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 14)
        : const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: AppAvatar(
            url: avatarUrl,
            name: avatarName,
            radius: answers ? 20 : 22,
          ),
        ),
        const SizedBox(width: AppSpacing.smd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: children,
          ),
        ),
      ],
    ),
  );
}

/// A tool a rule switched off still says why when it is tapped: a phone has
/// no hover for its tooltip.
class ComposerTool extends StatelessWidget {
  const ComposerTool({
    super.key,
    required this.child,
    this.blockedReason,
    this.onBlocked,
  });

  final Widget child;
  final String? blockedReason;
  final ValueChanged<String>? onBlocked;

  @override
  Widget build(BuildContext context) {
    final reason = blockedReason;
    if (reason == null || onBlocked == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onTap: () => onBlocked!(reason),
      child: child,
    );
  }
}
