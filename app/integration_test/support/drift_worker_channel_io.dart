bool get crossOriginIsolated => false;

Future<int> valueSeenAfterEarlyWakeUp({required int real}) =>
    throw UnsupportedError('the drift worker is web only');

class FileWorkerChannel {
  static const int xUnlock = 11;
  static const int stopServer = 12;

  static Future<FileWorkerChannel> start() =>
      throw UnsupportedError('the drift worker is web only');

  List<String> get printed => const [];
  int? get response => null;
  void clearResponse() {}
  Future<void> wakeWithoutRequest() async {}
  Future<int> request(int opcode) async => 0;
  Future<void> dispose() async {}
}
