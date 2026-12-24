import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/common_ground_cubit.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockGraph extends Mock implements GraphRepository {}

void main() {
  late _MockGraph graph;
  late List<List<String>> asked;

  setUp(() {
    graph = _MockGraph();
    asked = [];
    when(() => graph.commonGround(any(), hosting: any(named: 'hosting')))
        .thenAnswer((invocation) async {
          final ids = invocation.positionalArguments.first as List<String>;
          asked.add(ids);
          return [
            for (final id in ids)
              if (id != 'stranger') pb.CommonGround(userId: id),
          ];
        });
  });

  CommonGroundCubit cubitOf() {
    final cubit = CommonGroundCubit(graph);
    addTearDown(cubit.close);
    return cubit;
  }

  test('each person is asked about once, whatever the answer', () async {
    final cubit = cubitOf();
    await cubit.look(['a', 'stranger']);
    expect(cubit.state.keys, ['a']);
    await cubit.look(['a', 'stranger', 'b']);
    expect(asked, [
      ['a', 'stranger'],
      ['b'],
    ]);
    expect(cubit.state.keys, ['a', 'b']);
  });

  test('at most 50 at a time, and nobody without an id', () async {
    await cubitOf().look([for (var i = 0; i < 60; i++) 'u$i', '']);
    expect(asked.map((ids) => ids.length), [50, 10]);
  });

  test('a failure says nothing and is not repeated', () async {
    when(() => graph.commonGround(any(), hosting: any(named: 'hosting')))
        .thenThrow(const NetworkException('offline'));
    final cubit = cubitOf();
    await cubit.look(['a']);
    await cubit.look(['a']);
    expect(cubit.state, isEmpty);
    verify(() => graph.commonGround(['a'], hosting: false)).called(1);
  });
}
