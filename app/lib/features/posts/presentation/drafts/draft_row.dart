import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/post/pending/pending_post_status_row.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../domain/composer_draft.dart';
import '../shared/unsent_post_layout.dart';
import 'pending_posts_cubit.dart';

/// A draft kept on this device. In Select mode the whole row selects it.
class DraftRow extends StatelessWidget {
  const DraftRow({
    super.key,
    required this.draft,
    required this.now,
    required this.onTap,
    required this.onDelete,
    this.editing = false,
    this.selected = false,
  });

  final ComposerDraft draft;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final bool editing;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final text = draft.text.trim();
    final age = now.difference(draft.updatedAt);
    final fullAge = formatRelativeTimeSpoken(draft.updatedAt, now);
    final on = age.inDays >= 7 ? 'on ' : '';
    final extra = draft.poll != null
        ? ', with a poll'
        : draft.plan != null
        ? ', plan attached'
        : '';
    return UnsentRow(
      text: text.isEmpty ? 'No text' : text,
      icon: DzIcons.compose,
      when: 'Edited $on${_displayAge(age, fullAge)}$extra',
      spokenWhen: 'Edited $on$fullAge$extra',
      selected: editing ? selected : null,
      onTap: onTap,
      menu: UnsentMenu(items: [('Edit', onTap), ('Delete', onDelete)]),
    );
  }

  String _displayAge(Duration age, String fullAge) {
    if (age.inDays == 1) return 'yesterday';
    if (age.inDays >= 2 || age.inMinutes < 1) return fullAge;
    return age.inHours < 1 ? '${age.inMinutes} min ago' : fullAge;
  }
}

/// A post on its way out: one that could not be sent says why in red and
/// offers the way on; one that still waits only says so.
class PendingUnsentRow extends StatelessWidget {
  const PendingUnsentRow({
    super.key,
    required this.post,
    this.onRetry,
    this.onEdit,
    this.onDismiss,
    this.onVerify,
  });

  final PendingPost post;
  final VoidCallback? onRetry;

  /// Null where another composer is under this page.
  final VoidCallback? onEdit;
  final VoidCallback? onDismiss;
  final VoidCallback? onVerify;

  @override
  Widget build(BuildContext context) {
    final failed = post.status == PendingPostStatus.failed;
    final idle = failed || post.status == PendingPostStatus.waiting;
    final picture = post.thumbnails.isEmpty ? null : post.thumbnails.first;
    final (String, VoidCallback)? next = !failed
        ? null
        : post.needsVerify && onVerify != null
        ? ('Verify email', onVerify!)
        : post.canRetry && onRetry != null
        ? ('Retry', onRetry!)
        : onEdit != null
        ? ('Edit', onEdit!)
        : null;
    final menu = [
      if (onEdit case final edit?) ('Edit', edit),
      if (onDismiss case final dismiss?) ('Dismiss', dismiss),
    ];
    return UnsentRow(
      text: PendingPostStatusRow.preview(post),
      icon: failed ? DzIcons.warning : DzIcons.clock,
      when: PendingPostStatusRow.statusText(post),
      failed: failed,
      thumbnail: picture == null ? null : _Picture(picture),
      onTap: idle ? onEdit : null,
      action: next == null
          ? null
          : AppPillButton(
              label: next.$1,
              variant: AppButtonVariant.navy,
              compact: true,
              onPressed: next.$2,
            ),
      menu: idle && menu.isNotEmpty ? UnsentMenu(items: menu) : null,
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture(this.bytes);

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Image.memory(
    bytes,
    fit: BoxFit.cover,
    cacheWidth: UnsentRow.pictureWidth(context),
  );
}
