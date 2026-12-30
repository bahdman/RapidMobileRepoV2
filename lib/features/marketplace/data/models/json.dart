/// Typed reads from a decoded JSON object. A missing or badly typed value gives
/// null or an empty value, so one odd field never breaks a whole screen.
typedef Json = Map<String, dynamic>;

extension JsonRead on Json {
  /// Null when missing or blank.
  String? str(String key) {
    final value = this[key]?.toString().trim();
    return value == null || value.isEmpty ? null : value;
  }

  String text(String key) => str(key) ?? '';

  int? integer(String key) => (this[key] as Object?).asNum?.toInt();

  int count(String key) => integer(key) ?? 0;

  double? decimal(String key) => (this[key] as Object?).asNum?.toDouble();

  double amount(String key) => decimal(key) ?? 0;

  bool flag(String key) => this[key] == true;

  /// A moment, in the phone's time zone. The backend sends UTC.
  DateTime? moment(String key) {
    final raw = str(key);
    final parsed = raw == null ? null : DateTime.tryParse(raw);
    if (parsed == null) return null;
    if (parsed.isUtc) return parsed.toLocal();
    return DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
      parsed.millisecond,
    ).toLocal();
  }

  /// A calendar day without a time, such as an expiry date.
  DateTime? day(String key) => DateTime.tryParse(str(key) ?? '');

  T? object<T>(String key, T Function(Json) parse) {
    final value = this[key];
    return value is Json ? parse(value) : null;
  }

  List<T> list<T>(String key, T Function(Json) parse) =>
      parseList(this[key], parse);

  List<String> strings(String key) {
    final value = this[key];
    return value is List ? value.map((e) => e.toString()).toList() : const [];
  }
}

extension on Object? {
  num? get asNum => switch (this) {
    final num n => n,
    final String s => num.tryParse(s),
    _ => null,
  };
}

List<T> parseList<T>(Object? value, T Function(Json) parse) =>
    value is List ? value.whereType<Json>().map(parse).toList() : <T>[];

/// `2030-05-01`, the format the backend uses for days.
String dayToJson(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String momentToJson(DateTime date) => date.toUtc().toIso8601String();
