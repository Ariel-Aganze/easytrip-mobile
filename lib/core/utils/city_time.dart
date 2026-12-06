/// Trip times are shown in the departure city's local time, whatever the
/// phone's own time zone. The API sends them as e.g.
/// `"2026-11-25T07:00:00+02:00"` (`departure_local`); we keep that wall-clock
/// time as-is in a plain [DateTime] so formatting never shifts it.
///
/// These values are for DISPLAY only: don't compare them with
/// `DateTime.now()` (use the UTC `*_datetime` fields for that).
library;

final _wall = RegExp(r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?');

/// Wall-clock time from a local-offset ISO string; null if absent/invalid.
/// A UTC string ("...Z", from older cached copies) is converted to the
/// phone's zone instead, as before.
DateTime? parseCityTime(String? iso) {
  if (iso != null && iso.endsWith('Z')) {
    return DateTime.tryParse(iso)?.toLocal();
  }
  final m = iso == null ? null : _wall.firstMatch(iso);
  if (m == null) return null;
  int g(int i) => int.parse(m.group(i) ?? '0');
  return DateTime(g(1), g(2), g(3), g(4), g(5), g(6));
}

/// City time from [json][localKey], falling back to [json][utcKey] in the
/// phone's zone (older cached tickets don't have the local field).
DateTime? cityTimeFromJson(
  Map<String, dynamic> json,
  String localKey,
  String utcKey,
) =>
    parseCityTime(json[localKey] as String?) ??
    DateTime.tryParse(json[utcKey] as String? ?? '')?.toLocal();
