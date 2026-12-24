import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../domain/common_ground_line.dart';
import '../bloc/common_ground_cubit.dart';

/// Builds a row with the one line [cubit] has about [userId], or null while
/// it has none.
class CommonGroundLine extends StatelessWidget {
  const CommonGroundLine({
    super.key,
    required this.cubit,
    required this.userId,
    required this.builder,
  });

  final CommonGroundCubit? cubit;
  final String userId;
  final Widget Function(BuildContext context, String? line) builder;

  @override
  Widget build(BuildContext context) {
    final cubit = this.cubit;
    if (cubit == null) return builder(context, null);
    return BlocSelector<
      CommonGroundCubit,
      Map<String, graph.CommonGround>,
      graph.CommonGround?
    >(
      bloc: cubit,
      selector: (people) => people[userId],
      builder: (context, ground) => builder(
        context,
        ground == null
            ? null
            : commonGroundLine(
                ground,
                now: DateTime.now(),
                hostingFirst: cubit.hosting,
              ),
      ),
    );
  }
}
