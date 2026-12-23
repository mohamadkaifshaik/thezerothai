import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../posts/domain/post_text_rules.dart';
import '../../../posts/presentation/composer/composer_screen.dart'
    show kComposerInputCap;
import '../../../posts/presentation/drafts/draft_problem_hint.dart';
import '../../domain/message_text_rules.dart';
import '../thread/chat_photo_sender.dart' show ChatFileCopy;
import '../thread/voice_composer.dart';
import 'voice_message.dart' show maybeVoicePlayer;

/// The counter shows from this many code points left (and for any draft with
/// a problem, so 281 reads -1 in red).
const kMessageCounterThreshold = 20;

/// The line under a message field: the characters left (near or over the
/// limit, or for a problem), and what else keeps the text from being sent.
/// Nothing when there is nothing to say. Shared by the composers and the edit
/// dialog.
class MessageDraftHint extends StatelessWidget {
  const MessageDraftHint({
    super.key,
    required this.draft,
    this.padding = EdgeInsets.zero,
  });

  final PostDraft draft;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Over the encrypted size cap with characters left (Hindi takes three
    // bytes each): the counter would read as room to spare.
    if (messageOverSizeCap(draft)) {
      return Padding(
        padding: padding,
        child: SizedBox(
          width: double.infinity,
          child: Text(
            kMessageTooLong,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      );
    }
    if (draft.remaining > kMessageCounterThreshold &&
        draft.problem != PostDraftProblem.forbiddenCharacter &&
        draft.problem != PostDraftProblem.tooManyLines) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: padding,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          DraftProblemHint(
            problem: draft.problem,
            noun: 'Messages',
            maxLines: draft.maxLines,
          ),
          CharacterCounter(remaining: draft.remaining),
        ],
      ),
    );
  }
}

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

/// The up arrow in an empty composer below it: [editLast] starts an edit of the
/// person's newest message that can still be edited, and answers whether there
/// was one.
class EditLastScope extends InheritedWidget {
  const EditLastScope({
    super.key,
    required this.editLast,
    required super.child,
  });

  final bool Function() editLast;

  static bool Function()? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<EditLastScope>()?.editLast;

  @override
  bool updateShouldNotify(EditLastScope oldWidget) => false;
}

/// The message field and Send button under every conversation, one-to-one
/// and group alike: the white pill, the round Send button, the counter and
/// problem hint near the limit, and the keyboard rules.
///
/// - Enter sends and Shift+Enter adds a line on the web and desktop
///   ([messageEnterSends]); Ctrl+Enter or Cmd+Enter sends everywhere; an
///   Enter that confirms an IME composition is left alone. Escape is
///   [onEscape]. The up arrow in an empty field is [EditLastScope].
/// - [onSubmit] null turns Send (and the Enter shortcut) off.
/// - [header] goes above the field (error and notice lines).
///
/// The callers own the state: `MessageComposer` over the outbox's
/// `MessageComposerCubit`, the group thread over its own controller.
class MessageInputBar extends StatefulWidget {
  const MessageInputBar({
    super.key,
    required this.controller,
    required this.draft,
    required this.onChanged,
    required this.onSubmit,
    this.hintText = 'Message',
    this.enabled = true,
    this.busy = false,
    this.sendTooltip,
    this.sendIcon,
    this.header = const [],
    this.focusNode,
    this.onEscape,
    this.onAttach,
    this.attachBusy = false,
    this.attachPhotosOnly = true,
    this.voice,
    this.onSendVoice,
  });

  /// Key of the photo button.
  static const attachKey = ValueKey('message-attach');

  /// Key of the text field.
  static const fieldKey = ValueKey('message-field');

  /// Key of the Send button.
  static const sendKey = ValueKey('message-send');

  final TextEditingController controller;

  /// The reading of the field's text ([analyzePostDraft]): the counter and
  /// the problem hint.
  final PostDraft draft;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmit;
  final String hintText;

  /// False: the field is read-only (an encrypted group that cannot send yet).
  final bool enabled;

  /// A send is on its way: Send shows progress.
  final bool busy;

  /// The Send button's label and icon; default "Send message" and an arrow
  /// (a group's edit says "Save edit" with a tick).
  final String? sendTooltip;
  final IconData? sendIcon;
  final List<Widget> header;

  /// The field's focus, when the caller moves it (a reply focuses the
  /// field); else the bar's own.
  final FocusNode? focusNode;

  /// Escape in the field leaves what the composer is in (a reply, an edit);
  /// null leaves the key to the page.
  final VoidCallback? onEscape;

  /// Adds a photo or a file (an encrypted chat with them on); null hides the
  /// button.
  final VoidCallback? onAttach;

  /// A photo is being prepared and uploaded: the button shows progress.
  final bool attachBusy;

  /// [onAttach] knows photos only: the button says so.
  final bool attachPhotosOnly;

  /// The voice message being recorded here; null hides the microphone, which
  /// takes the Send button's place while the field is empty.
  final VoiceComposer? voice;

  /// Sends what [voice] recorded.
  final VoidCallback? onSendVoice;

  /// Key of the microphone.
  static const recordKey = ValueKey('message-record');

  @override
  State<MessageInputBar> createState() => _MessageInputBarState();
}

class _MessageInputBarState extends State<MessageInputBar> {
  final _ownFocus = FocusNode(debugLabel: 'message composer');

  FocusNode get _focus => widget.focusNode ?? _ownFocus;

  @override
  void dispose() {
    _ownFocus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final escape = widget.onEscape;
    if (key == LogicalKeyboardKey.escape && escape != null) {
      final composing = widget.controller.value.composing;
      if (composing.isValid && !composing.isCollapsed) {
        return KeyEventResult.ignored; // The IME's own.
      }
      if (event is KeyDownEvent) escape();
      return KeyEventResult.handled;
    }
    final keyboard = HardwareKeyboard.instance;
    if (key == LogicalKeyboardKey.arrowUp &&
        event is KeyDownEvent &&
        widget.controller.text.isEmpty &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed) {
      return EditLastScope.of(context)?.call() ?? false
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    // Ctrl+Enter (Windows, Linux) or Cmd+Enter (macOS) sends on every
    // platform, whatever plain Enter does there; with Send off it sends
    // nothing.
    if ((keyboard.isControlPressed || keyboard.isMetaPressed) &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed) {
      if (event is KeyDownEvent) widget.onSubmit?.call();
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
    final composing = widget.controller.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) widget.onSubmit?.call();
    // Swallow the repeat and the key-up too, so no line is added.
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final voice = widget.voice;
    // The microphone also comes and goes with the field's text.
    return ListenableBuilder(
      listenable: Listenable.merge([voice, widget.controller]),
      builder: (context, _) => _bar(context, voice),
    );
  }

  Widget _bar(BuildContext context, VoiceComposer? voice) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final draft = widget.draft;
    final recorder = voice == null ? null : maybeVoiceRecorder(context);
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final height = wide ? AppMessagesLayout.composerWide : 44.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (voice?.error case final error?)
            MessageInputErrorLine(text: error),
          ...widget.header,
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 10, 14),
            child: voice != null && voice.stage != VoiceStage.idle
                ? VoiceRecordingBar(
                    voice: voice,
                    sendButton: _SendButton(
                      size: height,
                      icon: Icons.arrow_forward,
                      tooltip: VoiceRecordCopy.send,
                      busy: voice.stage == VoiceStage.starting,
                      onPressed: voice.stage == VoiceStage.starting
                          ? null
                          : widget.onSendVoice,
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (widget.onAttach != null || widget.attachBusy) ...[
                        SizedBox.square(
                          dimension: height,
                          child: IconButton(
                            key: MessageInputBar.attachKey,
                            tooltip: widget.attachPhotosOnly
                                ? 'Send a photo'
                                : 'Send photos, a video or a file',
                            onPressed: widget.attachBusy
                                ? null
                                : widget.onAttach,
                            icon: widget.attachBusy
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    widget.attachPhotosOnly
                                        ? Icons.photo_outlined
                                        : Icons.add,
                                    size: 22,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: _Pill(
                          minHeight: height,
                          child: Focus(
                            onKeyEvent: _onKey,
                            skipTraversal: true,
                            canRequestFocus: false,
                            child: TextField(
                              key: MessageInputBar.fieldKey,
                              controller: widget.controller,
                              focusNode: _focus,
                              enabled: widget.enabled,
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
                                fontSize: AppFontSize.body,
                              ),
                              decoration: InputDecoration(
                                hintText: widget.hintText,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                hintStyle: theme.textTheme.bodyLarge?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontSize: AppFontSize.body,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                              ),
                              onChanged: widget.onChanged,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (voice != null &&
                          recorder != null &&
                          !widget.busy &&
                          widget.sendIcon == null &&
                          widget.enabled &&
                          widget.controller.text.trim().isEmpty)
                        IconButton(
                          key: MessageInputBar.recordKey,
                          tooltip: VoiceRecordCopy.record,
                          constraints: BoxConstraints.tightFor(
                            width: height,
                            height: height,
                          ),
                          onPressed: () => unawaited(
                            voice.start(recorder, maybeVoicePlayer(context)),
                          ),
                          icon: const Icon(Icons.mic_none, size: 24),
                        )
                      else
                        _SendButton(
                          size: height,
                          icon: widget.sendIcon ?? Icons.arrow_forward,
                          tooltip: widget.sendTooltip ?? 'Send message',
                          busy: widget.busy,
                          onPressed: widget.busy ? null : widget.onSubmit,
                        ),
                    ],
                  ),
          ),
          MessageDraftHint(
            draft: draft,
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.md,
              end: AppSpacing.md,
              bottom: AppSpacing.sm,
            ),
          ),
        ],
      ),
    );
  }
}

/// Above the field while a video is made ready: what takes so long, and a way
/// out.
class PreparingVideoLine extends StatelessWidget {
  const PreparingVideoLine({super.key, required this.onCancel});

  final VoidCallback onCancel;

  static const cancelKey = ValueKey('preparing-video-cancel');

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              ChatFileCopy.preparing,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        AppPillButton(
          key: cancelKey,
          label: 'Cancel',
          variant: AppButtonVariant.text,
          onPressed: onCancel,
        ),
      ],
    ),
  );
}

/// A line above the field in the error colour, announced when it appears.
class MessageInputErrorLine extends StatelessWidget {
  const MessageInputErrorLine({
    super.key,
    required this.text,
    this.announced = true,
  });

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
  const _SendButton({
    required this.size,
    required this.icon,
    required this.tooltip,
    required this.busy,
    required this.onPressed,
  });

  final double size;
  final IconData icon;
  final String tooltip;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final enabled = onPressed != null;
    final light = Theme.of(context).brightness == Brightness.light;
    final button = IconButton.filled(
      key: MessageInputBar.sendKey,
      tooltip: tooltip,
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
      icon: busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, size: 20),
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
