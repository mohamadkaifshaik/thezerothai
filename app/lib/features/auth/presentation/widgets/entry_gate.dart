import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'entry_page.dart';

/// A page that stands between signing in and the app, and says why: a sign, a
/// title, a sentence, what belongs to it ([children]) and the [actions], the
/// main one first.
class EntryGate extends StatelessWidget {
  const EntryGate({
    super.key,
    this.icon,
    required this.title,
    required this.message,
    required this.actions,
    this.children = const [],
    this.bottom,
    this.tint,
  });

  final Widget? icon;
  final String title;
  final String message;
  final List<Widget> children;
  final List<Widget> actions;

  /// Lesser ways out, at the foot of a phone.
  final Widget? bottom;

  /// Behind [icon]; the app's mint when null.
  final Color? tint;

  @override
  Widget build(BuildContext context) => EntryPage(
    title: title,
    announce: true,
    bottom: bottom,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (icon case final icon?) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ExcludeSemantics(
              child: Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tint ?? context.appColors.tealTint,
                  shape: BoxShape.circle,
                ),
                child: icon,
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],
        Text(message, style: AppTextStyles.dzLead(Theme.of(context))),
        for (final child in children) ...[const SizedBox(height: 10), child],
        const SizedBox(height: 20),
        for (final (i, action) in actions.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          action,
        ],
      ],
    ),
  );
}
