part of 'thread_screen.dart';

class _AddToThreadRow extends StatelessWidget {
  const _AddToThreadRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final accent = light ? AppPalette.tealText : theme.colorScheme.primary;
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.smd,
            ),
            child: Row(
              children: [
                CustomPaint(
                  painter: _DashedCircle(
                    light ? AppThread.addBorder : theme.colorScheme.outline,
                  ),
                  child: SizedBox.square(
                    dimension: AppThread.avatar,
                    child: Center(
                      child: DzIcon(
                        DzIcons.plus,
                        size: AppIconSize.action,
                        strokeWidth: 2.4,
                        color: accent,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.smd),
                Expanded(
                  child: Text(
                    'Add to thread',
                    style: AppTextStyles.dzBody(theme).copyWith(
                      color: accent,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, thickness: 1, color: AppPostDetail.rule(context)),
      ],
    );
  }
}

class _DashedCircle extends CustomPainter {
  const _DashedCircle(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 2.0;
    const dashCount = 12;
    const step = 2 * math.pi / dashCount;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final circle = (Offset.zero & size).deflate(strokeWidth / 2);
    for (var i = 0; i < dashCount; i++) {
      canvas.drawArc(circle, i * step, step * 0.6, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedCircle oldDelegate) => oldDelegate.color != color;
}

/// Below the replies: the viewer's reply in flight, then the page state
/// (spinner / inline retry / "Show more replies" / empty guidance).
class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.empty});

  final ThreadState state;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<ThreadCubit>();
    final Widget page;
    if (state.loadingMore) {
      page = const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    } else if (state.loadMoreError != null) {
      page = Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                "Couldn't load more replies.",
                style: theme.textTheme.bodyMedium,
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, AppSpacing.minTapTarget),
              ),
              onPressed: cubit.retryLoadMore,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    } else if (state.hasMore) {
      // Pages can come back short; the button always makes progress.
      page = Center(
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, AppSpacing.minTapTarget),
          ),
          onPressed: cubit.loadMore,
          child: const Text('Show more replies'),
        ),
      );
    } else if (empty) {
      page = const AppEmptyView(
        icon: Icons.chat_bubble_outline,
        title: 'No replies yet',
        subtitle: 'Start the conversation below.',
      );
    } else {
      page = const SizedBox.shrink();
    }
    return Column(
      children: [
        BlocBuilder<ComposerCubit, ComposerState>(
          buildWhen: (a, b) => a.isSubmitting != b.isSubmitting,
          builder: (context, composer) => composer.isSubmitting
              ? Column(
                  children: [
                    PendingPostRow(
                      text: composer.draft.text,
                      author: viewerAuthorSnapshot(
                        context.read<OnboardingBloc>().state.profile,
                      ),
                      // The spinner on the button is the one live
                      // announcement ("Sending reply").
                      semanticsLabel: null,
                    ),
                    const Divider(height: 1),
                  ],
                )
              : const SizedBox.shrink(),
        ),
        page,
      ],
    );
  }
}

/// Docked below the thread on phones and inline on wider screens.
class _ReplyComposer extends StatefulWidget {
  const _ReplyComposer({
    required this.focusNode,
    this.blocked = false,
    this.blockedHint = kReplyNotAllowedHint,
    this.compact = false,
  });

  /// The viewer may not reply to the open post: the field and Reply are
  /// disabled, with [blockedHint] ("Only members of `<name>` can reply" for a
  /// post in a community, else a why-less one).
  final bool blocked;
  final String blockedHint;

  /// Focused by Reply on the open post.
  final FocusNode focusNode;

  /// The phone row (below 600 dp): a 36 dp avatar, the 15 sp prompt and the
  /// compact Reply, at the design's 12 / 20 padding. Wider keeps the 48 dp
  /// avatar column and the 20 sp prompt.
  final bool compact;

  @override
  State<_ReplyComposer> createState() => _ReplyComposerState();
}

class _ReplyComposerState extends State<_ReplyComposer> {
  // Starts from the cubit's text: the composer is rebuilt when the window
  // crosses the inline / docked width, and the draft must survive it.
  late final _controller = TextEditingController(
    text: context.read<ComposerCubit>().state.draft.text,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<ComposerCubit>();
    return BlocConsumer<ComposerCubit, ComposerState>(
      listenWhen: (before, after) =>
          (after.status == ComposerStatus.posted &&
              before.status != ComposerStatus.posted) ||
          (after.sessionEnded && !before.sessionEnded),
      // The thread screen clears the cubit's draft on a post, the cubit itself
      // when the session ended (the old account's text goes); this clears the
      // field.
      listener: (context, state) => _controller.clear(),
      builder: (context, state) {
        final compact = widget.compact;
        final viewer = viewerAuthorSnapshot(
          context.read<OnboardingBloc>().state.profile,
        );
        final avatarUrl = viewer.avatarUrl;
        // Phones use the design's 15 sp regular prompt. Wider: X's inline prompt,
        // the 20 dp title size at regular weight.
        final textStyle = compact
            ? AppTextStyles.dzBody(theme)
            : theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w400);
        final border = OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: AppPostDetail.controlBorder(context)),
        );
        final light = theme.brightness == Brightness.light;
        final field = TextField(
          controller: _controller,
          focusNode: widget.focusNode,
          // Opened in a session that has ended: nothing more can be sent.
          enabled:
              !state.isSubmitting && !widget.blocked && !state.sessionEnded,
          minLines: 1,
          maxLines: 5,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [
            LengthLimitingTextInputFormatter(kComposerInputCap),
          ],
          style: textStyle,
          decoration: InputDecoration(
            hintText: widget.blocked ? widget.blockedHint : 'Post your reply',
            hintStyle: textStyle?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            filled: compact,
            fillColor: compact && light
                ? AppPalette.white
                : theme.colorScheme.surface,
            constraints: compact ? const BoxConstraints(minHeight: 44) : null,
            isDense: compact,
            contentPadding: compact
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 11)
                : null,
            border: compact ? border : InputBorder.none,
            enabledBorder: compact ? border : InputBorder.none,
            focusedBorder: compact
                ? border.copyWith(
                    borderSide: BorderSide(color: theme.colorScheme.primary),
                  )
                : InputBorder.none,
            disabledBorder: compact ? border : InputBorder.none,
          ),
          onChanged: cubit.textChanged,
        );
        if (compact) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    ExcludeSemantics(
                      child: AppAvatar(
                        url: avatarUrl,
                        radius: 18,
                        name: viewer.displayName,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: field),
                    const SizedBox(width: 10),
                    AppPillButton(
                      label: 'Reply',
                      compact: true,
                      size: AppButtonSize.replyDock,
                      variant: AppButtonVariant.navy,
                      busy: state.isSubmitting,
                      busySemanticsLabel: 'Sending reply',
                      onPressed: state.canSubmit && !widget.blocked
                          ? cubit.submit
                          : null,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 46,
                    end: 64,
                    top: 4,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: DraftProblemHint(problem: state.draft.problem),
                      ),
                      CharacterCounter(
                        remaining: state.draft.remaining,
                        limit: state.draft.maxCodePoints,
                        compactFraction: true,
                        textStyle: AppTextStyles.dzFootnote(theme),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        final gutter = postCardGutterOf(context);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              bottom: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: gutter,
              vertical: AppSpacing.smd,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: kPostAvatarGap,
                      ),
                      child: ExcludeSemantics(
                        child: SizedBox(
                          width: AppSpacing.minTapTarget,
                          child: Center(
                            child: AppAvatar.sized(
                              url: avatarUrl,
                              size: AppAvatarSize.post,
                              name: viewer.displayName,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: field),
                    const SizedBox(width: AppSpacing.sm),
                    // The designs' `.btn.primary.sm`: a 36 dp pill in the
                    // 48 dp target.
                    AppPillButton(
                      label: 'Reply',
                      compact: true,
                      busy: state.isSubmitting,
                      busySemanticsLabel: 'Sending reply',
                      onPressed: state.canSubmit && !widget.blocked
                          ? cubit.submit
                          : null,
                    ),
                  ],
                ),
                if (state.draft.text.isNotEmpty)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      DraftProblemHint(problem: state.draft.problem),
                      CharacterCounter(remaining: state.draft.remaining),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
