import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../domain/messaging_feature_flag.dart';
import '../bloc/share_post_cubit.dart';
import '../share_post_error_messages.dart';
import 'pick_check.dart';

/// Key of the optional caption field.
const kShareCaptionFieldKey = ValueKey('share-caption-field');

/// Key of the Send / Retry / Done button.
const kShareSendButtonKey = ValueKey('share-send-button');

/// The caption's length (the message limit).
const kShareCaptionMaxLength = 280;

/// What the picker's trailing slot shows for one person in share mode: an
/// empty or checked circle while choosing, then the result of the send (a
/// spinner, "Sent", or the short reason). The result is in words as well as
/// the glyph, never by colour alone.
class SharePostRowTrailing extends StatelessWidget {
  const SharePostRowTrailing({super.key, required this.recipient});

  /// Null: the person is not chosen.
  final ShareRecipient? recipient;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final row = recipient;
    if (row == null) {
      return const PickCheck(picked: false);
    }
    switch (row.status) {
      case ShareRowStatus.idle:
        return const PickCheck(picked: true);
      case ShareRowStatus.sending:
        return const AppSpinner();
      case ShareRowStatus.sent:
        return _Labelled(
          icon: DzIcons.checkCircle,
          label: 'Sent',
          color: context.appColors.accentText,
        );
      case ShareRowStatus.failed:
        return _Labelled(
          icon: DzIcons.warning,
          label: sharePostRowReason(row.error!),
          color: colors.error,
        );
      case ShareRowStatus.skipped:
        return _Labelled(
          icon: DzIcons.minus,
          label: 'Not sent',
          color: colors.onSurfaceVariant,
        );
    }
  }
}

class _Labelled extends StatelessWidget {
  const _Labelled({
    required this.icon,
    required this.label,
    required this.color,
  });

  final DzIconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DzIcon(icon, size: AppIconSize.md, color: color),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
        ),
      ],
    );
  }
}

/// The foot of the share picker: the one line that says what went wrong, the
/// optional caption and the Send button.
///
/// Send becomes "Retry" while some rows failed or were not sent, and "Done"
/// once every row is sent; [onDone] closes the picker.
class SharePostBar extends StatelessWidget {
  const SharePostBar({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<SharePostCubit>();
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: BlocBuilder<SharePostCubit, SharePostState>(
            builder: (context, state) {
              final error = state.lastError;
              final label = state.allSent
                  ? 'Done'
                  : state.started
                  ? 'Retry'
                  : state.recipients.isEmpty
                  ? 'Send'
                  : 'Send (${state.recipients.length})';
              final note = error != null
                  ? sharePostErrorMessage(error, problem: state.lastProblem)
                  : state.limitHit
                  ? 'You can send to up to $kSharePostMaxRecipients people '
                        'at once.'
                  : null;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (note != null)
                    Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Text(
                          note,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: error != null
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          key: kShareCaptionFieldKey,
                          enabled: !state.started,
                          minLines: 1,
                          maxLines: 3,
                          textInputAction: TextInputAction.done,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(
                              kShareCaptionMaxLength,
                            ),
                          ],
                          onChanged: cubit.setCaption,
                          decoration: InputDecoration(
                            hintText: 'Add a caption (optional)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppPillButton(
                        key: kShareSendButtonKey,
                        label: label,
                        busy: state.sending,
                        busySemanticsLabel: 'Sending',
                        onPressed: state.allSent
                            ? onDone
                            : state.canSend
                            ? cubit.send
                            : null,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
