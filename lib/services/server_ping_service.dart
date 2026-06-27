import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class ServerPingResult {
  const ServerPingResult({
    required this.online,
    this.motd,
    this.playersOnline = 0,
    this.playersMax = 0,
    this.version,
    this.latencyMs,
  });

  final bool online;
  final String? motd;
  final int playersOnline;
  final int playersMax;
  final String? version;
  final int? latencyMs;

  static const offline = ServerPingResult(online: false);
}

class ServerPingService {
  static void _writeVarInt(BytesBuilder builder, int value) {
    var v = value;
    while (true) {
      if ((v & ~0x7F) == 0) {
        builder.addByte(v);
        return;
      }
      builder.addByte((v & 0x7F) | 0x80);
      v >>>= 7;
    }
  }

  static int _readVarInt(List<int> bytes, int offset, List<int> outBytesRead) {
    int numRead = 0;
    int result = 0;
    int read;
    do {
      if (offset + numRead >= bytes.length) {
        throw Exception('Truncated VarInt');
      }
      read = bytes[offset + numRead];
      final value = (read & 0x7F);
      result |= (value << (7 * numRead));
      numRead++;
      if (numRead > 5) {
        throw Exception('VarInt too big');
      }
    } while ((read & 0x80) != 0);
    outBytesRead[0] = numRead;
    return result;
  }

  Future<ServerPingResult> ping(String host, int port) async {
    Socket? socket;
    final stopwatch = Stopwatch()..start();

    try {
      socket = await Socket.connect(host, port, timeout: const Duration(seconds: 4));
      socket.setOption(SocketOption.tcpNoDelay, true);

      final handshake = BytesBuilder();
      _writeVarInt(handshake, 0x00);
      _writeVarInt(handshake, 47);

      final hostBytes = utf8.encode(host);
      _writeVarInt(handshake, hostBytes.length);
      handshake.add(hostBytes);

      final portData = ByteData(2);
      portData.setUint16(0, port, Endian.big);
      handshake.add(portData.buffer.asUint8List());
      _writeVarInt(handshake, 1);

      final handshakePacket = BytesBuilder();
      _writeVarInt(handshakePacket, handshake.length);
      handshakePacket.add(handshake.takeBytes());

      socket.add(handshakePacket.toBytes());
      socket.add(<int>[0x01, 0x00]);
      await socket.flush();

      final responseBytes = <int>[];
      final completer = Completer<void>();
      late final StreamSubscription<Uint8List> sub;
      final timeoutTimer = Timer(const Duration(seconds: 5), () {
        if (!completer.isCompleted) {
          completer.completeError(TimeoutException('Ping response timeout'));
        }
      });

      sub = socket.listen(
        (data) {
          responseBytes.addAll(data);
          try {
            int offset = 0;
            final outRead = <int>[0];
            final packetLen = _readVarInt(responseBytes, offset, outRead);
            offset += outRead[0];
            if (responseBytes.length >= offset + packetLen && !completer.isCompleted) {
              completer.complete();
            }
          } catch (_) {}
        },
        onError: (Object e, StackTrace st) {
          if (!completer.isCompleted) completer.completeError(e, st);
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );

      await completer.future;
      await sub.cancel();
      timeoutTimer.cancel();
      stopwatch.stop();

      if (responseBytes.isEmpty) return ServerPingResult.offline;

      int offset = 0;
      final outRead = <int>[0];
      _readVarInt(responseBytes, offset, outRead);
      offset += outRead[0];

      final packetId = _readVarInt(responseBytes, offset, outRead);
      offset += outRead[0];
      if (packetId != 0x00) return ServerPingResult.offline;

      final jsonLen = _readVarInt(responseBytes, offset, outRead);
      offset += outRead[0];
      if (offset + jsonLen > responseBytes.length) return ServerPingResult.offline;

      final jsonString = utf8.decode(responseBytes.sublist(offset, offset + jsonLen));
      final jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;

      final versionMap = jsonMap['version'] as Map<String, dynamic>?;
      final versionName = versionMap?['name'] as String?;
      final playersMap = jsonMap['players'] as Map<String, dynamic>?;
      final playersOnline = (playersMap?['online'] as num?)?.toInt() ?? 0;
      final playersMax = (playersMap?['max'] as num?)?.toInt() ?? 0;

      String motdText = 'A Minecraft Server';
      final description = jsonMap['description'];
      if (description is String) {
        motdText = description;
      } else if (description is Map<String, dynamic>) {
        motdText = description['text'] as String? ?? '';
        final extra = description['extra'] as List<dynamic>?;
        if (extra != null) {
          motdText += extra.map((e) => (e is Map ? e['text'] ?? '' : e.toString())).join();
        }
      }

      motdText = motdText.replaceAll(RegExp(r'§[0-9a-fk-orx]'), '');

      return ServerPingResult(
        online: true,
        motd: motdText.trim(),
        playersOnline: playersOnline,
        playersMax: playersMax,
        version: versionName,
        latencyMs: stopwatch.elapsedMilliseconds,
      );
    } catch (_) {
      return ServerPingResult.offline;
    } finally {
      socket?.destroy();
    }
  }
}
