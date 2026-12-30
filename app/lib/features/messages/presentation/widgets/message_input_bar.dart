import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../posts/presentation/composer/composer_panel.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/speech/spoken_text.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../../shared/widgets/speech/dictation_button.dart';
import '../../../posts/domain/post_text_rules.dart';
import '../../../posts/presentation/composer/composer_screen.dart'
    show kComposerInputCap;
import '../../../posts/presentation/drafts/draft_problem_hint.dart';
import '../../domain/chat_images.dart' show ChatScope;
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
/// and group alike: the pill with its emoji button, the round Send button, the counter and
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
    this.voiceChat,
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
  final DzIconData? sendIcon;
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

  /// The chat [voice] records in, whose language its text is in; null: what is
  /// recorded cannot become text.
  final ChatScope? voiceChat;

  /// Sends what [voice] recorded.
  final VoidCallback? onSendVoice;

  /// Key of the button that opens the emoji.
  static const emojiKey = ValueKey('message-emoji');

  /// Key of the microphone.
  static const recordKey = ValueKey('message-record');

  @override
  State<MessageInputBar> createState() => _MessageInputBarState();
}

class _MessageInputBarState extends State<MessageInputBar>
    with ComposerPanelHost {
  final _ownFocus = FocusNode(debugLabel: 'message composer');

  FocusNode get _focus => widget.focusNode ?? _ownFocus;

  @override
  TextEditingController get words => widget.controller;
  @override
  FocusNode get wordsFocus => _focus;
  @override
  void wordsChanged(String text) => widget.onChanged(text);

  @override
  void initState() {
    super.initState();
    initPanel();
  }

  @override
  void dispose() {
    _ownFocus.dispose();
    super.dispose();
  }

  /// Text that was spoken goes where the cursor is, to be read before it is
  /// sent.
  void _spoken(String text) {
    if (!mounted) return;
    words.value = withSpoken(words.value, text);
    wordsChanged(words.text);
    // The field is back after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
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
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    const height = AppMessagesLayout.composerField;
    final accent = context.appColors.accentText;
    final showEmoji = panel == ComposerPanel.emoji && widget.enabled;
    return ColoredBox(
      color: colors.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (voice?.error case final error?)
            MessageInputErrorLine(text: error),
          ...widget.header,
          Padding(
            padding: phone
                ? const EdgeInsets.fromLTRB(
                    AppSpacing.sm,
                    10,
                    AppSpacing.sm,
                    14,
                  )
                : const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    10,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
            child: voice != null && voice.stage != VoiceStage.idle
                ? VoiceRecordingBar(
                    voice: voice,
                    chat: widget.voiceChat,
                    onText: _spoken,
                    sendButton: _SendButton(
                      icon: DzIcons.arrowRight,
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
                          child: AppIconButton(
                            key: MessageInputBar.attachKey,
                            icon: DzIcons.plus,
                            glyphSize: 24,
                            color: accent,
                            tooltip: widget.attachPhotosOnly
                                ? 'Send a photo'
                                : 'Send photos, a video or a file',
                            busy: widget.attachBusy,
                            onPressed: widget.attachBusy
                                ? null
                                : widget.onAttach,
                          ),
                        ),
                        const SizedBox(width: _gap),
                      ],
                      Expanded(
                        child: _Pill(
                          minHeight: height,
                          end: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DictationButton(
                                controller: widget.controller,
                                onChanged: wordsChanged,
                                enabled: widget.enabled,
                                onStart: () => unawaited(
                                  maybeVoicePlayer(context)?.stop(),
                                ),
                                // The microphone beside it records a message.
                                icon: DzIcons.text,
                                builder:
                                    ({
                                      required icon,
                                      required tooltip,
                                      required on,
                                      required onPressed,
                                    }) => AppIconButton(
                                      icon: icon,
                                      tooltip: tooltip,
                                      dimension: 38,
                                      color: on
                                          ? colors.surface
                                          : colors.onSurfaceVariant,
                                      background: on ? accent : null,
                                      onPressed: onPressed,
                                    ),
                              ),
                              AppIconButton(
                                key: MessageInputBar.emojiKey,
                                icon: showEmoji
                                    ? DzIcons.keyboard
                                    : DzIcons.smile,
                                tooltip: showEmoji
                                    ? 'Show keyboard'
                                    : 'Add emoji',
                                dimension: 38,
                                color: colors.onSurfaceVariant,
                                onPressed: widget.enabled
                                    ? () => togglePanel(ComposerPanel.emoji)
                                    : null,
                              ),
                            ],
                          ),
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
                      const SizedBox(width: _gap),
                      if (voice != null &&
                          recorder != null &&
                          !widget.busy &&
                          widget.sendIcon == null &&
                          widget.enabled &&
                          widget.controller.text.trim().isEmpty)
                        SizedBox.square(
                          dimension: height,
                          child: AppIconButton(
                            key: MessageInputBar.recordKey,
                            icon: DzIcons.mic,
                            glyphSize: 23,
                            color: accent,
                            tooltip: VoiceRecordCopy.record,
                            onPressed: () => unawaited(
                              voice.start(recorder, maybeVoicePlayer(context)),
                            ),
                          ),
                        )
                      else
                        _SendButton(
                          icon: widget.sendIcon ?? DzIcons.arrowRight,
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
          if (showEmoji)
            // Back closes the emoji first, as it would the keyboard.
            PopScope(
              canPop: false,
              onPopInvokedWithResult: (_, _) => closePanel(),
              child: emojiPanel(),
            ),
        ],
      ),
    );
  }

  /// Between the field and the buttons beside it.
  static const double _gap = 6;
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

/// The field's pill, [minHeight] tall and growing with a longer message, with
/// [end] at its end.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.minHeight,
    required this.end,
    required this.child,
  });

  final double minHeight;
  final Widget end;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: minHeight),
    padding: const EdgeInsetsDirectional.only(start: 18, end: 6),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(minHeight / 2),
    ),
    child: Row(
      children: [
        Expanded(child: child),
        end,
      ],
    ),
  );
}

/// The circular Send action and its enabled and disabled colors.
class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.icon,
    required this.tooltip,
    required this.busy,
    required this.onPressed,
  });

  final DzIconData icon;
  final String tooltip;
  final bool busy;
  final VoidCallback? onPressed;

  static const double _size = AppMessagesLayout.composerField;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return AppTapArea(
      child: IconButton(
        key: MessageInputBar.sendKey,
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: colors.primaryFill,
          foregroundColor: colors.primaryFillLabel,
          disabledBackgroundColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHigh,
          disabledForegroundColor: colors.disabledPillLabel,
          minimumSize: const Size.square(_size),
          fixedSize: const Size.square(_size),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
        ),
        icon: busy ? const AppSpinner() : DzIcon(icon, size: 21),
      ),
    );
  }
}
