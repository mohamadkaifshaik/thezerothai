part of 'articles_screen.dart';

/// [url] for "Add link", or [remove] for "Remove link".
class _LinkChoice {
  const _LinkChoice.add(String this.url) : remove = false;
  const _LinkChoice.remove() : url = null, remove = true;

  final String? url;
  final bool remove;
}

/// [value] as an article link: trimmed, and `https://` added when it has no
/// scheme (`example.com/a` -> `https://example.com/a`). Null when it is not
/// an HTTP(S) link even then.
String? normalizeArticleLink(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) return null;
  final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
  if (!articleLinkAllowed(withScheme)) return null;
  // A bare word ("hello") is not a web address.
  final host = Uri.parse(withScheme).host;
  if (!host.contains('.') && host != 'localhost') return null;
  return withScheme;
}

/// The "Add link" dialog. It owns its text controller, so the field is never
/// built with a disposed one while the dialog animates out.
class _LinkDialog extends StatefulWidget {
  const _LinkDialog({this.initial, this.canRemove = false});

  final String? initial;
  final bool canRemove;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _url = TextEditingController(text: widget.initial ?? '');
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _submit() {
    final link = normalizeArticleLink(_url.text);
    if (link == null) {
      setState(
        () => _error = 'Enter a web address, like example.com or https://…',
      );
      return;
    }
    Navigator.pop(context, _LinkChoice.add(link));
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: widget.canRemove ? 'Edit link' : 'Add link',
    body: TextField(
      key: const Key('article-link-url'),
      controller: _url,
      autofocus: true,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(labelText: 'URL', errorText: _error),
    ),
    actions: [
      if (widget.canRemove)
        AppPillButton(
          label: 'Remove link',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.pop(context, const _LinkChoice.remove()),
        ),
      AppPillButton(
        label: 'Cancel',
        variant: AppButtonVariant.outline,
        onPressed: () => Navigator.pop(context),
      ),
      AppPillButton(
        label: widget.canRemove ? 'Update' : 'Insert',
        onPressed: _submit,
      ),
    ],
  );
}
