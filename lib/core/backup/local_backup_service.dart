import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:mynamaz_scheduler/core/backup/backup_manifest.dart';
import 'package:mynamaz_scheduler/core/database/app_database.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalBackupService {
  static const _databaseEntry = 'database/mynamaz_scheduler.db';
  static const _preferencesEntry = 'preferences/app_preferences.json';
  static const _manifestEntry = 'manifest.json';

  static bool _isSafePreference(String key) {
    final normalized = key.toLowerCase();
    return !normalized.contains('token') &&
        !normalized.contains('session') &&
        !normalized.contains('secret') &&
        !normalized.contains('supabase') &&
        !normalized.contains('purchase') &&
        !normalized.contains('subscription') &&
        !normalized.contains('entitlement') &&
        !normalized.startsWith('auth_');
  }

  Future<Uint8List> createLocalBytes() => _createBytes(useZip: false);

  Future<Uint8List> createCloudZipBytes() => _createBytes(useZip: true);

  Future<Uint8List> _createBytes({required bool useZip}) async {
    final database = await AppDatabase.instance.database;
    await database.rawQuery('PRAGMA wal_checkpoint(FULL)');
    final databaseBytes = await File(database.path).readAsBytes();
    final preferences = await SharedPreferences.getInstance();
    final values = <String, dynamic>{};
    for (final key in preferences.getKeys()) {
      if (_isSafePreference(key)) values[key] = preferences.get(key);
    }

    final versionRows = await database.rawQuery('PRAGMA user_version');
    final databaseVersion =
        (versionRows.firstOrNull?['user_version'] as num?)?.toInt() ?? 0;
    final manifest = BackupManifest(
      schemaVersion: BackupManifest.currentSchemaVersion,
      createdAt: DateTime.now().toUtc().toIso8601String(),
      databaseChecksum: sha256.convert(databaseBytes).toString(),
      databaseVersion: databaseVersion,
    );
    final manifestBytes = utf8.encode(jsonEncode(manifest.toJson()));
    final preferenceBytes = utf8.encode(jsonEncode(values));
    final archive = Archive()
      ..addFile(ArchiveFile(
        _manifestEntry,
        manifestBytes.length,
        manifestBytes,
      ))
      ..addFile(ArchiveFile(
        _databaseEntry,
        databaseBytes.length,
        databaseBytes,
      ))
      ..addFile(ArchiveFile(
        _preferencesEntry,
        preferenceBytes.length,
        preferenceBytes,
      ));
    return Uint8List.fromList(
      useZip ? ZipEncoder().encode(archive) : TarEncoder().encode(archive),
    );
  }

  Future<File> createFile() async {
    final bytes = await createLocalBytes();
    final directory = await getTemporaryDirectory();
    final stamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final file = File(p.join(directory.path, 'namaz_backup_$stamp.bin'));
    return file.writeAsBytes(bytes, flush: true);
  }

  Future<void> shareBackup() async {
    final file = await createFile();
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/octet-stream')],
      text: 'My Namaz Scheduler local backup',
    ));
  }

  Future<bool> pickAndRestore() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['bin'],
    );
    if (result.isEmpty) return false;
    final picked = result.single;
    final path = picked.path;
    if (path == null) throw const FormatException('Could not read backup.');
    final bytes = await File(path).readAsBytes();
    await restoreBytes(bytes, isZip: false);
    return true;
  }

  Future<void> restoreBytes(List<int> backupBytes, {required bool isZip}) async {
    final archive = isZip
        ? ZipDecoder().decodeBytes(backupBytes, verify: true)
        : TarDecoder().decodeBytes(backupBytes);
    ArchiveFile requiredFile(String name) {
      return archive.files.firstWhere(
        (file) => file.isFile && file.name == name,
        orElse: () => throw FormatException('Backup is missing $name.'),
      );
    }

    final manifestJson = jsonDecode(
      utf8.decode(requiredFile(_manifestEntry).content as List<int>),
    ) as Map<String, dynamic>;
    final manifest = BackupManifest.fromJson(manifestJson);
    final databaseBytes =
        Uint8List.fromList(requiredFile(_databaseEntry).content as List<int>);
    if (sha256.convert(databaseBytes).toString() != manifest.databaseChecksum) {
      throw const FormatException('Backup database checksum failed.');
    }
    final preferenceJson = jsonDecode(
      utf8.decode(requiredFile(_preferencesEntry).content as List<int>),
    ) as Map<String, dynamic>;

    final currentDatabase = await AppDatabase.instance.database;
    final databasePath = currentDatabase.path;
    final safetyPath = '$databasePath.before_restore';
    await currentDatabase.rawQuery('PRAGMA wal_checkpoint(FULL)');
    await File(databasePath).copy(safetyPath);
    await AppDatabase.instance.close();
    try {
      await File(databasePath).writeAsBytes(databaseBytes, flush: true);
      await _restorePreferences(preferenceJson);
      await AppDatabase.instance.database;
    } catch (_) {
      await File(safetyPath).copy(databasePath);
      await AppDatabase.instance.database;
      rethrow;
    }
  }

  Future<void> _restorePreferences(Map<String, dynamic> values) async {
    final preferences = await SharedPreferences.getInstance();
    for (final entry in values.entries) {
      if (!_isSafePreference(entry.key)) continue;
      final value = entry.value;
      if (value is bool) await preferences.setBool(entry.key, value);
      if (value is int) await preferences.setInt(entry.key, value);
      if (value is double) await preferences.setDouble(entry.key, value);
      if (value is String) await preferences.setString(entry.key, value);
      if (value is List) {
        await preferences.setStringList(
          entry.key,
          value.whereType<String>().toList(),
        );
      }
    }
  }
}
