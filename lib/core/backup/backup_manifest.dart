class BackupManifest {
  static const currentSchemaVersion = 1;
  static const appId = 'namaz';
  static const packageName = 'com.mynamaz.scheduler';

  final int schemaVersion;
  final String createdAt;
  final String databaseChecksum;
  final int databaseVersion;

  const BackupManifest({
    required this.schemaVersion,
    required this.createdAt,
    required this.databaseChecksum,
    required this.databaseVersion,
  });

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'appId': appId,
        'packageName': packageName,
        'createdAt': createdAt,
        'databaseChecksum': databaseChecksum,
        'databaseVersion': databaseVersion,
      };

  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    if (json['appId'] != appId || json['packageName'] != packageName) {
      throw const FormatException('This backup belongs to a different app.');
    }
    final schema = (json['schemaVersion'] as num?)?.toInt() ?? 0;
    if (schema < 1 || schema > currentSchemaVersion) {
      throw const FormatException('Unsupported backup version.');
    }
    return BackupManifest(
      schemaVersion: schema,
      createdAt: json['createdAt'] as String? ?? '',
      databaseChecksum: json['databaseChecksum'] as String? ?? '',
      databaseVersion: (json['databaseVersion'] as num?)?.toInt() ?? 0,
    );
  }
}
