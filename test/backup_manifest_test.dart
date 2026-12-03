import 'package:flutter_test/flutter_test.dart';
import 'package:mynamaz_scheduler/core/backup/backup_manifest.dart';

void main() {
  test('manifest round trips supported Namaz backup metadata', () {
    const manifest = BackupManifest(
      schemaVersion: 1,
      createdAt: '2026-12-02T12:00:00Z',
      databaseChecksum: 'abc123',
      databaseVersion: 3,
    );
    final restored = BackupManifest.fromJson(manifest.toJson());
    expect(restored.schemaVersion, 1);
    expect(restored.databaseChecksum, 'abc123');
    expect(restored.databaseVersion, 3);
  });

  test('manifest rejects another application backup', () {
    expect(
      () => BackupManifest.fromJson({
        'schemaVersion': 1,
        'appId': 'favorite_dua',
        'packageName': 'com.myfavourite.duas',
      }),
      throwsFormatException,
    );
  });
}
