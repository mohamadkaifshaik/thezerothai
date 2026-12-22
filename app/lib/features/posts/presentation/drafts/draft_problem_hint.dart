import 'package:material_ui/material_ui.dart';

import '../../domain/post_text_rules.dart';
import '../composer/post_limit_hint.dart';

/// Explains why Post is disabled when it is not just "nothing typed yet".
/// Shared by the composer screen and the thread's reply field. Renders an
/// [Expanded], so place it in a `Row`.
class DraftProblemHint extends StatelessWidget {
  const DraftProblemHint({
    super.key,
    required this.problem,
    this.noun = 'Posts',
    this.limit,
    this.maxLines = kMaxPostLines,
  });

  final PostDraftProblem? problem;

  /// The post's length limit. When given, a too-long draft shows
  /// [PostLimitHint] (the Plus upsell or the limit); when null, too long says
  /// nothing here (the counter shows it).
  final int? limit;

  /// What the text is, plural, for the line-limit hint ("Messages" in a
  /// conversation). The rules are the same; only the copy differs.
  final String noun;

  /// The line limit the hint names.
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    if (problem == PostDraftProblem.tooLong && limit != null) {
      return PostLimitHint(problem: problem, limit: limit!);
    }
    final message = switch (problem) {
      PostDraftProblem.tooManyLines =>
        '$noun can have at most $maxLines lines.',
      PostDraftProblem.forbiddenCharacter =>
        'Remove the unsupported characters.',
      _ => null,
    };
    if (message == null) return const SizedBox.shrink();
    return Expanded(
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}
