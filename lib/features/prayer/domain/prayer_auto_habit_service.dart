import 'dart:convert';
import 'package:mynamaz_scheduler/features/prayer/domain/models/prayer_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PrayerAutoHabit {
  final String prayerName;
  final PrayerStatus status;
  final PrayerPlace? place;
  final bool takbirEUla;
  final int? joinedRakats;
  final String effectiveFromDate; // YYYY-MM-DD

  const PrayerAutoHabit({
    required this.prayerName,
    required this.status,
    required this.place,
    required this.takbirEUla,
    required this.joinedRakats,
    required this.effectiveFromDate,
  });

  Map<String, dynamic> toJson() => {
        'prayerName': prayerName,
        'status': status.name.toUpperCase(),
        'place': place?.name.toUpperCase(),
        'takbirEUla': takbirEUla,
        'joinedRakats': joinedRakats,
        'effectiveFromDate': effectiveFromDate,
      };

  factory PrayerAutoHabit.fromJson(Map<String, dynamic> json) {
    return PrayerAutoHabit(
      prayerName: json['prayerName'] as String,
      status: PrayerStatus.fromString(json['status'] as String? ?? 'ON_TIME'),
      place: switch (json['place'] as String?) {
        'MOSQUE' => PrayerPlace.mosque,
        'HOME' => PrayerPlace.home,
        _ => null,
      },
      takbirEUla: json['takbirEUla'] as bool? ?? false,
      joinedRakats: json['joinedRakats'] as int?,
      effectiveFromDate: json['effectiveFromDate'] as String? ?? '',
    );
  }
}

class PrayerAutoHabitService {
  static const _prefKey = 'prayer_auto_habits_v1';

  static Future<Map<String, PrayerAutoHabit>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    if (raw == null || raw.isEmpty) return <String, PrayerAutoHabit>{};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in decoded.entries)
          entry.key.toUpperCase():
              PrayerAutoHabit.fromJson(entry.value as Map<String, dynamic>),
      };
    } catch (_) {
      return <String, PrayerAutoHabit>{};
    }
  }

  static Future<void> saveHabit(PrayerAutoHabit habit) async {
    final all = await loadAll();
    all[habit.prayerName.toUpperCase()] = habit;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefKey,
      jsonEncode({
        for (final entry in all.entries) entry.key: entry.value.toJson(),
      }),
    );
  }

  static Future<void> clearHabit(String prayerName) async {
    final all = await loadAll();
    if (all.remove(prayerName.toUpperCase()) == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefKey,
      jsonEncode({
        for (final entry in all.entries) entry.key: entry.value.toJson(),
      }),
    );
  }
}
