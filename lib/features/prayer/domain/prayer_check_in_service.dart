import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mynamaz_scheduler/features/prayer/data/repositories/prayer_repository.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/models/prayer_record.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/prayer_auto_habit_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PendingPrayerCheckIn {
  final String dateIso;
  final String prayer;
  final DateTime time;

  const PendingPrayerCheckIn(this.dateIso, this.prayer, this.time);
}

class PrayerCheckInService {
  static const _installKey = 'prayer_tracking_install_date';
  static const _channel = MethodChannel('com.mynamaz.scheduler/volume');

  static Future<DateTime> _installDate(SharedPreferences prefs) async {
    final saved = prefs.getString(_installKey);
    DateTime? nativeInstallDate;
    try {
      final milliseconds =
          await _channel.invokeMethod<int>('getFirstInstallTime');
      if (milliseconds != null) {
        final installed = DateTime.fromMillisecondsSinceEpoch(milliseconds);
        nativeInstallDate =
            DateTime(installed.year, installed.month, installed.day);
      }
    } catch (_) {}

    final savedDate = saved == null ? null : DateTime.parse(saved);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Android Auto Backup may restore SharedPreferences from an older install.
    // A reinstall has a newer PackageManager firstInstallTime, so use it to
    // prevent restored history from generating old check-in forms.
    final day = switch ((savedDate, nativeInstallDate)) {
      (final saved?, final native?) => native.isAfter(saved) ? native : saved,
      (final saved?, null) => saved,
      (null, final native?) => native,
      (null, null) => today,
    };
    await prefs.setString(_installKey, day.toIso8601String());
    return day;
  }

  static Future<DateTime> installDate() async =>
      _installDate(await SharedPreferences.getInstance());

  static Future<DateTime> _trackingStartDate({
    required DateTime installed,
    required DateTime today,
    required bool hasRecords,
  }) async {
    // Android's first-install time (and SharedPreferences) can survive an app
    // update or be restored during a reinstall. When tracking has never been
    // used, treating that old date as the tracking start creates a large list
    // of prayer check-ins that the user was never asked to record.
    if (!hasRecords && installed.isBefore(today)) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_installKey, today.toIso8601String());
      return today;
    }
    return installed;
  }

  static Future<List<PendingPrayerCheckIn>> load({
    required PrayerRepository repository,
    required double latitude,
    required double longitude,
    required PrayerCalculationSettings settings,
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final records = await repository.getAllPrayerRecords();
    final autoHabits = await PrayerAutoHabitService.loadAll();
    final installed = await _trackingStartDate(
      installed: await installDate(),
      today: today,
      hasRecords: records.isNotEmpty,
    );
    final marked = <String>{
      for (final record in records)
        if (record.status != PrayerStatus.pending)
          '${record.date}_${record.prayerName.toUpperCase()}',
    };
    final pending = <PendingPrayerCheckIn>[];
    for (var day = DateTime(installed.year, installed.month, installed.day);
        !day.isAfter(today);
        day = DateTime(day.year, day.month, day.day + 1)) {
      final dateIso = DateFormat('yyyy-MM-dd').format(day);
      final timings = repository.calculatePrayerTimings(
        latitude: latitude,
        longitude: longitude,
        date: day,
        settings: settings,
      );
      for (final timing in timings) {
        if (timing.time.isAfter(current)) {
          continue;
        }
        if (marked.contains('${dateIso}_${timing.name.toUpperCase()}')) {
          continue;
        }
        final habit = autoHabits[timing.name.toUpperCase()];
        if (habit != null &&
            habit.effectiveFromDate.isNotEmpty &&
            dateIso.compareTo(habit.effectiveFromDate) >= 0) {
          final id = '${dateIso}_${timing.name.toUpperCase()}';
          await repository.savePrayerRecord(PrayerRecord(
            id: id,
            date: dateIso,
            prayerName: timing.name,
            status: habit.status,
            place: habit.status == PrayerStatus.onTime ? habit.place : null,
            takbirEUla: habit.status == PrayerStatus.onTime &&
                habit.place == PrayerPlace.mosque &&
                habit.takbirEUla,
            joinedRakats: habit.status == PrayerStatus.onTime &&
                    habit.place == PrayerPlace.mosque &&
                    !habit.takbirEUla
                ? habit.joinedRakats
                : null,
            updatedAt: current,
          ));
          marked.add(id);
          continue;
        }
        pending.add(PendingPrayerCheckIn(dateIso, timing.name, timing.time));
      }
    }
    return pending;
  }
}
