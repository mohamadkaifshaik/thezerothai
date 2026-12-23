import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/inputs/character_counter.dart';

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

  /// A tool's box, which is its tap target.
  static const double toolSize = 48;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => _frame(context, box.maxHeight),
    );
  }

  Widget _frame(BuildContext context, double height) {
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          key: const ValueKey('composer-header'),
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.sm,
            6,
            12,
            6,
          ),
          child: Row(
            children: [
              AppIconButton(
                icon: Icons.close,
                tooltip: 'Close',
                onPressed: onClose,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Semantics(
                  header: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      title,
                      maxLines: 1,
                      style: AppTextStyles.dzComposeTitle(theme),
                    ),
                  ),
                ),
              ),
              if (onDrafts case final onDrafts?)
                // On a phone, large text has no room for the word beside the
                // title.
                if (phone && MediaQuery.textScalerOf(context).scale(1) >= 1.5)
                  AppIconButton(
                    icon: Icons.edit_note,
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
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .5,
                ),
                child: action,
              ),
            ],
          ),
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
            border: Border(top: BorderSide(color: context.appColors.rule)),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 16, 6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: toolSize),
              child: Row(
                children: [
                  Expanded(
                    child: IconButtonTheme(
                      data: IconButtonThemeData(
                        style: IconButton.styleFrom(
                          foregroundColor: context.appColors.accentText,
                          disabledForegroundColor: theme.disabledColor,
                          fixedSize: const Size.square(toolSize),
                          minimumSize: const Size.square(toolSize),
                          padding: EdgeInsets.zero,
                          iconSize: AppIconSize.lg - 1,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.standard,
                        ),
                      ),
                      child: _ToolRow(tools: tools),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  CharacterCounter.ring(remaining: remaining, ringOf: limit),
                ],
              ),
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
      const size = ComposerFrame.toolSize;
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
  });

  final String avatarUrl;
  final String avatarName;
  final List<Widget> children;

  static const double avatar = 40;

  /// The words: 18 on 26 on a phone, 20 on 29 wider.
  static TextStyle style(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return AppTextStyles.dzBody(Theme.of(context))
        .copyWith(fontSize: phone ? 18 : 20, height: phone ? 26 / 18 : 29 / 20);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.sm,
      AppSpacing.md,
      AppSpacing.md,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: AppAvatar(
            url: avatarUrl,
            name: avatarName,
            radius: avatar / 2,
          ),
        ),
        const SizedBox(width: AppSpacing.smd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
