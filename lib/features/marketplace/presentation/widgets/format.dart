import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
import 'package:rapid_app/core/models/api_error.dart';

import '../../data/services/file_service.dart';
import '../../data/services/location_service.dart';

/// "₦5,000". Decimals only when there are any.
String money(double amount, String currency) {
  final format = NumberFormat.currency(
    symbol: switch (currency) {
      'NGN' => '₦',
      'GHS' => 'GH₵',
      'USD' => r'$',
      'GBP' => '£',
      'EUR' => '€',
      _ => '$currency ',
    },
    decimalDigits: amount == amount.roundToDouble() ? 0 : 2,
  );
  return format.format(amount);
}

/// "84,000 km"
String kmText(int km) => '${NumberFormat.decimalPattern().format(km)} km';

/// "Tue 5 Jan, 09:00"
String dateTimeText(DateTime? date) =>
    date == null ? '' : DateFormat('EEE d MMM, HH:mm').format(date);

String dateText(DateTime? date) =>
    date == null ? '' : DateFormat('d MMM yyyy').format(date);

String timeText(DateTime? date) =>
    date == null ? '' : DateFormat('HH:mm').format(date);

String agoText(DateTime? date) {
  if (date == null) return '';
  final ago = DateTime.now().difference(date);
  if (ago.inMinutes < 1) return 'just now';
  if (ago.inHours < 1) return '${ago.inMinutes} min ago';
  if (ago.inDays < 1) return plural(ago.inHours, 'hour', suffix: ' ago');
  if (ago.inDays < 7) return plural(ago.inDays, 'day', suffix: ' ago');
  return dateText(date);
}

String plural(int count, String unit, {String suffix = ''}) =>
    '$count $unit${count == 1 ? '' : 's'}$suffix';

/// `08:00:00` as "08:00".
String clockText(String time) => time.length >= 5 ? time.substring(0, 5) : time;

/// "4:05", or "3 h 20 min" from an hour up.
String countdownText(Duration left) {
  if (left.isNegative) return '0:00';
  if (left.inHours >= 24) return plural(left.inDays, 'day');
  if (left.inHours >= 1) {
    return '${left.inHours} h ${left.inMinutes.remainder(60)} min';
  }
  return '${left.inMinutes}:'
      '${left.inSeconds.remainder(60).toString().padLeft(2, '0')}';
}

/// What to tell the user about [error].
String errorText(Object error) {
  if (error is UnsupportedFile) return error.message;
  if (error is LocationUnavailable) return error.message;
  if (error is DioException) {
    final response = error.response;
    if (response == null) {
      return "We couldn't reach RAPID. Check your connection and try again.";
    }
    // This one says how long to wait
    final body = response.data;
    if (response.statusCode == 429 && body is Map) {
      final message = body['message']?.toString() ?? '';
      if (message.isNotEmpty) return message;
    }
  }
  if (error is FormatException)
    return 'Something went wrong. Please try again.';
  return ApiError.from(error).message;
}
