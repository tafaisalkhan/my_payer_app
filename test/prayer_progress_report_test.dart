import 'package:flutter_test/flutter_test.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/models/prayer_record.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/prayer_progress_report.dart';

PrayerRecord record(String date, String prayer, PrayerStatus status,
        {PrayerPlace? place, bool takbir = false, int? joinedRakats}) =>
    PrayerRecord(
      id: '${date}_$prayer',
      date: date,
      prayerName: prayer,
      status: status,
      takbirEUla: takbir,
      place: place,
      joinedRakats: joinedRakats,
      updatedAt: DateTime(2026, 12, 2),
    );

void main() {
  test('daily report compares all five prayers with yesterday', () {
    final report = PrayerProgressReportCalculator.compare(
      records: [
        for (final prayer in PrayerProgressReportCalculator.prayerNames)
          record('2026-12-02', prayer, PrayerStatus.onTime,
              place: PrayerPlace.mosque, takbir: true),
        record('2026-12-01', 'Fajr', PrayerStatus.onTime,
            place: PrayerPlace.home),
        record('2026-12-01', 'Dhuhr', PrayerStatus.qada),
        record('2026-12-01', 'Asr', PrayerStatus.notPrayed),
      ],
      period: PrayerReportPeriod.day,
      selectedDate: DateTime(2026, 12, 2),
      installed: DateTime(2026, 12, 1),
      now: DateTime(2026, 12, 2, 23),
    );

    expect(report.current.expected, 5);
    expect(report.current.completed, 5);
    expect(report.current.mosque, 5);
    expect(report.current.takbir, 5);
    expect(report.previous.completed, 2);
    expect(report.previous.missed, 1);
    expect(report.completionChange, closeTo(.6, .001));
  });

  test('weekly report counts mosque and missed rakats', () {
    final report = PrayerProgressReportCalculator.compare(
      records: [
        record('2026-12-01', 'Dhuhr', PrayerStatus.onTime,
            place: PrayerPlace.mosque, joinedRakats: 3),
        record('2026-12-02', 'Fajr', PrayerStatus.onTime,
            place: PrayerPlace.mosque, joinedRakats: 1),
      ],
      period: PrayerReportPeriod.week,
      selectedDate: DateTime(2026, 12, 2),
      installed: DateTime(2026, 12, 1),
      now: DateTime(2026, 12, 2, 23),
    );

    expect(report.current.expected, 10);
    expect(report.current.mosque, 2);
    expect(report.current.missedRakats, 2);
    expect(report.current.completedByPrayer['Dhuhr'], 1);
    expect(report.current.completedByPrayer['Fajr'], 1);
  });

  test('month report excludes dates before install and after today', () {
    final report = PrayerProgressReportCalculator.compare(
      records: const [],
      period: PrayerReportPeriod.month,
      selectedDate: DateTime(2026, 12, 2),
      installed: DateTime(2026, 12, 1),
      now: DateTime(2026, 12, 2, 12),
    );

    expect(report.current.expected, 10);
    expect(report.current.pending, 10);
    expect(report.previous.expected, 0);
  });

  test('year report calculates only available tracked days', () {
    final report = PrayerProgressReportCalculator.compare(
      records: [
        record('2026-12-01', 'Fajr', PrayerStatus.onTime),
        record('2026-12-02', 'Dhuhr', PrayerStatus.qada),
      ],
      period: PrayerReportPeriod.year,
      selectedDate: DateTime(2026, 12, 2),
      installed: DateTime(2026, 12, 1),
      now: DateTime(2026, 12, 2, 23),
    );

    expect(report.current.expected, 10);
    expect(report.current.completed, 2);
    expect(report.current.completionRate, .2);
    expect(report.previous.expected, 0);
  });
}
