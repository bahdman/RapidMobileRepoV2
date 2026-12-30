/// Reads an ELM327 adapter's reply to `03`, the request for stored fault codes.
///
/// The reply looks different for each kind of car, with or without spaces:
///
/// - Older protocols: `43` and three codes per line, filled up with zeros.
/// - CAN, short: `43`, the number of codes, then the codes.
/// - CAN, long: a length line (`00A`), then numbered lines (`0:4304...`).
library;

/// The scan failed. [message] can be shown to the user.
class ObdReadException implements Exception {
  final String message;

  const ObdReadException(this.message);

  const ObdReadException.noResponse()
    : message =
          'Your car did not respond. Turn the ignition on, check that the '
          'scanner is plugged in, then try again.';

  const ObdReadException.unreadable()
    : message =
          'We could not read the reply from your car. Please try again.';

  @override
  String toString() => message;
}

/// The car sent nothing back. On older cars this can also mean "no faults".
class DtcNoDataException implements Exception {}

/// Several computers in the car sent long replies, and their lines can only be
/// told apart when the adapter shows headers (`ATH1`).
class DtcMixedReplyException implements Exception {}

final _hexPairs = RegExp(r'^([0-9A-F]{2})+$');
final _lengthLine = RegExp(r'^[0-9A-F]{3}$');
final _numberedLine = RegExp(r'^([0-9A-F]):((?:[0-9A-F]{2})+)$');
final _headerLine = RegExp(
  r'^(7[0-9A-F]{2}|18DA[0-9A-F]{4})((?:[0-9A-F]{2})+)$',
);

/// Returns codes such as `P0420`, or an empty list if the car reports none.
/// Throws when the reply is not a complete, valid answer.
List<String> parseDtcReply(String raw) {
  final messages = <String>[];
  int? length;
  var long = '';
  var nextIndex = 0;

  for (final line in _dataLines(raw)) {
    final numbered = _numberedLine.firstMatch(line);
    if (_lengthLine.hasMatch(line)) {
      if (length != null) throw DtcMixedReplyException();
      length = int.parse(line, radix: 16);
    } else if (numbered != null) {
      if (int.parse(numbered[1]!, radix: 16) != nextIndex % 16) {
        throw const ObdReadException.unreadable();
      }
      nextIndex++;
      long += numbered[2]!;
    } else if (_hexPairs.hasMatch(line)) {
      messages.add(line);
    } else {
      throw const ObdReadException.unreadable();
    }
  }

  if (length != null || long.isNotEmpty) {
    messages.add(_cut(long, length));
  }
  return _codesFrom(messages);
}

/// Same as [parseDtcReply], for a CAN reply with headers shown.
List<String> parseDtcReplyWithHeaders(String raw) {
  final messages = <String>[];
  final long = <String, ({int length, String data, int next})>{};

  for (final line in _dataLines(raw)) {
    final match = _headerLine.firstMatch(line);
    if (match == null) throw const ObdReadException.unreadable();
    final sender = match[1]!;
    final frame = match[2]!;
    final low = int.parse(frame[1], radix: 16);

    switch (frame[0]) {
      case '0': // The whole message
        messages.add(_cut(frame.substring(2), low));
      case '1' when frame.length >= 4: // First part of a long one
        long[sender] = (
          length: int.parse(frame.substring(1, 4), radix: 16),
          data: frame.substring(4),
          next: 1,
        );
      case '2': // Next part
        final started = long[sender];
        if (started == null || started.next % 16 != low) {
          throw const ObdReadException.unreadable();
        }
        long[sender] = (
          length: started.length,
          data: started.data + frame.substring(2),
          next: started.next + 1,
        );
      default:
        throw const ObdReadException.unreadable();
    }
  }

  messages.addAll(long.values.map((m) => _cut(m.data, m.length)));
  return _codesFrom(messages);
}

/// How many stored codes the car says it has, from its reply to `0101`.
/// Null if it did not answer.
int? parseDtcCount(String raw) {
  final List<String> lines;
  try {
    lines = _dataLines(raw);
  } on Exception {
    return null;
  }
  int? total;
  for (final line in lines) {
    if (!line.startsWith('4101') ||
        line.length < 6 ||
        !_hexPairs.hasMatch(line)) {
      continue;
    }
    // The top bit is the engine warning light
    final count = int.parse(line.substring(4, 6), radix: 16) & 0x7F;
    total = (total ?? 0) + count;
  }
  return total;
}

/// The lines that carry data, without spaces, progress texts or echo.
List<String> _dataLines(String raw) {
  final lines = raw
      .toUpperCase()
      .split(RegExp(r'[\r\n]+'))
      .map(
        (line) => line
            .replaceAll(RegExp(r'[\s\x00>]'), '')
            .replaceAll(RegExp(r'SEARCHING\.*|BUSINIT:?\.*(OK)?'), ''),
      )
      .where((line) => line.isNotEmpty && line != '03' && line != '0101')
      .toList();

  if (lines.isEmpty) throw const ObdReadException.noResponse();
  for (final line in lines) {
    if (line == 'UNABLETOCONNECT' ||
        line == 'ERROR' ||
        line == 'CANERROR' ||
        line == 'BUSERROR') {
      throw const ObdReadException.noResponse();
    }
  }
  if (lines.every((line) => line == 'NODATA')) throw DtcNoDataException();
  return lines;
}

/// The first [length] bytes of [hex]; what follows is filling.
String _cut(String hex, int? length) {
  if (length == null || hex.length < length * 2) {
    throw const ObdReadException.unreadable();
  }
  return hex.substring(0, length * 2);
}

List<String> _codesFrom(List<String> messages) {
  // 7F is one computer refusing the request; others may still have answered
  final answers = messages.where((m) => !m.startsWith('7F03')).toList();
  if (answers.isEmpty) throw const ObdReadException.unreadable();

  final codes = <String>{};
  for (final message in answers) {
    if (!message.startsWith('43')) throw const ObdReadException.unreadable();

    // Codes are two bytes each, so an even number of bytes means that CAN's
    // count byte is there
    final hasCount = message.length % 4 == 0;
    var data = message.substring(hasCount ? 4 : 2);
    if (hasCount) {
      data = _cut(data, int.parse(message.substring(2, 4), radix: 16) * 2);
    }
    for (var i = 0; i < data.length; i += 4) {
      final code = data.substring(i, i + 4);
      if (code != '0000') codes.add(_codeName(code));
    }
  }
  return codes.toList();
}

/// `0420` becomes `P0420`. The first two bits are the letter.
String _codeName(String hex) {
  final first = int.parse(hex[0], radix: 16);
  return '${'PCBU'[first >> 2]}${first & 3}${hex.substring(1)}';
}
