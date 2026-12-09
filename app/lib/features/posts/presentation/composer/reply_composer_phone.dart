part of 'reply_composer_screen.dart';

// The phone reply page (screen 42): a 60 dp header with the Reply pill, the
// post being answered joined to the viewer's avatar by a rail, a borderless
// field with an inline photo preview, a toolbar under a hairline (photo, GIF,
// emoji, the counter), the emoji panel in place of the keyboard and a
// "Discard reply?" bottom sheet. Phone only (< 600 dp);
// the tablet and desktop dialogs keep the editor in `reply_composer_screen`.

/// Whether the reply composer draws the phone page: full screen under 600 dp.
bool _replyPhoneLayout(BuildContext context) =>
    ComposerPresentationScope.of(context) == ComposerPresentation.fullScreen &&
    MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;

/// Asks "Discard reply?" in a bottom sheet; true to discard.
Future<bool?> _askDiscardSheet(BuildContext context) => showAppSheet<bool>(
  context: context,
  semanticLabel: 'Discard reply?',
  material: const MaterialSheetOptions(
    showDragHandle: false,
    isScrollControlled: true,
    useSafeArea: true,
  ),
  builder: (_) => const _ReplyDiscardSheet(),
);

class _ReplyDiscardSheet extends StatelessWidget {
  const _ReplyDiscardSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPostDetail.inkLight : theme.colorScheme.onSurface;
    final muted = light
        ? AppPostDetail.mutedLight
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Discard reply?',
              style: AppTextStyles.dzComposeTitle(theme)
                  .copyWith(fontSize: AppReplyPage.titleSize, color: ink),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Your reply won’t be saved.',
            style: AppTextStyles.dzBody(theme).copyWith(color: muted),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppPalette.danger,
              foregroundColor: AppPalette.white,
              minimumSize: const Size.fromHeight(AppReplyPage.actionHeight),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Discard'),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            style: OutlinedButton.styleFrom(
              foregroundColor: ink,
              minimumSize: const Size.fromHeight(AppReplyPage.actionHeight),
              shape: const StadiumBorder(),
              side: BorderSide(
                width: 1.5,
                color: light
                    ? AppReplyPage.keepBorder
                    : theme.colorScheme.outline,
              ),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Keep editing'),
          ),
        ],
      ),
    );
  }
}

/// The phone page: header, scrolling body, toolbar and, while [emojiOpen],
/// the emoji panel under the toolbar in place of the keyboard.
class _ReplyPhonePage extends StatelessWidget {
  const _ReplyPhonePage({
    required this.parent,
    required this.state,
    required this.text,
    required this.fieldKey,
    required this.focus,
    required this.blocked,
    required this.repliesOn,
    required this.tools,
    this.keyboardContent,
    required this.emojiOpen,
    required this.onClose,
    required this.onSend,
    required this.onChanged,
    required this.onFieldTap,
    required this.onToggleEmoji,
    required this.onEmoji,
  });

  final pb.PostView parent;
  final ComposerState state;
  final TextEditingController text;
  final GlobalKey fieldKey;
  final bool blocked;
  final bool repliesOn;
  final bool tools;

  /// What the keyboard may insert (Gboard's GIFs, stickers); null takes
  /// none.
  final ContentInsertionConfiguration? keyboardContent;
  final VoidCallback? onClose;
  final VoidCallback? onSend;
  final ValueChanged<String> onChanged;
  final FocusNode focus;

  /// The emoji panel shows (the field gave up focus, so no keyboard).
  final bool emojiOpen;
  final VoidCallback onFieldTap;
  final VoidCallback onToggleEmoji;
  final ValueChanged<String> onEmoji;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPostDetail.inkLight : theme.colorScheme.onSurface;
    final accent = light ? AppPalette.tealText : context.appColors.accentText;
    final viewer = viewerAuthorSnapshot(
      context.read<OnboardingBloc>().state.profile,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ReplyPhoneHeader(
          key: const ValueKey('reply-header'),
          ink: ink,
          sending: state.isSubmitting,
          onClose: state.isSubmitting ? null : onClose,
          onSend: onSend,
        ),
        Expanded(
          key: const ValueKey('reply-body'),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppReplyPage.bodyGutter,
              vertical: AppReplyPage.bodyTop,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ReplyTargetPost(
                  key: const ValueKey('reply-target'),
                  parent: parent,
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppAvatar(
                      url: viewer.avatarUrl,
                      radius: AppThread.avatar / 2,
                      name: viewer.displayName,
                    ),
                    const SizedBox(width: AppReplyPage.columnGap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: fieldKey,
                            controller: text,
                            focusNode: focus,
                            // Opened on the emoji panel: no keyboard over it.
                            autofocus: !blocked && !emojiOpen,
                            onTap: onFieldTap,
                            enabled: !blocked && !state.isSubmitting,
                            minLines: 5,
                            maxLines: null,
                            maxLengthEnforcement: MaxLengthEnforcement.none,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(
                                kComposerInputCap,
                              ),
                            ],
                            style: AppTextStyles.dzBody(theme).copyWith(
                              fontSize: AppReplyPage.fieldSize,
                              height:
                                  AppReplyPage.fieldLine /
                                  AppReplyPage.fieldSize,
                              letterSpacing: 0,
                              color: ink,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Post your reply',
                              hintStyle: TextStyle(
                                color: light
                                    ? AppPostDetail.mutedLight
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              contentPadding: const EdgeInsets.only(
                                top: AppSpacing.sm,
                              ),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                            ),
                            onChanged: onChanged,
                            contentInsertionConfiguration: keyboardContent,
                          ),
                          if (tools)
                            const Padding(
                              padding: EdgeInsets.only(top: AppSpacing.sm),
                              child: AttachmentGrid(replyPhone: true),
                            ),
                          if (blocked)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.sm,
                              ),
                              child: Text(
                                repliesOn
                                    ? replyNotAllowedHint(parent)
                                    : 'Replies are not available.',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        _ReplyPhoneToolbar(
          key: const ValueKey('reply-footer'),
          tools: tools && !blocked
              ? _ReplyTools(submitting: state.isSubmitting, phone: true)
              : null,
          emoji: blocked
              ? null
              : IconButton(
                  tooltip: emojiOpen ? 'Show keyboard' : 'Add emoji',
                  isSelected: emojiOpen,
                  onPressed: state.isSubmitting ? null : onToggleEmoji,
                  icon: Icon(
                    emojiOpen
                        ? Icons.keyboard_outlined
                        : Icons.emoji_emotions_outlined,
                  ),
                ),
          problem: state.draft.problem,
          draft: state.draft,
        ),
        if (emojiOpen && !blocked)
          SizedBox(
            key: const ValueKey('reply-emoji-panel'),
            height: EmojiPanel.defaultHeight,
            // Taps on the panel are not taps outside the field.
            child: TextFieldTapRegion(
              child: EmojiPanel(
                onSelected: onEmoji,
                colors: EmojiPanelColors(
                  background: light
                      ? AppPalette.pearl
                      : theme.colorScheme.surface,
                  accent: accent,
                  icon: theme.colorScheme.onSurfaceVariant,
                  skinTone: theme.colorScheme.surfaceContainerHigh,
                  skinToneIndicator: theme.colorScheme.outline,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Close, the "Reply" title and the Reply pill (navy, or the pale disabled
/// pill until there is text or a photo; "Sending..." while it goes).
class _ReplyPhoneHeader extends StatelessWidget {
  const _ReplyPhoneHeader({
    super.key,
    required this.ink,
    required this.sending,
    required this.onClose,
    required this.onSend,
  });

  final Color ink;
  final bool sending;
  final VoidCallback? onClose;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: ConstrainedBox(
        // Grows with the pill at large text instead of clipping it.
        constraints: const BoxConstraints(minHeight: AppReplyPage.headerHeight),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 12, 6),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const DzIcon(DzIcons.close, size: 22),
                style: IconButton.styleFrom(
                  foregroundColor: ink,
                  minimumSize: const Size.square(AppReplyPage.closeTarget),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Reply',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.dzComposeTitle(theme)
                        .copyWith(fontSize: AppReplyPage.titleSize, color: ink),
                  ),
                ),
              ),
              AppPillButton(
                label: sending ? 'Sending…' : 'Reply',
                variant: AppButtonVariant.navy,
                compact: true,
                size: AppButtonSize.composeHeader,
                busy: sending,
                busySemanticsLabel: 'Sending reply',
                onPressed: onSend,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The post being answered: its author's avatar, a rail running down to the
/// viewer's avatar, "Name @handle . time", the text (four lines) and
/// "Replying to @handle".
class _ReplyTargetPost extends StatelessWidget {
  const _ReplyTargetPost({super.key, required this.parent});

  final pb.PostView parent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPostDetail.inkLight : theme.colorScheme.onSurface;
    final muted = light
        ? AppPostDetail.mutedLight
        : theme.colorScheme.onSurfaceVariant;
    final accent = light ? AppPalette.tealText : context.appColors.accentText;
    final post = parent.post;
    final author = post.author;
    // An article post's cover is its media and its title often its text:
    // the article card shows both (as PostCard does), so neither repeats.
    final article = post.hasArticle() ? post.article : null;
    final text = article != null && post.text.trim() == article.title.trim()
        ? ''
        : post.text;
    final name = author.displayName.isEmpty
        ? '@${author.handle}'
        : author.displayName;
    final created = post.hasCreatedAt() ? post.createdAt.toDateTime() : null;
    final time = created == null
        ? ''
        : formatRelativeTime(created, DateTime.now());
    final verified = verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    );
    final meta = [
      if (author.handle.isNotEmpty && author.displayName.isNotEmpty)
        ' @${author.handle}',
      if (time.isNotEmpty) ' · $time',
    ].join();
    final base = AppTextStyles.dzBody(theme)
        .copyWith(fontSize: AppReplyPage.metaSize, letterSpacing: 0);
    // The rail is laid out against the row's height by the Stack (not an
    // IntrinsicHeight: the media preview below cannot report intrinsic sizes).
    return Stack(
      children: [
        PositionedDirectional(
          start: (AppThread.avatar - AppThread.railWidth) / 2,
          top: AppThread.avatar + AppThread.railGap,
          bottom: AppThread.railGap,
          width: AppThread.railWidth,
          child: ColoredBox(
            key: const ValueKey('reply-rail'),
            color: light ? AppReplyPage.rail : theme.colorScheme.outline,
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppAvatar(
              url: author.avatarUrl,
              radius: AppThread.avatar / 2,
              name: author.displayName,
            ),
            const SizedBox(width: AppReplyPage.columnGap),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppReplyPage.bodyTop),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The name and the handle and time share the width
                    // (PostCard's author line): each ellipsizes within its
                    // half, and the tick after the name always stays.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: base.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (verified != null) ...[
                          const SizedBox(width: AppSpacing.xs),
                          VerifiedBadge(kind: verified),
                        ],
                        if (meta.isNotEmpty)
                          Flexible(
                            child: Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: base.copyWith(color: muted),
                            ),
                          ),
                      ],
                    ),
                    // A media-only post leaves no empty line above its media.
                    if (text.trim().isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text.rich(
                        TextSpan(
                          children: [
                            for (final span in parsePostText(
                              text,
                              post.mentions,
                            ))
                              TextSpan(
                                text: span.text,
                                style: span.kind == PostSpanKind.plain
                                    ? null
                                    : TextStyle(
                                        color: accent,
                                        fontWeight: FontWeight.w600,
                                      ),
                              ),
                          ],
                        ),
                        maxLines: AppReplyPage.targetMaxLines,
                        overflow: TextOverflow.ellipsis,
                        style: base.copyWith(
                          height:
                              AppReplyPage.targetLine / AppReplyPage.metaSize,
                          color: light ? AppReplyPage.targetInk : ink,
                        ),
                      ),
                    ],
                    if (article != null)
                      Padding(
                        key: const ValueKey('reply-target-article'),
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: ArticlePreviewCard(
                          article: article,
                          openOnTap: false,
                        ),
                      )
                    else if (post.media.isNotEmpty)
                      Padding(
                        key: const ValueKey('reply-target-media'),
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: PostMediaPreview(media: post.media),
                      ),
                    const SizedBox(height: AppSpacing.sm),
                    Text.rich(
                      TextSpan(
                        text: 'Replying to ',
                        children: [
                          TextSpan(
                            text: '@${author.handle}',
                            style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      style: base.copyWith(
                        fontSize: AppReplyPage.replyingToSize,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Under a hairline: photo, GIF and emoji (teal, 44 dp targets), the draft
/// problem and the counter at the end.
class _ReplyPhoneToolbar extends StatelessWidget {
  const _ReplyPhoneToolbar({
    super.key,
    required this.problem,
    required this.draft,
    this.tools,
    this.emoji,
  });

  final Widget? tools;

  /// The emoji panel's toggle, after [tools].
  final Widget? emoji;
  final PostDraftProblem? problem;
  final PostDraft draft;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final toolsColor = light
        ? AppPalette.tealText
        : context.appColors.accentText;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
          AppSpacing.smd,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppReplyPage.toolTarget),
          child: Row(
            children: [
              if (tools != null || emoji != null)
                IconButtonTheme(
                  data: IconButtonThemeData(
                    style: IconButton.styleFrom(
                      foregroundColor: toolsColor,
                      iconSize: AppReplyPage.toolIcon,
                      minimumSize: const Size.square(AppReplyPage.toolTarget),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [?tools, ?emoji],
                  ),
                ),
              if (problem == PostDraftProblem.tooManyLines ||
                  problem == PostDraftProblem.forbiddenCharacter ||
                  problem == PostDraftProblem.tooLong)
                DraftProblemHint(problem: problem, limit: draft.maxCodePoints)
              else
                const Spacer(),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                child: _ReplyPhoneCounter(draft: draft),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "N/limit", just the characters left from 20 on (amber), red once over.
class _ReplyPhoneCounter extends StatelessWidget {
  const _ReplyPhoneCounter({required this.draft});

  final PostDraft draft;

  /// The count turns amber and shows what is left from here.
  static const warnAt = 20;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final left = draft.remaining;
    final over = left < 0;
    final warn = left <= warnAt;
    final color = over
        ? (light ? AppPalette.danger : AppPalette.dangerOnDark)
        : warn
        ? (light ? AppPalette.amberOnLight : AppPalette.amberOnDark)
        : (light
              ? AppPostDetail.mutedLight
              : theme.colorScheme.onSurfaceVariant);
    return Semantics(
      liveRegion: true,
      label: over
          ? 'Characters over the limit: ${-left}'
          : 'Characters remaining: $left',
      excludeSemantics: true,
      child: Text(
        warn ? '$left' : '${draft.codePoints}/${draft.maxCodePoints}',
        style: TextStyle(
          fontSize: AppReplyPage.counterSize,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// The bordered "GIF" glyph of the toolbar; follows the button's colour.
class _GifGlyph extends StatelessWidget {
  const _GifGlyph();

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? AppPalette.tealText;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 2),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        child: Text(
          'GIF',
          style: TextStyle(
            fontSize: 10,
            height: 1.2,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ),
    );
  }
}
