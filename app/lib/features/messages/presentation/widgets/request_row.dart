import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../graph/presentation/bloc/common_ground_cubit.dart';
import '../../../graph/presentation/widgets/common_ground_line.dart';
import 'conversation_row.dart';

/// Over the requests: a read request tells its sender nothing before Accept.
const kRequestsUnseenText =
    "They can't see that you've read a request until you accept.";

/// A message request in the list: the chat's row with what you share with the
/// person and, where no chat stands beside the list, Delete and Accept.
class RequestRow extends StatefulWidget {
  const RequestRow({
    super.key,
    required this.row,
    required this.commonGround,
    this.onAccept,
    this.onDelete,
  });

  /// The chat's row, given the line on what you share.
  final ConversationRow Function(String? note) row;
  final CommonGroundCubit? commonGround;

  /// Null shows no such button.
  final Future<void> Function()? onAccept;
  final Future<void> Function()? onDelete;

  @override
  State<RequestRow> createState() => _RequestRowState();
}

class _RequestRowState extends State<RequestRow> {
  /// The answer on its way: both buttons wait for it.
  bool _busy = false;

  VoidCallback? _once(Future<void> Function() answer) => _busy
      ? null
      : () async {
          setState(() => _busy = true);
          await answer();
          if (mounted) setState(() => _busy = false);
        };

  @override
  Widget build(BuildContext context) => CommonGroundLine(
    cubit: widget.commonGround,
    userId: widget.row(null).conversation.peer.userId,
    builder: (context, line) {
      final row = widget.row(line);
      final accept = widget.onAccept;
      final delete = widget.onDelete;
      if (accept == null && delete == null) return row;
      final gutter = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
          ? AppMessagesLayout.phoneGutter
          : AppMessagesLayout.wideGutter;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row,
          Padding(
            padding: EdgeInsetsDirectional.only(
              start:
                  gutter + AppMessagesLayout.avatar + AppMessagesLayout.rowGap,
              end: gutter,
              bottom: AppSpacing.sm,
            ),
            child: Wrap(
              spacing: AppSpacing.sm,
              children: [
                if (delete != null)
                  AppPillButton(
                    label: 'Delete',
                    compact: true,
                    variant: AppButtonVariant.outline,
                    onPressed: _once(delete),
                  ),
                if (accept != null)
                  AppPillButton(
                    label: 'Accept',
                    compact: true,
                    variant: AppButtonVariant.navy,
                    onPressed: _once(accept),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}
