import 'dart:convert';

int? parseTrackDurationTagMicros(String raw) {
  final match = RegExp(
    r'^(\d+):([0-5]\d):([0-5]\d)(?:\.(\d+))?$',
  ).firstMatch(raw.trim());
  if (match == null) return null;
  final hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);
  final seconds = int.parse(match.group(3)!);
  final fraction = (match.group(4) ?? '').padRight(6, '0').substring(0, 6);
  final micros = int.parse(fraction);
  return ((hours * 60 + minutes) * 60 + seconds) * 1000000 + micros;
}

int? playableEndMicrosFromTrackList(String trackListJson) {
  final Object? decoded;
  try {
    decoded = jsonDecode(trackListJson);
  } on FormatException {
    return null;
  }
  if (decoded is! List) return null;
  int? end;
  for (final entry in decoded) {
    if (entry is! Map) continue;
    final type = entry['type'];
    if (type != 'video' && type != 'audio') continue;
    if (entry['external'] == true) continue;
    if (entry['image'] == true || entry['albumart'] == true) continue;
    final metadata = entry['metadata'];
    if (metadata is! Map) return null;
    String? raw;
    for (final tag in metadata.entries) {
      if (tag.key is String &&
          (tag.key as String).toUpperCase() == 'DURATION') {
        if (tag.value is String) raw = tag.value as String;
        break;
      }
    }
    if (raw == null) return null;
    final micros = parseTrackDurationTagMicros(raw);
    if (micros == null || micros <= 0) return null;
    if (end == null || micros > end) end = micros;
  }
  return end;
}

Duration effectivePlayableDuration({
  required Duration reported,
  required Duration? playableEnd,
}) {
  if (reported <= Duration.zero) return reported;
  if (playableEnd == null || playableEnd <= Duration.zero) return reported;
  return playableEnd < reported ? playableEnd : reported;
}

bool playableEndContradictedByPosition({
  required Duration position,
  required Duration playableEnd,
}) => position > playableEnd;
