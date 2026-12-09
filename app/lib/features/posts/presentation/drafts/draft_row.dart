import 'package:material_ui/material_ui.dart';

import '../../../../shared/format/relative_time.dart';
import '../../domain/composer_draft.dart';
import '../shared/unsent_post_layout.dart';

/// A device-local draft preview. In Edit mode the whole card selects the draft.
class DraftRow extends StatelessWidget {
  const DraftRow({
    super.key,
    required this.draft,
    required this.now,
    required this.onTap,
    this.editing = false,
    this.selected = false,
  });

  final ComposerDraft draft;
  final DateTime now;
  final VoidCallback onTap;
  final bool editing;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final text = draft.text.trim();
    final shown = text.isEmpty ? 'No text' : text;
    final age = now.difference(draft.updatedAt);
    final fullAge = formatRelativeTimeSpoken(draft.updatedAt, now);
    final edited = age.inDays >= 7
        ? 'Edited on $fullAge'
        : 'Edited ${_displayAge(age, fullAge)}';
    final hasPoll = draft.poll != null;
    return UnsentCard(
      selected: editing ? selected : null,
      onTap: onTap,
      semanticLabel: [
        shown,
        if (hasPoll) 'Poll',
        age.inDays >= 7 ? 'Edited on $fullAge' : 'Edited $fullAge',
      ].join('. '),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UnsentPreview(shown),
          const SizedBox(height: 8),
          Text(
            hasPoll ? '$edited · Poll' : edited,
            style: unsentMetadataStyle(context),
          ),
        ],
      ),
    );
  }

  String _displayAge(Duration age, String fullAge) {
    if (age.inDays == 1) return 'yesterday';
    if (age.inDays >= 2 || age.inMinutes < 1) return fullAge;
    return '${formatRelativeTime(draft.updatedAt, now)} ago';
  }
}
