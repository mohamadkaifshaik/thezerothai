part of 'thread_screen.dart';

/// "Post your reply": the viewer's photo, the words and Add photo. A tap
/// opens it in place: the words may take five lines, and under them come the
/// tools (photo, emoji on a phone, the full reply page), what is left of the
/// length, and Reply.
///
/// On a phone ([floating]) it is a rounded card over the page. Wider it is a
/// row under the opened post, with Reply in sight from the start.
class _ReplyBox extends StatefulWidget {
  const _ReplyBox({
    required this.focusNode,
    this.postId,
    this.blocked = false,
    this.blockedHint = kReplyNotAllowedHint,
    this.floating = false,
  });

  /// The viewer may not reply to the open post: the field and Reply are
  /// disabled, with [blockedHint] ("Only members of `<name>` can reply" for a
  /// post in a community, else a why-less one).
  final bool blocked;
  final String blockedHint;

  /// Focused by Reply on the open post.
  final FocusNode focusNode;

  /// The open post: the tools open the reply page for it.
  final String? postId;
  final bool floating;

  @override
  State<_ReplyBox> createState() => _ReplyBoxState();
}

class _ReplyBoxState extends State<_ReplyBox> {
  // Starts from the cubit's text: the box is rebuilt when the window crosses
  // the inline / floating width, and the draft must survive it.
  late final _controller = TextEditingController(
    text: context.read<ComposerCubit>().state.draft.text,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The reply page, with the words typed here: they move there, so they are
  /// never sent twice.
  Future<void> _openPage(ReplyStart start) async {
    final text = _controller.text;
    final cubit = context.read<ComposerCubit>();
    final thread = context.read<ThreadCubit>();
    final reply = context.push<pb.PostView>(
      AppRouter.composeReplyPath(widget.postId!, start: start),
      extra: text.isEmpty ? null : text,
    );
    widget.focusNode.unfocus();
    _controller.clear();
    cubit.textChanged('');
    final created = await reply;
    if (created != null && !thread.isClosed) thread.replyPosted(created);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<ComposerCubit>();
    return ListenableBuilder(
      listenable: widget.focusNode,
      builder: (context, _) => BlocConsumer<ComposerCubit, ComposerState>(
        listenWhen: (before, after) =>
            (after.status == ComposerStatus.posted &&
                before.status != ComposerStatus.posted) ||
            (after.sessionEnded && !before.sessionEnded),
        // The thread screen clears the cubit's draft on a post, the cubit
        // itself when the session ended (the old account's text goes); this
        // clears the field.
        listener: (context, state) {
          _controller.clear();
          widget.focusNode.unfocus();
        },
        builder: (context, state) {
          final open =
              widget.focusNode.hasFocus ||
              state.draft.text.isNotEmpty ||
              state.isSubmitting;
          final viewer = viewerAuthorSnapshot(
            context.read<OnboardingBloc>().state.profile,
          );
          final canOpenPage =
              widget.postId != null && !widget.blocked && !state.sessionEnded;
          final posts = context.read<PostsRepository>();
          final photos =
              canOpenPage &&
              ReplyPickers(
                mediaFlag: isFeatureEnabled(context, kFeatureMedia),
                gifFlag: isFeatureEnabled(context, kFeatureGif),
                mediaSub: posts.subFeatureEnabled(kPostsSubFeatureMedia),
                gifSub: posts.subFeatureEnabled(kFeatureGif),
              ).photo;
          Widget tool(DzIconData icon, String label, ReplyStart start) =>
              ComposerToolButton(
                icon: icon,
                tooltip: label,
                onPressed: state.isSubmitting
                    ? null
                    : () => unawaited(_openPage(start)),
              );
          final addPhoto = photos
              ? tool(DzIcons.image, 'Add photo', ReplyStart.photo)
              : null;
          final reply = AppPillButton(
            label: 'Reply',
            compact: true,
            busy: state.isSubmitting,
            busySemanticsLabel: 'Sending reply',
            onPressed: state.canSubmit && !widget.blocked ? cubit.submit : null,
          );
          final words = Row(
            children: [
              ExcludeSemantics(
                child: AppAvatar(
                  url: viewer.avatarUrl,
                  radius: widget.floating ? 19 : 20,
                  name: viewer.displayName,
                ),
              ),
              SizedBox(width: widget.floating ? 10 : 12),
              Expanded(child: _field(theme, cubit, state)),
              if (!open) ...[
                ?addPhoto,
                if (!widget.floating) ...[
                  const SizedBox(width: AppSpacing.xs),
                  reply,
                ],
              ],
            ],
          );
          final content = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              words,
              if (open) ...[
                Row(
                  children: [
                    DraftProblemHint(
                      problem: state.draft.problem,
                      limit: state.draft.maxCodePoints,
                    ),
                  ],
                ),
                // Large text puts Reply on its own line.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ?addPhoto,
                        if (canOpenPage && widget.floating)
                          tool(DzIcons.smile, 'Add emoji', ReplyStart.emoji),
                        if (canOpenPage)
                          tool(DzIcons.expand, 'Expand reply', ReplyStart.text),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (state.draft.text.isNotEmpty) ...[
                          CharacterCounter.ring(
                            remaining: state.draft.remaining,
                            ringOf: state.draft.maxCodePoints,
                            ringSize: 20,
                            // The number only when it starts to matter.
                            showNumber:
                                state.draft.remaining <=
                                CharacterCounter.warnAt,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                        ],
                        reply,
                      ],
                    ),
                  ],
                ),
              ],
            ],
          );
          return KeyedSubtree(
            key: const ValueKey('reply-box'),
            child: widget.floating
                ? _card(context, content)
                : DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppPostDetail.rule(context)),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: kFeedPostGutter,
                        vertical: 14,
                      ),
                      child: content,
                    ),
                  ),
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, Widget content) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppPostDetail.replyBarFill(context),
      border: Border.all(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppPalette.controlBorderDark
            : AppPalette.controlBorderLight,
      ),
      // Round at one line; opened it keeps the corners.
      borderRadius: BorderRadius.circular(_barHeight / 2),
      boxShadow: AppShadows.navBar,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _barHeight),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppSpacing.sm,
        ),
        child: Center(heightFactor: 1, child: content),
      ),
    ),
  );

  static const double _barHeight = 56;

  Widget _field(ThemeData theme, ComposerCubit cubit, ComposerState state) {
    final style = AppTextStyles.dzBody(theme)
        .copyWith(fontSize: widget.floating ? 16 : 17, height: 22 / 16);
    return TextField(
      controller: _controller,
      focusNode: widget.focusNode,
      // Opened in a session that has ended: nothing more can be sent.
      enabled: !state.isSubmitting && !widget.blocked && !state.sessionEnded,
      minLines: 1,
      maxLines: 5,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(kComposerInputCap)],
      style: style,
      decoration: InputDecoration(
        hintText: widget.blocked ? widget.blockedHint : 'Post your reply',
        hintStyle: style.copyWith(color: theme.colorScheme.onSurfaceVariant),
        hintMaxLines: 1,
        isDense: true,
        filled: false,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.smd),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
      ),
      onChanged: cubit.textChanged,
    );
  }
}
