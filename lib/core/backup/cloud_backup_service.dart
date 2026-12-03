import 'dart:typed_data';

import 'package:mynamaz_scheduler/core/auth/auth_repository.dart';
import 'package:mynamaz_scheduler/core/backup/local_backup_service.dart';
import 'package:mynamaz_scheduler/core/config/app_config.dart';
import 'package:mynamaz_scheduler/core/subscription/subscription_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CloudBackupService {
  static const bucket = 'user-backups';
  static const appId = 'namaz';

  final LocalBackupService local;
  final SubscriptionService subscriptions;

  CloudBackupService({
    LocalBackupService? local,
    SubscriptionService? subscriptions,
  })  : local = local ?? LocalBackupService(),
        subscriptions = subscriptions ?? SubscriptionService();

  SupabaseClient get _client {
    if (!AppConfig.hasSupabaseConfig) {
      throw StateError('Cloud backup is not configured for this build.');
    }
    return Supabase.instance.client;
  }

  String _initializedKey(String userId) =>
      'cloud_backup_initialized_${userId}_$appId';

  Future<String> upload() async {
    final user = AuthRepository.instance.currentUser;
    if (user == null) throw StateError('Sign in with Google first.');
    final entitlement = await subscriptions.entitlement();
    if (!entitlement.active) {
      throw StateError('An active monthly or yearly subscription is required.');
    }
    final bytes = await local.createCloudZipBytes();
    final path = '${user.id}/$appId/latest.zip';
    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'application/zip',
          ),
        );
    await _client.from('app_backups').upsert({
      'user_id': user.id,
      'app_id': appId,
      'storage_path': path,
      'size_bytes': bytes.length,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,app_id');
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_initializedKey(user.id), true);
    return 'Cloud backup saved.';
  }

  Future<String> restore() async {
    final user = AuthRepository.instance.currentUser;
    if (user == null) throw StateError('Sign in with Google first.');
    final entitlement = await subscriptions.entitlement();
    if (!entitlement.active) {
      throw StateError('An active monthly or yearly subscription is required.');
    }
    final bytes = await _client.storage
        .from(bucket)
        .download('${user.id}/$appId/latest.zip');
    await local.restoreBytes(Uint8List.fromList(bytes), isZip: true);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_initializedKey(user.id), true);
    return 'Cloud backup restored. Restart the app to refresh every screen.';
  }

  Future<String?> automaticUploadIfDue() async {
    final user = AuthRepository.instance.currentUser;
    if (user == null) return null;
    final entitlement = await subscriptions.entitlement();
    if (!entitlement.active) return null;
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_initializedKey(user.id)) != true) return null;
    final key = 'cloud_backup_last_auto_${user.id}_$appId';
    final last = DateTime.tryParse(preferences.getString(key) ?? '');
    final now = DateTime.now();
    final localLast = last?.toLocal();
    if (localLast != null &&
        localLast.year == now.year &&
        localLast.month == now.month &&
        localLast.day == now.day) {
      return null;
    }
    final result = await upload();
    await preferences.setString(key, DateTime.now().toUtc().toIso8601String());
    return result;
  }
}
