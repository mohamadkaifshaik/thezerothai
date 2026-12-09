import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../posts/domain/post_text_rules.dart' show PostDraftProblem;
import '../../../posts/presentation/composer/composer_screen.dart'
    show kComposerInputCap;
import '../../../posts/presentation/drafts/draft_problem_hint.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart' show SendProblem;
import '../../domain/messaging_feature_gate.dart';
import '../e2ee/encryption_error_messages.dart';
import '../bloc/message_composer_cubit.dart';
import '../bloc/thread_cubit.dart';
import '../messaging_error_messages.dart';
import '../thread_screen.dart' show ThreadReadOnlyLine, kMessagingReadOnlyText;
import 'messaging_access_builder.dart';

/// The counter shows from this many code points left (and for any draft with
/// a problem, so 281 reads -1 in red).
const kMessageCounterThreshold = 20;

/// Whether Enter sends (and Shift+Enter adds a line): on the web and on
/// desktop, where there is a hardware keyboard. On a phone Enter adds a line
/// and the Send button sends.
bool get messageEnterSends =>
    kIsWeb ||
    switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => false,
    };

/// The composer under a conversation: a multi-line field,
/// [CharacterCounter] near the limit, [DraftProblemHint] and a Send icon
/// button, over a [MessageComposerCubit] (provided by `ThreadScreen`).
///
/// - Hidden when `messaging` is off for the caller (the server stays
///   authoritative; a send is refused there too).
/// - Enter sends and Shift+Enter adds a line on the web and desktop
///   ([messageEnterSends]); an Enter that confirms an IME composition is left
///   alone. On a phone Enter adds a line.
/// - Degraded (read-only) mode: a banner and Send is off. Any other failed
///   send shows its friendly text above the field until the next edit; the
///   failed bubble itself lives in the thread list.
/// - Typing and sending call `ThreadCubit.noteInput` through the cubit's
///   `onActivity`.
class MessageComposer extends StatefulWidget {
  const MessageComposer({super.key});

  /// Key of the text field.
  static const fieldKey = ValueKey('message-field');

  /// Key of the Send button.
  static const sendKey = ValueKey('message-send');

  @override
  State<MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends State<MessageComposer> {
  late final TextEditingController _controller;
  final _focus = FocusNode(debugLabel: 'message composer');

  @override
  void initState() {
    super.initState();
    // Starts from the draft the outbox kept for this thread.
    _controller = TextEditingController(
      text: context.read<MessageComposerCubit>().state.draft.text,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final cubit = context.read<MessageComposerCubit>();
    if (!cubit.state.canSend) return;
    final sending = cubit.send();
    // Clear immediately for instant optimistic feedback; if an encrypted send
    // is refused, the listener in [_composer] restores the draft text.
    _controller.clear();
    unawaited(sending);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    // Ctrl+Enter (Windows, Linux) or Cmd+Enter (macOS) sends on every
    // platform, whatever plain Enter does there; `_submit` checks `canSend`
    // (nothing to send, or a send still in flight, sends nothing).
    if ((keyboard.isControlPressed || keyboard.isMetaPressed) &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed) {
      if (event is KeyDownEvent) _submit();
      return KeyEventResult.handled;
    }
    if (!messageEnterSends) return KeyEventResult.ignored;
    // Shift+Enter is a new line; so is Enter with any other modifier.
    if (keyboard.isShiftPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    // Enter that confirms an IME composition belongs to the IME.
    final composing = _controller.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _submit();
    // Swallow the repeat and the key-up too, so no line is added.
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    // No field without `messaging` for this caller; read-only Messages
    // says so in one line, hidden Messages shows nothing.
    return MessagingAccessBuilder(
      builder: (context, access) => switch (access) {
        MessagingAccess.full => _composer(context),
        MessagingAccess.readOnly => const ThreadReadOnlyLine(
          text: kMessagingReadOnlyText,
        ),
        MessagingAccess.hidden => const SizedBox.shrink(),
      },
    );
  }

  Widget _composer(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final encrypted = context.select(
      (ThreadCubit? thread) => thread?.state.encrypted ?? false,
    );
    final cubit = context.read<MessageComposerCubit>();
    return BlocListener<MessageComposerCubit, MessageComposerState>(
      listenWhen: (a, b) =>
          (b.draft.text.isEmpty && a.draft.text.isNotEmpty) ||
          (b.draft.text.isNotEmpty &&
              a.draft.text.isEmpty &&
              _controller.text.isEmpty),
      listener: (context, state) {
        if (state.draft.text.isEmpty) {
          if (_controller.text.isNotEmpty) _controller.clear();
        } else if (_controller.text.isEmpty) {
          _controller.value = TextEditingValue(
            text: state.draft.text,
            selection: TextSelection.collapsed(offset: state.draft.text.length),
          );
        }
      },
      child: BlocBuilder<MessageComposerCubit, MessageComposerState>(
        builder: (context, state) {
          final draft = state.draft;
          final showCounter =
              draft.remaining <= kMessageCounterThreshold ||
              draft.problem == PostDraftProblem.forbiddenCharacter ||
              draft.problem == PostDraftProblem.tooManyLines;
          final error = state.error;
          final wide =
              MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
          final height = wide ? AppMessagesLayout.composerWide : 44.0;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: light ? AppThread.canvas : colors.surface,
              border: Border(
                top: BorderSide(color: AppPostDetail.rule(context)),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.degraded)
                  AppNoticeBanner(
                    message: messagingErrorMessage(
                      const DegradedModeException(''),
                    ),
                  )
                else if (error != null)
                  _ErrorLine(text: messagingErrorMessage(error))
                else if (state.refusedProblem != SendProblem.none)
                  _RefusalLine(
                    problem: state.refusedProblem,
                    vaultBlocked: state.refusedVaultBlocked,
                  ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 10, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: _Pill(
                          minHeight: height,
                          child: Focus(
                            onKeyEvent: _onKey,
                            skipTraversal: true,
                            canRequestFocus: false,
                            child: TextField(
                              key: MessageComposer.fieldKey,
                              controller: _controller,
                              focusNode: _focus,
                              minLines: 1,
                              maxLines: 5,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.newline,
                              textCapitalization: TextCapitalization.sentences,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                  kComposerInputCap,
                                ),
                              ],
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontSize: 15,
                              ),
                              decoration: InputDecoration(
                                hintText: encrypted
                                    ? 'Encrypted message'
                                    : 'Message',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                hintStyle: theme.textTheme.bodyLarge?.copyWith(
                                  color: light
                                      ? AppPostDetail.mutedLight
                                      : colors.onSurfaceVariant,
                                  fontSize: 15,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                              ),
                              onChanged: cubit.textChanged,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _SendButton(
                        size: height,
                        onPressed: state.canSend ? _submit : null,
                      ),
                    ],
                  ),
                ),
                if (showCounter)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.md,
                      end: AppSpacing.md,
                      bottom: AppSpacing.sm,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        DraftProblemHint(
                          problem: draft.problem,
                          noun: 'Messages',
                        ),
                        CharacterCounter(remaining: draft.remaining),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A line above the field in the error colour, announced when it appears.
class _ErrorLine extends StatelessWidget {
  const _ErrorLine({required this.text, this.announced = true});

  final String text;

  /// False when an enclosing live region announces this line with others.
  final bool announced;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: announced ? true : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          0,
        ),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      ),
    );
  }
}

/// The reason the encrypted port refused a send before saving it. A blocked
/// send says the vault is not open only when the status said so at the time of
/// the refusal (`EncryptionStatus.vaultNotOpen`, frozen by the cubit in
/// [MessageComposerState.refusedVaultBlocked]); with no status cubit it does
/// not. The composer may be re-parented while the status banner comes and goes,
/// so the answer cannot live in this widget.
class _RefusalLine extends StatelessWidget {
  const _RefusalLine({required this.problem, required this.vaultBlocked});

  final SendProblem problem;
  final bool vaultBlocked;

  @override
  Widget build(BuildContext context) {
    final title = composerRefusalText(
      problem,
      null,
      vaultBlocked: vaultBlocked,
    );
    // Plan 6 Task 1.B: a refusal with a body (the peer cannot receive yet,
    // sending paused under `e2ee_required`) shows it under the title.
    final detail = composerRefusalDetail(problem);
    if (detail == null) return _ErrorLine(text: title);
    // One live region for both lines (code review Minor 4): a screen reader
    // announces the refusal once, title and body together.
    return Semantics(
      liveRegion: true,
      child: MergeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ErrorLine(text: title, announced: false),
            _ErrorLine(text: detail, announced: false),
          ],
        ),
      ),
    );
  }
}

/// The field's white pill (dzeroth-mobile Chat): a hairline border, no
/// shadow, at least [minHeight] tall; a longer message grows it.
class _Pill extends StatelessWidget {
  const _Pill({required this.minHeight, required this.child});

  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fill = theme.brightness == Brightness.dark
        ? theme.colorScheme.surfaceContainerHigh
        : AppPalette.white;
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      alignment: AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(
          color: theme.brightness == Brightness.light
              ? AppFollowRequests.declineBorderLight
              : theme.colorScheme.outlineVariant,
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(minHeight / 2),
      ),
      child: child,
    );
  }
}

/// The circular Send action and its enabled and disabled colors.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.size, required this.onPressed});

  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final enabled = onPressed != null;
    final light = Theme.of(context).brightness == Brightness.light;
    final button = IconButton.filled(
      key: MessageComposer.sendKey,
      tooltip: 'Send message',
      onPressed: onPressed,
      style: light
          ? IconButton.styleFrom(
              backgroundColor: AppPalette.tealElectric,
              foregroundColor: AppPalette.navy,
              disabledBackgroundColor: AppPostDetail.ruleLight,
              disabledForegroundColor: AppPostDetail.mutedLight,
              minimumSize: Size.square(size),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.padded,
            )
          : enabled
          ? IconButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: colors.primaryFillLabel,
            )
          : null,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      icon: const Icon(Icons.arrow_forward, size: 20),
    );
    if (light || !enabled) return button;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const CircleBorder(),
        gradient: colors.primaryFillGradient,
        shadows: AppShadows.primaryGlow,
      ),
      child: button,
    );
  }
}
