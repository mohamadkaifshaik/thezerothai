import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// A full page that says one thing and what can be done about it: a drawing,
/// a title, a sentence and one or two [actions].
///
/// On a phone the actions are pinned at the bottom, in reach of a thumb; on a
/// wider or a very low window they follow the words in one centred column. The
/// words scroll when they do not fit, and are announced when they change.
class AppNoticePage extends StatelessWidget {
  const AppNoticePage({
    super.key,
    required this.art,
    required this.title,
    required this.message,
    required this.actions,
  });

  final Widget art;
  final String title;
  final String message;

  /// The main action first. Each fills the width.
  final List<Widget> actions;

  static const double _textWidth = 420;
  static const double _buttonWidth = 320;
  static const double _pinnedMinHeight = 480;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final pinned =
        size.width < AppBreakpoints.mobile && size.height >= _pinnedMinHeight;
    final words = Semantics(
      liveRegion: true,
      container: true,
      explicitChildNodes: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          art,
          const SizedBox(height: AppSpacing.xl),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppTextStyles.dzEntryTitle(context)
                  .copyWith(fontSize: 28, height: 33 / 28),
            ),
          ),
          const SizedBox(height: AppSpacing.smd),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.dzLead(theme),
          ),
        ],
      ),
    );
    final buttons = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: actions,
    );
    Widget centred(Widget child) => Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _textWidth),
          child: child,
        ),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: pinned
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: centred(words)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      AppSpacing.sm,
                      20,
                      AppSpacing.lg,
                    ),
                    child: buttons,
                  ),
                ],
              )
            : centred(
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    words,
                    const SizedBox(height: 28),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: _buttonWidth),
                      child: buttons,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
