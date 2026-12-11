import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

http.Client? linkPreviewClient() {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 4)
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = (uri, _, _) async {
      // Dial a verified address directly so a second DNS lookup cannot
      // redirect a preview request to the device or its private network.
      final addresses = (await InternetAddress.lookup(uri.host))
          .where(_isPublic)
          .toList();
      if (addresses.isEmpty) {
        throw const SocketException('No public address for link preview');
      }
      final address = addresses.firstWhere(
        (address) => address.type == InternetAddressType.IPv4,
        orElse: () => addresses.first,
      );
      final task = await Socket.startConnect(address, uri.port);
      if (uri.scheme == 'http') return task;
      Socket? connection;
      final secure = task.socket.then((socket) {
        connection = socket;
        return SecureSocket.secure(socket, host: uri.host);
      });
      return ConnectionTask.fromSocket(secure, () {
        task.cancel();
        connection?.destroy();
      });
    };
  return IOClient(client);
}

bool _isPublic(InternetAddress address) {
  final bytes = address.rawAddress;
  if (address.type == InternetAddressType.IPv6) {
    // Global unicast, excluding transition and special-purpose ranges.
    return (bytes[0] & 0xe0) == 0x20 &&
        !(bytes[0] == 0x20 && bytes[1] == 0x02) &&
        !(bytes[0] == 0x20 && bytes[1] == 0x01 && bytes[2] < 0x02) &&
        !(bytes[0] == 0x20 &&
            bytes[1] == 0x01 &&
            bytes[2] == 0x0d &&
            bytes[3] == 0xb8) &&
        !(bytes[0] == 0x3f && (bytes[1] & 0xf0) == 0xf0);
  }
  final [a, b, c, _] = bytes;
  return a > 0 &&
      a < 224 &&
      a != 10 &&
      a != 127 &&
      !(a == 100 && b >= 64 && b < 128) &&
      !(a == 169 && b == 254) &&
      !(a == 172 && b >= 16 && b < 32) &&
      !(a == 192 && (b == 168 || (b == 0 && (c == 0 || c == 2)))) &&
      !(a == 198 && (b == 18 || b == 19 || (b == 51 && c == 100))) &&
      !(a == 203 && b == 0 && c == 113);
}
