import 'package:studyu_core/core.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

User _user(String id, {String? email}) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: DateTime.utc(2024).toIso8601String(),
  email: email,
);

void main() {
  test('only the owner UUID grants editing permission', () {
    final study = Study('study', 'owner');

    expect(study.canEdit(_user('owner', email: 'old@example.com')), isTrue);
    expect(study.canEdit(_user('owner', email: 'new@example.com')), isTrue);
    expect(study.canEdit(_user('owner')), isTrue);
    expect(study.canEdit(_user('other', email: 'old@example.com')), isFalse);
    expect(study.canEdit(null), isFalse);
  });

  test('public study visibility does not grant editing permission', () {
    final study = Study('study', 'owner')
      ..status = StudyStatus.running
      ..registryPublished = true
      ..resultSharing = ResultSharing.public;

    expect(study.canEdit(_user('other')), isFalse);
    expect(study.canEdit(null), isFalse);
  });

  test('legacy collaborator data cannot grant permission or be saved', () {
    final study = Study.fromJson({
      'id': 'study',
      'user_id': 'owner',
      'participation': 'invite',
      'result_sharing': 'private',
      'status': 'draft',
      'collaborator_emails': ['collaborator@example.com'],
    });

    expect(
      study.canEdit(_user('other', email: 'collaborator@example.com')),
      isFalse,
    );
    expect(study.toJson(), isNot(contains('collaborator_emails')));
    expect(study.userId, 'owner');
  });
}
