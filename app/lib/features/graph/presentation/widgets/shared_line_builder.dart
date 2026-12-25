import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/graph_repository.dart';
import '../bloc/common_ground_cubit.dart';
import '../graph_feature_flags.dart';
import 'common_ground_line.dart';

/// Builds with the one line on what the viewer shares with [userId], read when
/// it is shown; null while there is none.
class SharedLineBuilder extends StatefulWidget {
  const SharedLineBuilder({
    super.key,
    required this.userId,
    required this.builder,
  });

  final String userId;
  final Widget Function(BuildContext context, String? line) builder;

  @override
  State<SharedLineBuilder> createState() => _SharedLineBuilderState();
}

class _SharedLineBuilderState extends State<SharedLineBuilder> {
  CommonGroundCubit? _common;

  @override
  void initState() {
    super.initState();
    _common = commonGroundOf(context);
    unawaited(_common?.look([widget.userId]));
  }

  @override
  void didUpdateWidget(SharedLineBuilder old) {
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
    builder: widget.builder,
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
