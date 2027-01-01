import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_document.dart';
import 'package:kira/backup/backup_error.dart';
import 'package:kira/backup/backup_validation.dart';

Matcher _throwsBackupError(SettingsBackupErrorCode code) =>
    throwsA(isA<SettingsBackupException>().having((e) => e.code, 'code', code));

void main() {
  test('integer JSON numbers keep the declared double type', () {
    final preference = BackupPreference.fromJson({
      'type': 'double',
      'value': 2,
    });
    expect(preference.value, isA<double>());
    expect(preference.toJson(), {'type': 'double', 'value': 2.0});
  });

  test('capture and parsing both freeze a typed copy of string lists', () {
    final items = <Object?>['b', 'a', 'b'];
    final captured = BackupPreference.fromValue(items);
    final parsed = BackupPreference.fromJson({
      'type': 'string_list',
      'value': items,
    });
    items.clear();

    for (final preference in [captured, parsed]) {
      expect(preference.type, 'string_list');
      final value = preference.value;
      if (value is! List<String>) fail('Expected a typed string list');
      expect(value, ['b', 'a', 'b']);
      expect(() => value[0] = 'changed', throwsUnsupportedError);
    }
  });

  test('invalid containers and unsupported values retain distinct errors', () {
    expect(
      () => BackupPreference.fromJson(null),
      _throwsBackupError(SettingsBackupErrorCode.invalidFieldFormat),
    );
    final unsupported = _throwsBackupError(
      SettingsBackupErrorCode.unsupportedFieldType,
    );
    for (final value in [
      double.nan,
      double.infinity,
      <Object?>['a', null],
    ]) {
      expect(() => BackupPreference.fromValue(value), unsupported);
    }
    expect(
      () => BackupPreference.fromJson({'type': 'int', 'value': 2.5}),
      unsupported,
    );
  });

  test('record validation accepts preferences from the document API', () {
    final preferences = {
      'ai_providers': BackupPreference.fromValue('[{"id":"local"}]'),
      'ai_active_provider': BackupPreference.fromValue('local'),
    };
    validateBackupRecords(preferences);
    expect(hasValidAiProviderReference(preferences), isTrue);
    preferences['ai_active_provider'] = BackupPreference.fromValue('missing');
    expect(hasValidAiProviderReference(preferences), isFalse);
  });
}
