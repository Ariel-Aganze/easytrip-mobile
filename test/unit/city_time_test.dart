import 'package:easytrip/core/utils/city_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps the departure city wall-clock time', () {
    final t = parseCityTime('2026-11-25T07:00:00+02:00')!;
    expect([t.year, t.month, t.day, t.hour, t.minute], [2026, 11, 25, 7, 0]);
    final n =
        parseCityTime('2026-11-24T23:30:00+03:00')!; // Nairobi late evening
    expect([n.day, n.hour, n.minute], [24, 23, 30]);
  });

  test('UTC strings (older cache) are converted to the phone zone', () {
    final utc = DateTime.utc(2026, 11, 25, 5);
    expect(parseCityTime('2026-11-25T05:00:00Z'), utc.toLocal());
  });

  test('falls back to the UTC field', () {
    expect(
      cityTimeFromJson({'departure_datetime': '2026-11-25T05:00:00Z'},
          'departure_local', 'departure_datetime'),
      DateTime.utc(2026, 11, 25, 5).toLocal(),
    );
    expect(parseCityTime(null), isNull);
    expect(parseCityTime('nonsense'), isNull);
  });
}
