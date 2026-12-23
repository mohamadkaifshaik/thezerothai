import 'dart:async';

import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../post_subscription_policy.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/router/close_routes_above.dart';
import '../../../../core/storage/app_database.dart';
import '../../../../core/telemetry/usage_reporter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../shared/widgets/post/card/conversation_row.dart';
import '../../../../shared/widgets/post/card/post_card.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../media/data/image/gif_source.dart';
import '../../../media/data/image/image_picker_service.dart';
import '../../../media/data/upload/media_repository.dart';
import '../../../media/data/upload/media_uploader.dart';
import '../../../media/domain/image_processor.dart';
import '../../../media/domain/media_feature_flag.dart';
import '../../../media/presentation/bloc/attachments_cubit.dart';
import '../../../media/presentation/media_error_messages.dart';
import '../../../media/presentation/widgets/attachment_grid.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../data/posts_repository.dart';
import '../../domain/composer_attachment_rules.dart' show kFeatureGif;
import '../../domain/posts_feature_flag.dart';
import '../../domain/reply_audience.dart';
import '../../domain/reply_pickers.dart';
import '../../domain/reply_start.dart';
import '../../domain/viewer_author_snapshot.dart';
import 'composer_cubit.dart';
import 'reply_sender.dart';
import 'composer_extras_buttons.dart' show ComposerGifButton;
import 'composer_frame.dart';
import 'composer_panel.dart';
import 'composer_route.dart';
import 'composer_screen.dart';
import '../post_error_messages.dart';
import '../drafts/draft_problem_hint.dart';
import '../shared/loaded_post.dart';
import '../../../../shared/widgets/primitives/buttons/submit_shortcut.dart';

class ReplyComposerScreen extends StatelessWidget {
  const ReplyComposerScreen({
    super.key,
    required this.postId,
    this.start = ReplyStart.text,
    this.text = '',
  });
  final String postId;

  /// Words typed before the page opened (the post page's reply box).
  final String text;

  /// How the composer opens: the field focused, or a photo / GIF picker
  /// started (the photo viewer's reply bar). A picker needs `media` (and
  /// `gif`), else it opens as [ReplyStart.text].
  final ReplyStart start;

  @override
  Widget build(BuildContext context) => LoadedPost(
    postId: postId,
    loadingFrame: (child) => Scaffold(
      appBar: AppPageBar.close(
        title: 'Reply',
        onBack: () => context.canPop()
            ? context.pop()
            : context.go(AppRouter.postPath(postId)),
      ),
      body: child,
    ),
    builder: (context, view) {
      // No composer tools (and no picker) while replying is not allowed.
      final blocked =
          !featureEnabledSnapshot(context, kPostsSubFeatureReplies) ||
          replyKnownNotAllowed(view);
      final posts = context.read<PostsRepository>();
      final pickers = ReplyPickers(
        mediaFlag: featureEnabledSnapshot(context, kFeatureMedia),
        gifFlag: featureEnabledSnapshot(context, kFeatureGif),
        mediaSub: posts.subFeatureEnabled(kPostsSubFeatureMedia),
        gifSub: posts.subFeatureEnabled(kFeatureGif),
      );
      final offered = !blocked && pickers.photo;
      return _withAttachments(
        context,
        offered: offered,
        gif: pickers.gif,
        build: (attachments) => BlocProvider(
          create: (context) => ComposerCubit.reply(
            postsRepository: posts,
            postTextLimit: () => subscriptionPostLimit(context),
            postPolicyChanges: subscriptionPostChanges(context),
            replyToPostId: postId,
            usage: UsageScope.of(context),
            // Bound to the session it was opened in: after a sign-out or an
            // account switch nothing typed here is sent, and the screen
            // leaves.
            sessionEpoch: context.read<AppDatabase?>()?.sessionEpoch,
            attachments: attachments,
            mediaOn: attachments != null,
            gifFlag: pickers.gif,
            onUnexpectedError: attachments == null
                ? null
                : context.read<UnexpectedErrorReporter>(),
            // A reply with media closes at once and sends in the background.
            replySender: attachments == null ? null : _replySenderOf(context),
          )..textChanged(text),
          child: _ReplyEditor(
            parent: view,
            text: text,
            // A picker start that is not offered (or a blocked reply) is a
            // plain focused field.
            start: blocked ? ReplyStart.text : pickers.effective(start),
            tools: attachments != null,
          ),
        ),
      );
    },
  );

  /// The session's [ReplySender], when the app provides one.
  static ReplySender? _replySenderOf(BuildContext context) {
    try {
      return context.read<ReplySender>();
    } on Object {
      return null;
    }
  }

  /// A reply holds an [AttachmentsCubit] (photos, a GIF) only when the
  /// composer offers pickers: `media` on and replying allowed. Otherwise it is
  /// text only, as before.
  Widget _withAttachments(
    BuildContext context, {
    required bool offered,
    required bool gif,
    required Widget Function(AttachmentsCubit? attachments) build,
  }) {
    if (!offered) return build(null);
    return BlocProvider<AttachmentsCubit>(
      create: (context) => AttachmentsCubit(
        picker: context.read<ImagePickerService>(),
        processor: context.read<ImageProcessor>(),
        uploader: MediaUploader(
          repository: context.read<MediaRepository>(),
          onUnexpectedError: context.read<UnexpectedErrorReporter>(),
        ),
        gifSource: gif ? context.read<GifSource>() : null,
        gifPreparer: gif ? context.read<GifPreparer>() : null,
        gifEnabled: gif,
      ),
      child: BlocListener<AttachmentsCubit, AttachmentsState>(
        listenWhen: (prev, curr) =>
            (curr.pickFailed && !prev.pickFailed) ||
            (curr.refusal != null && prev.refusal == null),
        listener: (context, state) {
          final cubit = context.read<AttachmentsCubit>();
          showAppSnack(context, state.refusal ?? kPickFailedMessage);
          if (state.refusal != null) {
            cubit.refusalShown();
          } else {
            cubit.pickFailureShown();
          }
        },
        child: Builder(
          builder: (context) => build(context.read<AttachmentsCubit>()),
        ),
      ),
    );
  }
}

class _ReplyEditor extends StatefulWidget {
  const _ReplyEditor({
    required this.parent,
    required this.start,
    required this.tools,
    required this.text,
  });
  final pb.PostView parent;
  final String text;
  final ReplyStart start;

  /// The composer holds attachments: the Photo / GIF tools show in the footer
  /// and the discard prompt counts a picked photo.
  final bool tools;
  @override
  State<_ReplyEditor> createState() => _ReplyEditorState();
}

class _ReplyEditorState extends State<_ReplyEditor>
    with ComposerPanelHost<_ReplyEditor> {
  bool _leaving = false;
  bool _asking = false;

  /// Set by the first [_leaveOnce]: the screen pops once, whatever the cubit
  /// emits until the route is gone.
  bool _left = false;

  /// The field's text. Owned here (not by the field) so it survives the
  /// editor moving between full screen and a dialog on a resize.
  late final _text = TextEditingController(text: widget.text);

  /// The field's identity across the phone page and the dialogs, so a resize
  /// keeps its focus, caret and text.
  final _fieldKey = GlobalKey(debugLabel: 'reply-field');
  final _focus = FocusNode(debugLabel: 'reply-field');

  @override
  TextEditingController get words => _text;
  @override
  FocusNode get wordsFocus => _focus;
  @override
  void wordsChanged(String text) =>
      context.read<ComposerCubit>().textChanged(text);

  @override
  void initState() {
    super.initState();
    initPanel(
      widget.start == ReplyStart.emoji
          ? ComposerPanel.emoji
          : ComposerPanel.none,
    );
    // Opened by the photo viewer's Photo / GIF button: the picker starts as
    // soon as the screen is up (a cancelled picker leaves the plain reply; the
    // footer's buttons pick again). Not on the web, where a picker needs a
    // user gesture: there the field is just focused and the buttons pick.
    if (widget.tools &&
        !kIsWeb &&
        (widget.start == ReplyStart.photo || widget.start == ReplyStart.gif)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final attachments = context.read<AttachmentsCubit>();
        unawaited(
          widget.start == ReplyStart.gif
              ? attachments.pickGif()
              : attachments.pick(),
        );
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Leaves after this frame (so [PopScope] lets it), closing first any
  /// dialog open over the screen. Once only.
  void _leaveOnce([pb.PostView? result]) {
    if (_left) return;
    _left = true;
    setState(() => _leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Already off the stack (a sign-out redirect replaced it): a pop or a
      // `go` now would take the new stack's page.
      if (!mounted || !closeRoutesAbove(context)) return;
      _pop(result);
    });
  }

  void _pop([pb.PostView? result]) {
    if (context.canPop()) {
      context.pop(result);
    } else {
      context.go(AppRouter.postPath(widget.parent.post.postId));
    }
  }

  Future<void> _close() async {
    final state = context.read<ComposerCubit>().state;
    if (_asking || state.isSubmitting) return;
    if (state.draft.text.isNotEmpty || state.hasAttachments) {
      _asking = true;
      final discard = await showAppAlertConfirm(
        context,
        title: 'Discard reply?',
        message: 'Your reply will be lost.',
        confirmLabel: 'Discard',
        cancelLabel: 'Keep editing',
        destructive: true,
      );
      _asking = false;
      if (!mounted || !discard) return;
    }
    _leaveOnce();
  }

  /// A GIF or image from the keyboard (Gboard's GIF tab, a sticker) joins
  /// the reply's attachments like a picked one, as in New Post: the reply's
  /// rules, the same limits, the same refusals. None for a text-only reply
  /// (no attachments) or a blocked one.
  ContentInsertionConfiguration? _keyboardContent(
    BuildContext context, {
    required bool blocked,
  }) {
    if (!widget.tools || blocked) return null;
    return ContentInsertionConfiguration(
      allowedMimeTypes: AttachmentsCubit.insertableMimeTypes,
      onContentInserted: (content) {
        final data = content.data;
        if (data == null) return;
        unawaited(
          context.read<AttachmentsCubit>().insertContent(
            mimeType: content.mimeType,
            bytes: data,
            rules: context.read<ComposerCubit>().rules,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final repliesOn = isFeatureEnabled(context, kPostsSubFeatureReplies);
    final viewer = viewerAuthorSnapshot(
      context.read<OnboardingBloc>().state.profile,
    );
    final blocked = !repliesOn || replyKnownNotAllowed(widget.parent);
    final keyboardContent = _keyboardContent(context, blocked: blocked);
    final fullScreen =
        ComposerPresentationScope.of(context) ==
        ComposerPresentation.fullScreen;
    return BlocConsumer<ComposerCubit, ComposerState>(
      listener: (context, state) {
        if (_left) return;
        if (state.sessionEnded) {
          // Signed out, or another account: leave, asking nothing.
          _leaveOnce();
        } else if (state.status == ComposerStatus.posted) {
          _leaveOnce(state.created);
        } else if (state.status == ComposerStatus.handedOff) {
          // The reply sender uploads and sends it; the thread shows it as it
          // goes and takes it in once it exists.
          _leaveOnce();
        } else if (state.error != null) {
          showAppSnack(context, replyErrorMessage(state.error!));
          context.read<ComposerCubit>().errorShown();
        }
      },
      builder: (context, state) {
        final cubit = context.read<ComposerCubit>();
        final reply = AppPillButton(
          label: 'Reply',
          compact: true,
          busy: state.isSubmitting,
          busySemanticsLabel: 'Sending reply',
          onPressed: !blocked && state.canSubmit ? cubit.submit : null,
        );
        return SubmitShortcut(
          // Ctrl/Cmd+Enter replies, exactly when the Reply button is on.
          canSubmit: () =>
              !blocked && cubit.state.canSubmit && !cubit.state.isSubmitting,
          onSubmit: cubit.submit,
          child: PopScope(
            canPop:
                _leaving ||
                (panel == ComposerPanel.none &&
                    !state.isSubmitting &&
                    state.draft.text.isEmpty &&
                    !state.hasAttachments),
            onPopInvokedWithResult: (didPop, _) {
              if (didPop || closePanel()) return;
              _close();
            },
            child: Semantics(
              // Full screen nothing else names the route (the dialogs are
              // named by their frame).
              label: fullScreen ? 'Reply' : null,
              namesRoute: fullScreen,
              explicitChildNodes: true,
              child: Scaffold(
                body: SafeArea(
                  child: AppMainColumn(
                    showVerticalBorders: false,
                    child: ComposerFrame(
                      title: 'Reply',
                      onClose: state.isSubmitting ? null : _close,
                      action: reply,
                      onBodyTap: blocked ? null : _focus.requestFocus,
                      body: [
                        ConversationRow(
                          key: const ValueKey('reply-target'),
                          connectAfter: true,
                          // An article's card would open its reader over the
                          // reply.
                          child: IgnorePointer(
                            ignoring: widget.parent.post.hasArticle(),
                            child: PostCard(
                              inConversation: true,
                              compactMedia: true,
                              view: widget.parent,
                              // Own posts are told apart (no "Ask to join"
                              // on the viewer's own plan).
                              viewerUserId: viewer.userId,
                              graphActionsEnabled: false,
                            ),
                          ),
                        ),
                        ComposerWords(
                          avatarUrl: viewer.avatarUrl,
                          avatarName: viewer.displayName,
                          children: [
                            _ReplyingTo(
                              handle: widget.parent.post.author.handle,
                            ),
                            _field(blocked, state, cubit, keyboardContent),
                            if (widget.tools)
                              const Padding(
                                padding: EdgeInsets.only(top: AppSpacing.sm),
                                child: AttachmentGrid(),
                              ),
                            if (blocked)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpacing.sm,
                                ),
                                child: Text(
                                  repliesOn
                                      ? replyNotAllowedHint(widget.parent)
                                      : 'Replies are not available.',
                                ),
                              ),
                          ],
                        ),
                      ],
                      tools: [
                        if (widget.tools && !blocked)
                          ..._tools(context, state.isSubmitting),
                        if (!blocked) emojiTool(enabled: !state.isSubmitting),
                      ],
                      problem: state.draft.problem == null
                          ? null
                          : DraftProblemHint(
                              problem: state.draft.problem,
                              limit: state.draft.maxCodePoints,
                            ),
                      remaining: state.draft.remaining,
                      limit: state.draft.maxCodePoints,
                      panel: panel == ComposerPanel.emoji && !blocked
                          ? emojiPanel()
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The Photo and GIF tools; the cubit's rules read what is attached now.
  List<Widget> _tools(BuildContext context, bool submitting) {
    final rules = context.read<ComposerCubit>().rules;
    final attachBusy = context.select<AttachmentsCubit, bool>(
      (c) => c.state.isBusy,
    );
    return [
      AddPhotoButton(block: rules.photo),
      if (rules.showGif)
        ComposerGifButton(
          block: rules.gif,
          enabled: !submitting && !attachBusy,
          onPressed: () => context.read<AttachmentsCubit>().pickGif(),
        ),
    ];
  }

  Widget _field(
    bool blocked,
    ComposerState state,
    ComposerCubit cubit,
    ContentInsertionConfiguration? keyboardContent,
  ) {
    final style = ComposerWords.style(context);
    return TextField(
      key: _fieldKey,
      controller: _text,
      focusNode: _focus,
      // Opened on the emoji panel: no keyboard over it.
      autofocus: !blocked && panel == ComposerPanel.none,
      enabled: !blocked && !state.isSubmitting,
      minLines: state.hasAttachments ? 2 : 3,
      maxLines: null,
      maxLengthEnforcement: MaxLengthEnforcement.none,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(kComposerInputCap)],
      style: style,
      decoration: InputDecoration(
        hintText: 'Post your reply',
        hintStyle: style.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 6),
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
      ),
      onChanged: cubit.textChanged,
      contentInsertionConfiguration: keyboardContent,
    );
  }
}

/// "Replying to @handle": muted, the handle in the accent and bold.
class _ReplyingTo extends StatelessWidget {
  const _ReplyingTo({required this.handle});

  final String handle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        text: 'Replying to ',
        children: [
          TextSpan(
            text: '@$handle',
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontWeight: AppTypeTokens.weightUi,
            ),
          ),
        ],
      ),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: AppTypeTokens.weightBody,
      ),
    );
  }
}
