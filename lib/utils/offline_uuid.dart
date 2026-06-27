import 'dart:convert';
import 'package:crypto/crypto.dart';

class OfflineUuid {
  static String generate(String username) {
    final bytes = utf8.encode('OfflinePlayer:$username');
    final digest = md5.convert(bytes).bytes;
    final List<int> mutableBytes = List<int>.from(digest);

    // Set version to 3 (MD5 based name-spaced)
    mutableBytes[6] = (mutableBytes[6] & 0x0f) | 0x30;
    // Set variant to IETF (RFC 4122)
    mutableBytes[8] = (mutableBytes[8] & 0x3f) | 0x80;

    String hex(int start, int end) {
      return mutableBytes.sublist(start, end).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    }

    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }
}
