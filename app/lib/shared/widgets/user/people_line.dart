import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/states/app_tap_area.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../format/view_count.dart';
import '../primitives/buttons/app_ink_well.dart';
import 'user_facepile.dart';

/// The newest faces and "18 people, 240 followers, public" under the name of
/// a List or a community: one button that opens the people.
class PeopleLine extends StatelessWidget {
  const PeopleLine({
    super.key,
    required this.faces,
    required this.counts,
    required this.audience,
    required this.hint,
    required this.onTap,
  });

  final List<graph.UserListItem> faces;

  /// Each number with its noun, one and many: `(18, 'person', 'people')`.
  final List<(int, String, String)> counts;

  /// Who sees it: "public" or "private".
  final String audience;

  /// Spoken: what the button opens.
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strong = TextStyle(
      color: theme.colorScheme.onSurface,
      fontWeight: AppTypeTokens.weightUi,
    );
    final facts = [
      for (final (n, one, many) in counts)
        (formatCompactCount(n), ' ${n == 1 ? one : many}'),
    ];
    return AppTapArea(
      child: Semantics(
        button: true,
        label: [for (final (n, noun) in facts) '$n$noun', audience].join(', '),
        hint: hint,
        excludeSemantics: true,
        onTap: onTap,
        child: AppInkWell(
          focusOutset: AppFocusEdge.aroundText,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              children: [
                if (faces.isNotEmpty) ...[
                  UserFacepile(people: faces),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        for (final (n, noun) in facts) ...[
                          TextSpan(text: n, style: strong),
                          TextSpan(text: '$noun, '),
                        ],
                        TextSpan(text: audience),
                      ],
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
