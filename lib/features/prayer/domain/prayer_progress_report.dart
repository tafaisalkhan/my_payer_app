import 'package:intl/intl.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/models/prayer_record.dart';

enum PrayerReportPeriod { day, week, month, year }

class PrayerReportSummary {
  final DateTime start;
  final DateTime end;
  final int expected;
  final int onTime;
  final int qada;
  final int missed;
  final int mosque;
  final int home;
  final int takbir;
  final int missedRakats;
  final Map<String, int> completedByPrayer;
  final Map<String, int> expectedByPrayer;
  final Map<String, int> completedByDay;

  const PrayerReportSummary({
    required this.start,
    required this.end,
    required this.expected,
    required this.onTime,
    required this.qada,
    required this.missed,
    required this.mosque,
    required this.home,
    required this.takbir,
    required this.missedRakats,
    required this.completedByPrayer,
    required this.expectedByPrayer,
    required this.completedByDay,
  });

  int get completed => onTime + qada;
  int get checkedIn => onTime + qada + missed;
  int get pending => (expected - checkedIn).clamp(0, expected);
  double get completionRate => expected == 0 ? 0 : completed / expected;
  double get onTimeRate => expected == 0 ? 0 : onTime / expected;
  double get mosqueRate => onTime == 0 ? 0 : mosque / onTime;
  double get takbirRate => mosque == 0 ? 0 : takbir / mosque;
}

class PrayerProgressComparison {
  final PrayerReportPeriod period;
  final PrayerReportSummary current;
  final PrayerReportSummary previous;

  const PrayerProgressComparison({
    required this.period,
    required this.current,
    required this.previous,
  });

  double get completionChange =>
      current.completionRate - previous.completionRate;

  String get encouragement {
    if (current.expected == 0) {
      return 'Prayer tracking has not started for this period.';
    }
    if (current.completed == current.expected) {
      return 'MashaAllah! Every prayer in this period is complete.';
    }
    if (previous.expected > 0 && completionChange >= .1) {
      return 'Good work! Your completion improved by ${_percent(completionChange)}.';
    }
    if (previous.expected > 0 && completionChange <= -.1) {
      return 'A fresh start is always possible. Focus on the next prayer.';
    }
    if (current.pending > 0) {
      return '${current.pending} ${current.pending == 1 ? 'prayer is' : 'prayers are'} still awaiting check-in.';
    }
    if (current.missed > 0) {
      return 'Keep going gently—small, consistent steps build a strong routine.';
    }
    return 'You are maintaining a steady prayer routine. Keep it up!';
  }

  static String _percent(double value) => '${(value.abs() * 100).round()}%';
}

class PrayerProgressReportCalculator {
  static const prayerNames = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];

  static PrayerProgressComparison compare({
    required List<PrayerRecord> records,
    required PrayerReportPeriod period,
    required DateTime selectedDate,
    required DateTime installed,
    DateTime? now,
  }) {
    final today = _dateOnly(now ?? DateTime.now());
    final selected =
        _dateOnly(selectedDate.isAfter(today) ? today : selectedDate);
    final (start, end) = _range(period, selected);
    final (previousStart, previousEnd) = _previousRange(period, start);
    return PrayerProgressComparison(
      period: period,
      current: _summarize(records, start, end, installed, today),
      previous:
          _summarize(records, previousStart, previousEnd, installed, today),
    );
  }

  static (DateTime, DateTime) _range(
      PrayerReportPeriod period, DateTime selected) {
    return switch (period) {
      PrayerReportPeriod.day => (selected, selected),
      PrayerReportPeriod.week => (
          selected.subtract(Duration(days: selected.weekday - 1)),
          selected.add(Duration(days: 7 - selected.weekday)),
        ),
      PrayerReportPeriod.month => (
          DateTime(selected.year, selected.month, 1),
          DateTime(selected.year, selected.month + 1, 0),
        ),
      PrayerReportPeriod.year => (
          DateTime(selected.year, 1, 1),
          DateTime(selected.year, 12, 31),
        ),
    };
  }

  static (DateTime, DateTime) _previousRange(
      PrayerReportPeriod period, DateTime currentStart) {
    return switch (period) {
      PrayerReportPeriod.day => (
          currentStart.subtract(const Duration(days: 1)),
          currentStart.subtract(const Duration(days: 1)),
        ),
      PrayerReportPeriod.week => (
          currentStart.subtract(const Duration(days: 7)),
          currentStart.subtract(const Duration(days: 1)),
        ),
      PrayerReportPeriod.month => (
          DateTime(currentStart.year, currentStart.month - 1, 1),
          DateTime(currentStart.year, currentStart.month, 0),
        ),
      PrayerReportPeriod.year => (
          DateTime(currentStart.year - 1, 1, 1),
          DateTime(currentStart.year - 1, 12, 31),
        ),
    };
  }

  static PrayerReportSummary _summarize(
    List<PrayerRecord> allRecords,
    DateTime requestedStart,
    DateTime requestedEnd,
    DateTime installed,
    DateTime today,
  ) {
    final installDay = _dateOnly(installed);
    final start =
        requestedStart.isBefore(installDay) ? installDay : requestedStart;
    final end = requestedEnd.isAfter(today) ? today : requestedEnd;
    final hasDays = !start.isAfter(end);
    final trackedDays = hasDays ? end.difference(start).inDays + 1 : 0;
    final startIso = DateFormat('yyyy-MM-dd').format(start);
    final endIso = DateFormat('yyyy-MM-dd').format(end);
    final records = hasDays
        ? allRecords.where((r) =>
            r.date.compareTo(startIso) >= 0 && r.date.compareTo(endIso) <= 0)
        : const <PrayerRecord>[];

    var onTime = 0, qada = 0, missed = 0, mosque = 0, home = 0;
    var takbir = 0, missedRakats = 0;
    final byPrayer = {for (final name in prayerNames) name: 0};
    final expectedByPrayer = {
      for (final name in prayerNames) name: trackedDays
    };
    final byDay = <String, int>{};

    for (final record in records) {
      final completed = record.status == PrayerStatus.onTime ||
          record.status == PrayerStatus.qada;
      if (record.status == PrayerStatus.onTime) onTime++;
      if (record.status == PrayerStatus.qada) qada++;
      if (record.status == PrayerStatus.notPrayed) missed++;
      if (record.place == PrayerPlace.mosque) mosque++;
      if (record.place == PrayerPlace.home) home++;
      if (record.takbirEUla) takbir++;
      if (record.place == PrayerPlace.mosque && record.joinedRakats != null) {
        missedRakats += (PrayerRecord.fardRakatCount(record.prayerName) -
                record.joinedRakats!)
            .clamp(0, 4);
      }
      if (completed) {
        final canonical = prayerNames.cast<String?>().firstWhere(
              (name) => name!.toLowerCase() == record.prayerName.toLowerCase(),
              orElse: () => null,
            );
        if (canonical != null) byPrayer[canonical] = byPrayer[canonical]! + 1;
        byDay.update(record.date, (value) => value + 1, ifAbsent: () => 1);
      }
    }

    return PrayerReportSummary(
      start: start,
      end: end,
      expected: trackedDays * prayerNames.length,
      onTime: onTime,
      qada: qada,
      missed: missed,
      mosque: mosque,
      home: home,
      takbir: takbir,
      missedRakats: missedRakats,
      completedByPrayer: byPrayer,
      expectedByPrayer: expectedByPrayer,
      completedByDay: byDay,
    );
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}
