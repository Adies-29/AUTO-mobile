import 'package:auto/core/obd/obd_vin_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ObdVinParser.normalizeVin', () {
    test('normalizes whitespace, hyphens, lowercase, and rejects forbidden letters', () {
      expect(
        ObdVinParser.normalizeVin('mhk a4da-2j00000001'),
        equals('MHKA4DA2J00000001'),
      );
      expect(ObdVinParser.normalizeVin('MHKA4DA2I00000001'), isNull); // I
      expect(ObdVinParser.normalizeVin('MHKA4DA2O00000001'), isNull); // O
      expect(ObdVinParser.normalizeVin('MHKA4DA2Q00000001'), isNull); // Q
      expect(ObdVinParser.normalizeVin('MHKA4DA2J0000001'), isNull); // 16 chars
      expect(ObdVinParser.normalizeVin('MHKA4DA2J000000012'), isNull); // 18 chars
    });
  });

  group('ObdVinParser.parseMode0902Response', () {
    test('parses standard CAN multi-frame (0:/1:/2:) with ISO-TP length line', () {
      const raw = 'SEARCHING...\r014\r0: 49 02 01 4D 48 4B\r1: 41 34 44 41 32 4A 30\r2: 30 30 30 30 30 30 31\r\r>';
      expect(ObdVinParser.parseMode0902Response(raw), equals('MHKA4DA2J00000001'));
    });

    test('parses CAN multi-frame without length line and ignores trailing 00 padding', () {
      const raw = '0:4902014D484B41\r1:344441324A3030\r2:30303030303100\r\r>';
      expect(ObdVinParser.parseMode0902Response(raw), equals('MHKA4DA2J00000001'));
    });

    test('parses CAN with header (ATH1) single-ECU spaced and compact frames', () {
      const rawSpaced =
          '7E8 10 14 49 02 01 4D 48 4B\r'
          '7E8 21 41 34 44 41 32 4A 30\r'
          '7E8 22 30 30 30 30 30 30 31\r\r>';
      expect(
        ObdVinParser.parseMode0902Response(rawSpaced),
        equals('MHKA4DA2J00000001'),
      );

      const rawCompact =
          '7E810144902014D484B\r'
          '7E82141344441324A30\r'
          '7E82230303030303031\r\r>';
      expect(
        ObdVinParser.parseMode0902Response(rawCompact),
        equals('MHKA4DA2J00000001'),
      );
    });

    test('isolates first ECU CAN ID when multiple ECUs reply (multi-ECU ATH1 safeguard)', () {
      // Interleaved responses from 7E8 (Engine ECU: MHKA4DA2J00000001)
      // and 7E9 (Transmission ECU: JTDBR32E000000099)
      const rawMultiEcu =
          '7E8 10 14 49 02 01 4D 48 4B\r'
          '7E9 10 14 49 02 01 4A 54 44\r'
          '7E8 21 41 34 44 41 32 4A 30\r'
          '7E9 21 42 52 33 32 45 30 30\r'
          '7E8 22 30 30 30 30 30 30 31\r'
          '7E9 22 30 30 30 30 30 39 39\r\r>';

      expect(
        ObdVinParser.parseMode0902Response(rawMultiEcu),
        equals('MHKA4DA2J00000001'),
      );
    });

    test('parses ISO 9141-2 / KWP2000 5-line response trimming leading NUL bytes', () {
      const rawKwp =
          'BUS INIT: ... OK\r'
          '49 02 01 00 00 00 4D\r'
          '49 02 02 48 4B 41 34\r'
          '49 02 03 44 41 32 4A\r'
          '49 02 04 30 30 30 30\r'
          '49 02 05 30 30 30 31\r\r>';

      expect(ObdVinParser.parseMode0902Response(rawKwp), equals('MHKA4DA2J00000001'));
    });

    test('returns null on NO DATA, UNABLE TO CONNECT, question mark, or malformed length', () {
      expect(ObdVinParser.parseMode0902Response(''), isNull);
      expect(ObdVinParser.parseMode0902Response('NO DATA\r\r>'), isNull);
      expect(ObdVinParser.parseMode0902Response('UNABLE TO CONNECT\r>'), isNull);
      expect(ObdVinParser.parseMode0902Response('?\r>'), isNull);
      expect(ObdVinParser.parseMode0902Response('STOPPED\r>'), isNull);
      // Corrupted 16-char VIN (missing final byte)
      expect(
        ObdVinParser.parseMode0902Response('0:4902014D484B41\r1:344441324A3030\r2:3030303030\r>'),
        isNull,
      );
      // Contains forbidden 'I' (0x49)
      expect(
        ObdVinParser.parseMode0902Response('014\r0:49020149484B\r1:41344441324A30\r2:30303030303031\r>'),
        isNull,
      );
    });
  });
}
