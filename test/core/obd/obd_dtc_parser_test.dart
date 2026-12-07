import 'package:auto/core/obd/obd_dtc_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ObdDtcParser.parseMode03Response', () {
    test('returns empty list for NO DATA, blank, and zero-padded responses', () {
      expect(ObdDtcParser.parseMode03Response(''), isEmpty);
      expect(ObdDtcParser.parseMode03Response('NO DATA\r\r>'), isEmpty);
      expect(ObdDtcParser.parseMode03Response('4300\r\r>'), isEmpty);
      expect(ObdDtcParser.parseMode03Response('43000000000000\r\r>'), isEmpty);
      expect(ObdDtcParser.parseMode03Response('SEARCHING...\r43 00\r>'), isEmpty);
    });

    test('parses CAN ISO 15765-4 format (43 <count> <codes>)', () {
      expect(
        ObdDtcParser.parseMode03Response('430203000562\r\r>'),
        equals(['P0300', 'P0562']),
      );
      expect(
        ObdDtcParser.parseMode03Response('SEARCHING...\r43 02 03 00 05 62 \r>'),
        equals(['P0300', 'P0562']),
      );
    });

    test('parses non-CAN fixed 6-byte response ignoring 0000 padding', () {
      expect(
        ObdDtcParser.parseMode03Response('43030005620000\r\r>'),
        equals(['P0300', 'P0562']),
      );
      expect(
        ObdDtcParser.parseMode03Response('43 01 71 00 00 00 00\r\r>'),
        equals(['P0171']),
      );
    });

    test('parses multi-frame CAN responses with ISO-TP sequence prefixes and length line', () {
      expect(
        ObdDtcParser.parseMode03Response('0:43020300\r1:0562\r\r>'),
        equals(['P0300', 'P0562']),
      );
      expect(
        ObdDtcParser.parseMode03Response('00A\r0:430303000562\r1:01710000\r\r>'),
        equals(['P0300', 'P0562', 'P0171']),
      );
    });

    test('decodes all four system prefixes (P, C, B, U) and deduplicates codes', () {
      // 0300 -> P0300
      // 4123 -> C0123 (0x41: 01_00_0001)
      // 8234 -> B0234 (0x82: 10_00_0010)
      // C100 -> U0100 (0xC1: 11_00_0001)
      // 0300 -> duplicate P0300
      expect(
        ObdDtcParser.parseMode03Response('4305030041238234C1000300\r\r>'),
        equals(['P0300', 'C0123', 'B0234', 'U0100']),
      );
    });
  });
}
