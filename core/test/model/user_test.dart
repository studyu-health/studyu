import 'package:studyu_core/core.dart';
import 'package:test/test.dart';

void main() {
  test('profiles use the Auth UUID and do not duplicate the email', () {
    final user = StudyUUser.fromJson({
      'id': 'account-id',
      'email': 'legacy@example.com',
      'preferences': <String, dynamic>{},
    });

    expect(user.id, 'account-id');
    expect(user.toJson(), isNot(contains('email')));
    expect(user.primaryKeys, {'id': 'account-id'});
  });

  test('profiles load without an email or legacy preferences', () {
    final user = StudyUUser.fromJson({'id': 'account-id', 'preferences': null});

    expect(user.preferences.dateFormat, isNull);
    expect(user.preferences.timeFormat, isNull);
    expect(user.preferences.pinnedStudies, isEmpty);
    expect(user.preferences.studyFiltering, isEmpty);
    expect(StudyUUser.fromJson({'id': 'account-id'}).id, 'account-id');
  });

  test('serializes date and time preferences', () {
    final preferences = Preferences(
      dateFormat: DateFormatPreference.german,
      timeFormat: TimeFormatPreference.h24,
    );

    final json = preferences.toJson();
    final restored = Preferences.fromJson(json);

    expect(json['date_format'], 'german');
    expect(json['time_format'], 'h24');
    expect(restored.dateFormat, DateFormatPreference.german);
    expect(restored.timeFormat, TimeFormatPreference.h24);
  });

  test('legacy language is ignored and not serialized back to profiles', () {
    final preferences = Preferences.fromJson({'lang': 'de'});
    expect(preferences.toJson(), isNot(contains('lang')));
  });

  test('omits unset date and time preferences', () {
    final json = Preferences().toJson();

    expect(json, isNot(contains('date_format')));
    expect(json, isNot(contains('time_format')));
  });
}
