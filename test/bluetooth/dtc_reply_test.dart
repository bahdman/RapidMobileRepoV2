import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/core/services/dtc_reply.dart';

void main() {
  group('Stored codes', () {
    final replies = <String, (String, List<String>)>{
      'CAN': ('430203010700', ['P0301', 'P0700']),
      'CAN with spaces': ('43 02 03 01 07 00 ', ['P0301', 'P0700']),
      'CAN without faults': ('4300', []),
      'CAN, two computers': ('43010301\r43010700', ['P0301', 'P0700']),
      'CAN, two computers, same code': ('43010301\r43010301', ['P0301']),
      'CAN, one of two computers refuses': ('7F0312\r43010301', ['P0301']),
      'CAN, long': (
        '00A\r0:430403010420\r1:01710700AAAAAA',
        ['P0301', 'P0420', 'P0171', 'P0700'],
      ),
      'CAN, long with spaces': (
        '00A \r0: 43 04 03 01 04 20 \r1: 01 71 07 00 00 00 00 ',
        ['P0301', 'P0420', 'P0171', 'P0700'],
      ),
      'CAN, long from one computer, short from another': (
        '00A\r0:430403010420\r4300\r1:01710700AAAAAA',
        ['P0301', 'P0420', 'P0171', 'P0700'],
      ),
      'older car': ('43030107000000', ['P0301', 'P0700']),
      'older car with spaces': ('43 01 33 00 00 00 00', ['P0133']),
      'older car without faults': ('43000000000000', []),
      'older car, two lines': (
        '43030104200171\r43070000000000',
        ['P0301', 'P0420', 'P0171', 'P0700'],
      ),
      'after the protocol search': (
        'SEARCHING...\r\n43010301\r\n',
        ['P0301'],
      ),
      'search text on the same line': ('SEARCHING...43010301', ['P0301']),
      'after the bus starts': ('BUS INIT: ...OK\r43030100000000', ['P0301']),
      'with the command repeated': ('03\r43010301', ['P0301']),
    };
    // P, C, B and U
    replies['every letter'] = (
      '00A\r0:430401234123\r1:9678C100000000',
      ['P0123', 'C0123', 'B1678', 'U0100'],
    );

    replies.forEach((name, expected) {
      test(name, () => expect(parseDtcReply(expected.$1), expected.$2));
    });

    test('more than sixteen numbered lines', () {
      final data = '4332${'0301' * 49}0700';
      final lines = ['066', '0:${data.substring(0, 12)}'];
      for (var at = 12, i = 1; at < data.length; at += 14, i++) {
        final end = at + 14 < data.length ? at + 14 : data.length;
        lines.add(
          '${(i % 16).toRadixString(16).toUpperCase()}:'
          '${data.substring(at, end)}',
        );
      }
      expect(parseDtcReply(lines.join('\r')), ['P0301', 'P0700']);
    });
  });

  group('A reply that is not a full answer is never "no faults"', () {
    for (final reply in [
      '',
      '?',
      'UNABLE TO CONNECT',
      'SEARCHING...\rUNABLE TO CONNECT',
      'BUS INIT: ...ERROR',
      'CAN ERROR',
      'STOPPED',
      'BUFFER FULL',
      '43020301', // Says two codes, holds one
      '00A\r0:430403010420', // The rest is missing
      '00A\r0:430403010420\r2:01710700AAAAAA', // A line is missing
      '4302030107<DATA ERROR',
      '7F0312',
      '4100BE3EB811',
    ]) {
      test(reply.isEmpty ? '(empty)' : reply.replaceAll('\r', ' / '), () {
        expect(() => parseDtcReply(reply), throwsA(isA<ObdReadException>()));
      });
    }

    test('NO DATA', () {
      expect(
        () => parseDtcReply('NO DATA'),
        throwsA(isA<DtcNoDataException>()),
      );
    });
  });

  group('Long replies from two computers', () {
    test('cannot be told apart without headers', () {
      expect(
        () => parseDtcReply(
          '008\r0:430303010420\r008\r0:430307000715\r1:0171\r1:0720',
        ),
        throwsA(isA<DtcMixedReplyException>()),
      );
    });

    const codes = ['P0301', 'P0420', 'P0171', 'P0700', 'P0715', 'P0720'];

    test('are read with short headers', () {
      expect(
        parseDtcReplyWithHeaders(
          '7E81008430303010420\r7E91008430307000715\r'
          '7E8210171AAAAAAAAAA\r7E9210720AAAAAAAAAA\r7EA024300',
        ),
        codes,
      );
    });

    test('are read with long headers', () {
      expect(
        parseDtcReplyWithHeaders(
          '18DAF1101008430303010420\r18DAF1181008430307000715\r'
          '18DAF110210171AAAAAAAAAA\r18DAF118210720AAAAAAAAAA',
        ),
        codes,
      );
    });

    test('are refused when a part is missing', () {
      expect(
        () => parseDtcReplyWithHeaders('7E81008430303010420\r7E9024300'),
        throwsA(isA<ObdReadException>()),
      );
    });
  });

  test('Number of codes', () {
    expect(parseDtcCount('41010007E500'), 0);
    expect(parseDtcCount('41 01 82 07 E5 00'), 2);
    expect(parseDtcCount('41010007E500\r41010100 0000'), 1);
    expect(parseDtcCount('NO DATA'), isNull);
    expect(parseDtcCount(''), isNull);
  });
}
