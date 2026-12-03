import 'dart:io';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../config/app_config.dart';
import 'cloud_backup_service.dart';

const _taskName = 'namaz_midnight_cloud_backup';

@pragma('vm:entry-point')
void namazCloudBackupDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != _taskName) return true;
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    if (!AppConfig.hasSupabaseConfig) return true;
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
      );
      await CloudBackupService().automaticUploadIfDue();
      return true;
    } catch (_) {
      return false;
    }
  });
}

Future<void> scheduleNamazMidnightBackup() async {
  if (!Platform.isAndroid) return;
  await Workmanager().initialize(namazCloudBackupDispatcher);
  final now = DateTime.now();
  final nextMidnight = DateTime(now.year, now.month, now.day + 1);
  await Workmanager().registerPeriodicTask(
    _taskName,
    _taskName,
    frequency: const Duration(days: 1),
    initialDelay: nextMidnight.difference(now),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );
}
