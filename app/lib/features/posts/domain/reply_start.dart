/// How the reply composer opens (`/compose/reply/:id?start=<name>`), from the
/// photo viewer's "Post your reply" bar: the field focused with the keyboard
/// up ([text]), the photo picker started ([photo]), the GIF picker started
/// ([gif]), or the emoji entry ([emoji]).
///
/// [emoji] opens the phone reply page with the app's emoji panel in place of
/// the keyboard (the photo editor's picker). The tablet and desktop dialogs
/// have no panel: there it focuses the field, the same as [text].
enum ReplyStart {
  text,
  photo,
  gif,
  emoji;

  /// The query value, or null for [text] (the default: no query).
  String? get query => this == ReplyStart.text ? null : name;

  /// The start named by a route's `start` query; anything else is [text].
  static ReplyStart parse(String? value) => ReplyStart.values.firstWhere(
    (s) => s.name == value,
    orElse: () => ReplyStart.text,
  );
}
