part of 'message_bubble.dart';

/// Keeps the bubble a single spoken node. The parent supplies the available
/// message actions and this layer adds only links the viewer may open.
/// [parts]: what is inside can be reached on its own as well, after the bubble.
Widget _messageSemantics({
  required String text,
  required bool linksEnabled,
  required void Function(Uri) onOpenLink,
  required String label,
  required bool? button,
  required VoidCallback? retry,
  required Map<CustomSemanticsAction, VoidCallback> actions,
  bool parts = false,
  required Widget child,
}) {
  final links = !linksEnabled
      ? const <PostSpan>[]
      : [
          for (final s in parsePostText(text, const []))
            if (s.kind == PostSpanKind.link && s.url != null) s,
        ];

  return Semantics(
    label: label,
    container: true,
    excludeSemantics: !parts,
    explicitChildNodes: parts,
    button: button,
    onTap: retry,
    customSemanticsActions: links.isEmpty && actions.isEmpty
        ? null
        : {
            ...actions,
            for (final link in links)
              CustomSemanticsAction(label: 'Open link ${link.url!.host}'): () =>
                  onOpenLink(link.url!),
          },
    child: child,
  );
}

/// Past this many characters a message body shows its start and "Read more"
/// (longer encrypted messages, audit PR 3.5): a 4,000-character message does
/// not fill the screen, and its full layout runs only when asked for.
const kMessageCollapseAt = 900;

/// How much of a collapsed body shows.
const kMessageCollapsedChars = 700;

const kMessageReadMore = 'Read more';

/// [text] cut to about [kMessageCollapsedChars] characters at a space (a
/// whole word), or null when it is short enough to show whole.
String? collapsedMessageText(String text) {
  final runes = text.runes.toList();
  if (runes.length <= kMessageCollapseAt) return null;
  var end = kMessageCollapsedChars;
  // Back to the last space within the final 80 characters, else a hard cut.
  for (var i = end; i > end - 80; i--) {
    if (runes[i] == 0x20 || runes[i] == 0x0A) {
      end = i;
      break;
    }
  }
  return String.fromCharCodes(runes.sublist(0, end)).trimRight();
}

/// A message body: [parsePostText] spans where only links are tappable (the
/// recognizers are owned and disposed here); mentions and hashtags are
/// plain text. A long body is collapsed behind "Read more".
class MessageText extends StatefulWidget {
  const MessageText({
    super.key,
    required this.text,
    required this.style,
    required this.linkColor,
    required this.onOpenLink,
    this.linksEnabled = true,
  });

  final String text;
  final TextStyle? style;
  final Color linkColor;
  final void Function(Uri uri) onOpenLink;

  /// False = every link renders as plain text (no style, no tap).
  final bool linksEnabled;

  /// Key of the "Read more" control.
  static const readMoreKey = ValueKey('message-read-more');

  @override
  State<MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<MessageText> {
  late List<PostSpan> _spans;
  String? _collapsed;
  bool _expanded = false;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _parse();
  }

  void _parse() {
    _collapsed = _expanded ? null : collapsedMessageText(widget.text);
    _spans = parsePostText(_collapsed ?? widget.text, const []);
  }

  @override
  void didUpdateWidget(MessageText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _expanded = false;
      _parse();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final children = <InlineSpan>[
      for (final span in _spans)
        if (widget.linksEnabled &&
            span.kind == PostSpanKind.link &&
            span.url != null)
          TextSpan(
            text: span.text,
            style: TextStyle(
              color: widget.linkColor,
              decoration: TextDecoration.underline,
              decorationColor: widget.linkColor,
            ),
            recognizer: _tap(span.url!),
          )
        else
          TextSpan(text: span.text),
    ];
    final body = Text.rich(TextSpan(style: widget.style, children: children));
    if (_collapsed == null) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            style: widget.style,
            children: [
              ...children,
              const TextSpan(text: '…'),
            ],
          ),
        ),
        AppInkWell(
          focusOutset: AppFocusEdge.aroundText,
          key: MessageText.readMoreKey,
          onTap: () => setState(() {
            _expanded = true;
            _parse();
          }),
          child: ConstrainedBox(
            // A 44dp touch target around the short label.
            constraints: const BoxConstraints(minHeight: 44),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: 1,
              child: Text(
                kMessageReadMore,
                style: widget.style?.copyWith(
                  color: widget.linkColor,
                  fontWeight: AppTypeTokens.weightLabel,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  TapGestureRecognizer _tap(Uri url) {
    final recognizer = TapGestureRecognizer()
      ..onTap = () => widget.onOpenLink(url);
    _recognizers.add(recognizer);
    return recognizer;
  }
}
