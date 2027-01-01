import 'backup_error.dart';

class BackupPreference {
  final String type;
  final Object value;

  const BackupPreference._(this.type, this.value);

  static BackupPreference fromValue(Object value) {
    return switch (value) {
      String() => BackupPreference._('string', value),
      bool() => BackupPreference._('bool', value),
      int() => BackupPreference._('int', value),
      double() when value.isFinite => BackupPreference._('double', value),
      // Windows and Linux keep every preference in one JSON file, so a stored
      // string list is decoded as List<dynamic>; the element type is all that
      // matters here.
      final List<Object?> items when items.every((item) => item is String) =>
        BackupPreference._(
          'string_list',
          List<String>.unmodifiable(items.cast<String>()),
        ),
      _ => throw const SettingsBackupException(
        SettingsBackupErrorCode.unsupportedFieldType,
      ),
    };
  }

  factory BackupPreference.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const SettingsBackupException(
        SettingsBackupErrorCode.invalidFieldFormat,
      );
    }
    final value = raw['value'];
    final type = raw['type'];
    final Object typed = switch (type) {
      'string' when value is String => value,
      'bool' when value is bool => value,
      'int' when value is int => value,
      'double' when value is num && value.isFinite => value.toDouble(),
      'string_list'
          when value is List && value.every((item) => item is String) =>
        List<String>.unmodifiable(value.whereType<String>()),
      _ => throw const SettingsBackupException(
        SettingsBackupErrorCode.unsupportedFieldType,
      ),
    };
    return fromValue(typed);
  }

  Map<String, Object> toJson() => {'type': type, 'value': value};
}
