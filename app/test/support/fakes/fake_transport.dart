import 'package:connectrpc/connect.dart' as connect;

/// A fake [connect.Transport] for repository tests: routes every unary call
/// to [handler] by RPC procedure name (e.g. `/dzeroth.graph.v1.GraphService/
/// Follow`), so a repository can be exercised through a real
/// `ApiClient.withTransport(...)` without a network or the emulators.
///
/// [handler] returns the decoded response message, or throws (typically a
/// `connect.ConnectException`) to simulate a server error.
class FakeTransport implements connect.Transport {
  FakeTransport(this.handler, {this.responseHeaders});

  final Future<Object> Function(String procedure, Object input) handler;
  final connect.Headers Function(String procedure, Object input)?
  responseHeaders;

  final List<String> calledProcedures = [];

  /// The call options of every unary call, in order (with its abort signal,
  /// when the caller passed one).
  final List<connect.CallOptions?> calledOptions = [];

  @override
  Future<connect.UnaryResponse<I, O>> unary<I extends Object, O extends Object>(
    connect.Spec<I, O> spec,
    I input, [
    connect.CallOptions? options,
  ]) async {
    calledProcedures.add(spec.procedure);
    calledOptions.add(options);
    final result = await handler(spec.procedure, input);
    final headers =
        responseHeaders?.call(spec.procedure, input) ?? connect.Headers();
    return connect.UnaryResponse<I, O>(
      spec,
      headers,
      result as O,
      connect.Headers(),
    );
  }

  @override
  Future<connect.StreamResponse<I, O>> stream<
    I extends Object,
    O extends Object
  >(connect.Spec<I, O> spec, Stream<I> input, [connect.CallOptions? options]) {
    throw UnimplementedError('FakeTransport does not support streaming RPCs');
  }
}
