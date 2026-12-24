import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/graph_repository.dart';
import '../bloc/common_ground_cubit.dart';
import '../graph_feature_flags.dart';
import 'common_ground_line.dart';

/// The one line on what the viewer shares with one person ("In Quiet Readers
/// with you"), read once. Nothing while it is read, when there is nothing to
/// say, and with `graph` off.
class SharedWithLine extends StatefulWidget {
  const SharedWithLine({
    super.key,
    required this.userId,
    this.style,
    this.textAlign,
  });

  final String userId;

  /// The default is the muted small body.
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  State<SharedWithLine> createState() => _SharedWithLineState();
}

class _SharedWithLineState extends State<SharedWithLine> {
  CommonGroundCubit? _common;

  @override
  void initState() {
    super.initState();
    _common = commonGroundOf(context);
    unawaited(_common?.look([widget.userId]));
  }

  @override
  void didUpdateWidget(SharedWithLine old) {
    super.didUpdateWidget(old);
    unawaited(_common?.look([widget.userId]));
  }

  @override
  void dispose() {
    unawaited(_common?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CommonGroundLine(
    cubit: _common,
    userId: widget.userId,
    builder: (context, line) => line == null
        ? const SizedBox.shrink()
        : Text(
            line,
            textAlign: widget.textAlign,
            style:
                widget.style ??
                Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
  );
}

/// What says what the viewer shares with people, for a page that owns it; null
/// with `graph` off.
CommonGroundCubit? commonGroundOf(
  BuildContext context, {
  bool hosting = false,
}) {
  final repository = context.read<GraphRepository?>();
  return repository != null && graphEnabledSnapshot(context)
      ? CommonGroundCubit(repository, hosting: hosting)
      : null;
}
