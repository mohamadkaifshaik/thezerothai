/// A language as a person finds it in a list.
abstract interface class NamedLanguage {
  /// BCP 47.
  String get code;

  /// In English, like the rest of the app.
  String get name;

  /// As its speakers write it.
  String get ownName;
}
