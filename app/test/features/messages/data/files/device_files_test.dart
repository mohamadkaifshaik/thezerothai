import 'dart:io';

import 'package:dzeroth/features/messages/data/files/chat_file_saver_native.dart';
import 'package:dzeroth/features/messages/data/files/picked_copy_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("only the picker's own copy in the app's cache is deleted", () async {
    // As Android lays it out: code_cache is Dart's temp folder.
    final app = Directory.systemTemp.createTempSync('app');
    addTearDown(() => app.deleteSync(recursive: true));
    final temp = Directory('${app.path}/code_cache')..createSync();
    File file(String path) => File('${app.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    final copy = file('cache/some-uuid/report.pdf');
    final others = [
      file('files/dzeroth_vault/report.pdf'),
      file('cache/report.pdf'),
      file('cache/a/b/report.pdf'),
      file('databases/x/report.pdf'),
    ];
    for (final f in [copy, ...others]) {
      await deletePickedCopy(f.path, temp: temp);
    }
    expect(copy.parent.existsSync(), isFalse);
    expect(others.every((f) => f.existsSync()), isTrue);
    // A link out of the cache is not followed.
    final link = Link('${app.path}/cache/linked')
      ..createSync('${app.path}/files/dzeroth_vault');
    await deletePickedCopy('${link.path}/report.pdf', temp: temp);
    expect(others.first.existsSync(), isTrue);
    await deletePickedCopy('${app.path}/cache/gone/x', temp: temp);
  });

  test('saving on Android goes to the place the person picked', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final calls = <MethodCall>[];
    int? id = 7;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AndroidChatFileSaver.channel, (
      call,
    ) async {
      calls.add(call);
      return call.method == 'create' ? id : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        AndroidChatFileSaver.channel,
        null,
      ),
    );
    final sink = (await deviceChatFileSaver().create('a.pdf', 'x/y'))!;
    await sink.add(Uint8List.fromList([1, 2]));
    await sink.close();
    await sink.abandon();
    expect(calls.map((c) => c.method), ['create', 'write', 'close', 'abandon']);
    expect(calls.first.arguments, {'name': 'a.pdf', 'mimeType': 'x/y'});
    expect(calls[1].arguments, {
      'id': 7,
      'bytes': [1, 2],
    });
    id = null;
    expect(await deviceChatFileSaver().create('a.pdf', 'x/y'), isNull);
  });
}
