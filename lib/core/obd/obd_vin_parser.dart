/// Pure parser for ELM327 OBD-II Mode `09 02` (Vehicle Identification Number).
class ObdVinParser {
  const ObdVinParser._();

  static final RegExp _iso3779VinRegex = RegExp(r'^[A-HJ-NPR-Z0-9]{17}$');
  static final RegExp _abortRegex = RegExp(
    r'NO\s*DATA|UNABLE\s*TO\s*CONNECT|BUS\s*ERROR|CAN\s*ERROR|\bERROR\b|\?',
    caseSensitive: false,
  );
  static final RegExp _noiseLineRegex = RegExp(
    r'^(SEARCHING\.{0,3}|BUS\s+INIT(?::\s*\.{3}\s*OK)?|STOPPED|OK|AT.*|09\s*02)$',
    caseSensitive: false,
  );
  static final RegExp _canLengthLineRegex = RegExp(r'^[0-9A-F]{3}$');
  static final RegExp _isoTpIndexedLineRegex =
      RegExp(r'^\s*([0-9A-F]+)\s*:\s*([0-9A-F\s]+)$');
  static final RegExp _canSpacedHeaderRegex =
      RegExp(r'^([0-9A-F]{3}|[0-9A-F]{8})\s+([0-9A-F\s]+)$');
  static final RegExp _canCompactHeaderRegex =
      RegExp(r'^([0-9A-F]{3}|[0-9A-F]{8})([0-9A-F]+)$');

  /// Strips spaces/hyphens, converts to uppercase, and returns the 17-character
  /// ISO 3779 VIN (disallowing I, O, Q) or `null` if invalid.
  static String? normalizeVin(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.replaceAll(RegExp(r'[\s-]+'), '').toUpperCase();
    if (!_iso3779VinRegex.hasMatch(cleaned)) {
      return null;
    }
    return cleaned;
  }

  /// Parses an ELM327 Mode `09 02` (`0902` / `09 02`) raw response into a
  /// validated 17-character VIN, or `null` when unavailable or malformed.
  static String? parseMode0902Response(String rawResponse) {
    final trimmedRaw = rawResponse.trim();
    if (trimmedRaw.isEmpty) return null;

    final rawLines = trimmedRaw
        .replaceAll('>', '')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);

    if (rawLines.isEmpty) return null;

    final meaningfulLines = <String>[];
    var sawAbort = false;
    for (final line in rawLines) {
      final upper = line.toUpperCase();
      if (_noiseLineRegex.hasMatch(upper)) continue;
      if (_abortRegex.hasMatch(upper)) {
        sawAbort = true;
        continue;
      }
      meaningfulLines.add(upper);
    }

    if (meaningfulLines.isEmpty || (sawAbort && !_hasMode4902(meaningfulLines))) {
      return null;
    }

    // 1. CAN with headers (ATH1): group frames by CAN ID and isolate the FIRST ECU containing 49 02 01.
    final canHeaderVin = _tryParseCanWithHeader(meaningfulLines);
    if (canHeaderVin != null) {
      return canHeaderVin;
    }
    if (_looksLikeCanHeaderResponse(meaningfulLines)) {
      return null;
    }

    // 2. Standard ISO 15765-4 CAN without headers (0: / 1: / 2: + optional 3-hex length line).
    if (meaningfulLines.any((l) => _isoTpIndexedLineRegex.hasMatch(l))) {
      return _tryParseIsoTpIndexed(meaningfulLines);
    }

    // 3. ISO 9141-2 / KWP2000 multi-line (`49 02 01 ...` .. `49 02 05 ...`) or compact single line.
    return _tryParseLegacyOrSingleLine(meaningfulLines);
  }

  static bool _hasMode4902(List<String> lines) {
    for (final line in lines) {
      if (line.replaceAll(' ', '').contains('4902')) {
        return true;
      }
    }
    return false;
  }

  static bool _looksLikeCanHeaderResponse(List<String> lines) {
    for (final line in lines) {
      final spaced = _canSpacedHeaderRegex.firstMatch(line);
      if (spaced != null) {
        final payload = spaced.group(2)!.replaceAll(' ', '');
        if (payload.length >= 4 && payload.length.isEven) {
          return true;
        }
      }
    }
    return _groupCompactCanFrames(lines).isNotEmpty;
  }

  static Map<String, List<String>> _groupCompactCanFrames(List<String> lines) {
    final groups = <String, List<String>>{};
    for (final line in lines) {
      if (_isoTpIndexedLineRegex.hasMatch(line) || line.contains(' ')) continue;
      final compact = _canCompactHeaderRegex.firstMatch(line);
      if (compact == null) continue;
      final canId = compact.group(1)!;
      final payload = compact.group(2)!;
      // Only treat compact lines as CAN header + PCI frame if payload is even-length
      // and either starts a First Frame (`1XLL4902`) or belongs to an already seen CAN ID.
      final isFirstFrame =
          payload.length >= 10 &&
          payload.length.isEven &&
          payload.startsWith('1') &&
          payload.substring(4, 8) == '4902';
      final isConsecutiveForKnownId =
          groups.containsKey(canId) &&
          payload.length >= 4 &&
          payload.length.isEven &&
          payload.startsWith('2');
      if (isFirstFrame || isConsecutiveForKnownId) {
        groups.putIfAbsent(canId, () => <String>[]).add(payload);
      }
    }
    return groups;
  }

  static String? _tryParseCanWithHeader(List<String> lines) {
    final groups = <String, List<String>>{};
    for (final line in lines) {
      if (_isoTpIndexedLineRegex.hasMatch(line)) continue;
      final spaced = _canSpacedHeaderRegex.firstMatch(line);
      if (spaced != null) {
        final canId = spaced.group(1)!;
        final frameHex = spaced.group(2)!.replaceAll(' ', '');
        if (frameHex.length >= 4 && frameHex.length.isEven) {
          groups.putIfAbsent(canId, () => <String>[]).add(frameHex);
        }
      }
    }

    if (groups.isEmpty) {
      groups.addAll(_groupCompactCanFrames(lines));
    }
    if (groups.isEmpty) return null;

    // Pick ONLY the first CAN ID group whose First Frame contains Mode 49 PID 02 01.
    for (final entry in groups.entries) {
      final frames = entry.value;
      final firstIdx = frames.indexWhere(
        (f) => f.length >= 10 && f.startsWith('1') && f.substring(4, 10) == '490201',
      );
      if (firstIdx == -1) continue;

      final firstFrame = frames[firstIdx];
      final totalBytes = int.tryParse(firstFrame.substring(1, 4), radix: 16);
      final buffer = StringBuffer()..write(firstFrame.substring(4));

      for (var i = firstIdx + 1; i < frames.length; i++) {
        final frame = frames[i];
        if (!frame.startsWith('2')) break;
        if (frame.length > 2) {
          buffer.write(frame.substring(2));
        }
      }

      var assembled = buffer.toString();
      if (totalBytes != null &&
          totalBytes >= 20 &&
          assembled.length >= totalBytes * 2) {
        assembled = assembled.substring(0, totalBytes * 2);
      }

      if (!assembled.startsWith('4902')) continue;
      final payloadHex = assembled.substring(6); // skip 49 02 01
      final vin = _decodePayloadHexToVin(payloadHex);
      if (vin != null) {
        return vin;
      }
    }

    return null;
  }

  static String? _tryParseIsoTpIndexed(List<String> lines) {
    int? expectedBytes;
    final payloadBuffer = StringBuffer();
    var startedFirstMessage = false;

    for (final line in lines) {
      if (_canLengthLineRegex.hasMatch(line)) {
        if (startedFirstMessage) break;
        expectedBytes = int.tryParse(line, radix: 16);
        continue;
      }

      final match = _isoTpIndexedLineRegex.firstMatch(line);
      if (match == null) continue;

      final seqIndex = int.tryParse(match.group(1)!, radix: 16);
      final hex = match.group(2)!.replaceAll(' ', '');
      if (hex.isEmpty || hex.length.isOdd) return null;

      if (seqIndex == 0) {
        if (startedFirstMessage) {
          // Stop before a second ECU message overwrites the first VIN
          break;
        }
        startedFirstMessage = true;
      } else if (!startedFirstMessage) {
        continue;
      }

      payloadBuffer.write(hex);
    }

    var assembled = payloadBuffer.toString();
    if (expectedBytes != null &&
        expectedBytes >= 20 &&
        assembled.length >= expectedBytes * 2) {
      assembled = assembled.substring(0, expectedBytes * 2);
    }

    if (!assembled.startsWith('4902') || assembled.length < 6) {
      return null;
    }

    return _decodePayloadHexToVin(assembled.substring(6));
  }

  static String? _tryParseLegacyOrSingleLine(List<String> lines) {
    final compactLines = lines
        .map((l) => l.replaceAll(' ', ''))
        .where((l) => l.isNotEmpty)
        .toList(growable: false);
    if (compactLines.isEmpty) return null;

    // KWP2000 / ISO 9141-2: multiple lines starting with 490201 .. 490205
    final kwpFrames = <int, String>{};
    var matchedKwpLines = 0;
    for (final hex in compactLines) {
      if (hex.startsWith('4902') && hex.length >= 8 && hex.length.isEven) {
        final frameNum = int.tryParse(hex.substring(4, 6), radix: 16);
        if (frameNum != null) {
          matchedKwpLines++;
          kwpFrames.putIfAbsent(frameNum, () => hex.substring(6));
        }
      }
    }

    if (matchedKwpLines > 1) {
      final orderedKeys = kwpFrames.keys.toList()..sort();
      final combinedHex = orderedKeys.map((k) => kwpFrames[k]!).join();
      return _decodePayloadHexToVin(combinedHex);
    }

    // Single compact response starting with 49 02 <count/idx> <17 ASCII bytes>
    if (matchedKwpLines == 1 && kwpFrames.length == 1) {
      return _decodePayloadHexToVin(kwpFrames.values.first);
    }

    return null;
  }

  static String? _decodePayloadHexToVin(String payloadHex) {
    if (payloadHex.isEmpty || payloadHex.length.isOdd) return null;
    if (!RegExp(r'^[0-9A-F]+$').hasMatch(payloadHex)) return null;

    final chars = StringBuffer();
    for (var i = 0; i + 1 < payloadHex.length; i += 2) {
      final byte = int.parse(payloadHex.substring(i, i + 2), radix: 16);
      if (byte == 0x00) {
        // Ignore NUL padding bytes (leading in KWP2000 or trailing in CAN)
        continue;
      }
      // Reject non-ASCII or control bytes immediately
      if (byte < 0x30 || byte > 0x7A) {
        return null;
      }
      chars.writeCharCode(byte);
    }

    return normalizeVin(chars.toString());
  }
}
