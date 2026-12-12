import 'package:dzeroth/features/beacons/domain/page_merge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('appendUnique keeps order and drops repeated keys', () {
    expect(appendUnique(['a', 'b'], ['b', 'c', 'c'], (s) => s), [
      'a',
      'b',
      'c',
    ]);
    final same = ['a'];
    expect(identical(appendUnique(same, <String>[], (s) => s), same), isTrue);
  });

  test('followEmptyPages stops at a non-empty page or the end', () async {
    final asked = <String>[];
    final pages = {'': ('', 'n1'), 'n1': ('x', 'n2'), 'n2': ('y', '')};
    final got = await followEmptyPages<(String, String)>(
      '',
      (t) async {
        asked.add(t);
        return pages[t]!;
      },
      isEmpty: (p) => p.$1.isEmpty,
      nextToken: (p) => p.$2,
    );
    expect(got, ('x', 'n2'));
    expect(asked, ['', 'n1']);
  });

  test('followEmptyPages is bounded by kMaxEmptyPageHops', () async {
    var calls = 0;
    final got = await followEmptyPages<int>(
      '',
      (_) async => ++calls,
      isEmpty: (_) => true,
      nextToken: (n) => 't$n',
    );
    expect(calls, kMaxEmptyPageHops + 1);
    expect(got, kMaxEmptyPageHops + 1);
  });
}
