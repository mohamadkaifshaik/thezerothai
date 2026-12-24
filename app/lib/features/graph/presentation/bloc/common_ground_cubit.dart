import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../data/graph_repository.dart';

/// What the viewer shares with the people of a list, by user id. It fills in
/// after the rows, and only those with something to say are in it.
class CommonGroundCubit extends Cubit<Map<String, graph.CommonGround>> {
  CommonGroundCubit(this._repository, {this.hosting = false}) : super(const {});

  final GraphRepository _repository;

  /// Also asks for the plan each of them hosts next.
  final bool hosting;

  /// The most the server takes in one call.
  static const int _batch = 50;

  final _asked = <String>{};

  /// Asks about those of [userIds] not asked about before. The line is an
  /// extra: a failure leaves the rows as they are.
  Future<void> look(Iterable<String> userIds) async {
    final fresh = [
      for (final id in userIds)
        if (id.isNotEmpty && _asked.add(id)) id,
    ];
    for (var from = 0; from < fresh.length; from += _batch) {
      final ids = fresh.skip(from).take(_batch).toList();
      try {
        final people = await _repository.commonGround(ids, hosting: hosting);
        if (isClosed) return;
        if (people.isEmpty) continue;
        emit({...state, for (final person in people) person.userId: person});
      } on AppException {
        // Left out.
      }
    }
  }
}
