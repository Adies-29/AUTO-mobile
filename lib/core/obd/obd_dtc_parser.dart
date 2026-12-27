/// Pure Dart parser for ELM327 OBD-II Mode 03 Diagnostic Trouble Code (DTC) responses.
class ObdDtcParser {
  const ObdDtcParser._();

  static const List<String> _systemPrefixes = ['P', 'C', 'B', 'U'];

  /// Parses a Mode `03` hex response into unique SAE J2012 DTC strings (e.g. `P0300`, `P0562`).
  ///
  /// Handles both ISO 15765-4 CAN format (`43 <count> <2-byte pairs>...`) and
  /// non-CAN fixed 6-byte responses (`43 <pair1> <pair2> <pair3>`), multi-frame
  /// CAN lines (`0:`, `1:`), `SEARCHING...`, `NO DATA`, and `4300` / `43000000000000`.
  static List<String> parseMode03Response(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const [];
    }

    final upper = trimmed.toUpperCase();
    if (upper.contains('NO DATA') ||
        upper.contains('UNABLE TO CONNECT') ||
        upper.contains('ERROR') ||
        upper.contains('STOPPED') ||
        upper.contains('?')) {
      return const [];
    }

    final cleanedText = trimmed
        .replaceAll(RegExp(r'SEARCHING\.{0,3}', caseSensitive: false), '')
        .replaceAll(RegExp(r'BUS\s*INIT:?(\s*OK)?', caseSensitive: false), '')
        .replaceAll('>', '');

    final rawLines = cleanedText
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), '').toUpperCase())
        .where((line) => line.isNotEmpty)
        .toList();

    if (rawLines.isEmpty) {
      return const [];
    }

    final cleanedLines = <String>[];
    for (var i = 0; i < rawLines.length; i++) {
      var line = rawLines[i];
      final nextIsFrameZero =
          i + 1 < rawLines.length && RegExp(r'^0:').hasMatch(rawLines[i + 1]);
      if (nextIsFrameZero && RegExp(r'^[0-9A-F]{3}$').hasMatch(line)) {
        // Skip ISO-TP total byte length line preceding frame 0:
        continue;
      }
      line = line.replaceFirst(RegExp(r'^[0-9A-F]+:'), '');
      if (line.isNotEmpty) {
        cleanedLines.add(line);
      }
    }

    if (cleanedLines.isEmpty) {
      return const [];
    }

    final payloads = <String>[];
    final linesStartingWith43 = cleanedLines.where((l) => l.startsWith('43')).length;
    if (linesStartingWith43 > 1) {
      for (final line in cleanedLines) {
        final idx43 = line.indexOf('43');
        if (idx43 != -1) {
          payloads.add(line.substring(idx43 + 2));
        }
      }
    } else {
      final joined = cleanedLines.join();
      final idx43 = joined.indexOf('43');
      if (idx43 != -1) {
        payloads.add(joined.substring(idx43 + 2));
      }
    }

    final results = <String>{};
    for (final after43 in payloads) {
      _decodeAfter43(after43, results);
    }
    return results.toList(growable: false);
  }

  static void _decodeAfter43(String after43, Set<String> sink) {
    if (after43.length < 2) {
      return;
    }

    final String dtcHex;
    if (after43.length % 4 == 2) {
      // ISO 15765-4 CAN format: first byte is DTC count, followed by 2-byte pairs
      final count = int.tryParse(after43.substring(0, 2), radix: 16);
      if (count == null || count == 0 || after43.length < 6) {
        return;
      }
      dtcHex = after43.substring(2);
    } else if (after43.length % 4 == 0) {
      // Legacy/non-CAN fixed-width 2-byte DTC pairs without count byte
      dtcHex = after43;
    } else {
      final alignedLength = (after43.length ~/ 4) * 4;
      if (alignedLength < 4) {
        return;
      }
      dtcHex = after43.substring(0, alignedLength);
    }

    for (var i = 0; i + 4 <= dtcHex.length; i += 4) {
      final pairHex = dtcHex.substring(i, i + 4);
      if (pairHex == '0000') {
        continue;
      }

      final b1 = int.tryParse(pairHex.substring(0, 2), radix: 16);
      final b2 = int.tryParse(pairHex.substring(2, 4), radix: 16);
      if (b1 == null || b2 == null) {
        continue;
      }

      final prefix = _systemPrefixes[(b1 >> 6) & 0x03];
      final digit2 = ((b1 >> 4) & 0x03).toString();
      final digit3 = (b1 & 0x0F).toRadixString(16).toUpperCase();
      final tail = b2.toRadixString(16).toUpperCase().padLeft(2, '0');
      sink.add('$prefix$digit2$digit3$tail');
    }
  }
}
