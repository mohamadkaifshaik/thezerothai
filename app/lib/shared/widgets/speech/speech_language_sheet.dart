import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/speech/named_language.dart';
import '../../../core/speech/speech_languages.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/translation/translation_languages.dart';
import '../primitives/inputs/app_search_box.dart';
import '../primitives/layout/app_list_row.dart';
import '../primitives/overlays/app_sheet.dart';
import 'speech_copy.dart';

/// Asks for one of the languages that can be written: those in [first], then
/// all the others. Null when it is closed without an answer.
Future<SpeechLanguage?> showSpeechLanguageSheet(
  BuildContext context, {
  List<SpeechLanguage> first = const [],
  SpeechLanguage? selected,
}) => showAppSheet<SpeechLanguage>(
  context: context,
  semanticLabel: SpeechCopy.languages,
  tabletScrollable: false,
  builder: (_) => _Languages(
    languages: {...first, ...kSpeechLanguages}.toList(),
    selected: selected,
  ),
);

/// Asks for one of the languages that text can be translated into: the
/// [selected] one, then all the others.
Future<TranslationLanguage?> showTranslationLanguageSheet(
  BuildContext context, {
  required TranslationLanguage selected,
}) => showAppSheet<TranslationLanguage>(
  context: context,
  semanticLabel: SpeechCopy.languages,
  tabletScrollable: false,
  builder: (_) => _Languages(
    languages: {selected, ...kTranslationLanguages}.toList(),
    selected: selected,
  ),
);

class _Languages<T extends NamedLanguage> extends StatefulWidget {
  const _Languages({required this.languages, required this.selected});

  final List<T> languages;
  final T? selected;

  @override
  State<_Languages<T>> createState() => _LanguagesState<T>();
}

class _LanguagesState<T extends NamedLanguage> extends State<_Languages<T>> {
  String _query = '';

  /// By either name: a person looks for "Tamil" or for "தமிழ்".
  bool _matches(T l) {
    final query = _query.trim().toLowerCase();
    return l.name.toLowerCase().contains(query) ||
        l.ownName.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final found = widget.languages.where(_matches).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: AppSearchBox(
              hint: SpeechCopy.findLanguage,
              onChanged: (query) => setState(() => _query = query),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              itemCount: found.length,
              itemBuilder: (context, i) {
                final language = found[i];
                final chosen = language == widget.selected;
                return Semantics(
                  selected: chosen,
                  child: AppListRow(
                    title: language.ownName,
                    subtitle: language.name == language.ownName
                        ? null
                        : language.name,
                    trailing: chosen
                        ? DzIcon(
                            DzIcons.check,
                            size: AppIconSize.md,
                            color: context.appColors.accentText,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(language),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
