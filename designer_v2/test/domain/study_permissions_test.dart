import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const member = User(
    id: 'member',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '',
  );
  const owner = User(
    id: 'owner',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '',
  );
  final translations = AppLocalizationsEn();

  setUpAll(() => AppTranslation.setForTesting(translations));

  test(
    'private design and participant tools require the relevant permission',
    () {
      final study = Study('study', owner.id);

      expect(study.canViewDesign(member), isFalse);
      expect(study.canPreview(member), isFalse);
      expect(study.canManageInvites(member), isFalse);
      expect(study.canMonitor(member), isFalse);
      expect(study.canAnalyze(member), isFalse);

      expect(study.canViewDesign(owner), isTrue);
      expect(study.canPreview(owner), isTrue);
      expect(study.canManageInvites(owner), isTrue);
      expect(study.canMonitor(owner), isTrue);
      expect(study.canAnalyze(owner), isTrue);
      expect(
        StudyActionType.manageAccess.string,
        translations.study_manage_access,
      );
    },
  );

  test('delegated recruitment and monitoring permissions are independent', () {
    final study = Study('study', owner.id)
      ..membership = const StudyMembership(
        role: StudyMembershipRole.viewer,
        manageInvites: true,
        monitorProgress: false,
      );

    expect(study.canViewDesign(member), isTrue);
    expect(study.canPreview(member), isTrue);
    expect(study.canManageInvites(member), isTrue);
    expect(study.canMonitor(member), isFalse);
    expect(study.canAnalyze(member), isFalse);

    study.membership = const StudyMembership(
      role: StudyMembershipRole.editor,
      manageInvites: false,
      monitorProgress: true,
    );

    expect(study.canManageInvites(member), isFalse);
    expect(study.canMonitor(member), isTrue);
    expect(study.canAnalyze(member), isFalse);
  });

  test('public design and public results grant different access', () {
    final study = Study('study', owner.id)..registryPublished = true;

    expect(study.canViewDesign(member), isTrue);
    expect(study.canPreview(member), isTrue);
    expect(study.canMonitor(member), isFalse);
    expect(study.canAnalyze(member), isFalse);

    study
      ..registryPublished = false
      ..resultSharing = ResultSharing.public;

    expect(study.canViewDesign(member), isTrue);
    expect(study.canPreview(member), isTrue);
    expect(study.canManageInvites(member), isFalse);
    expect(study.canMonitor(member), isTrue);
    expect(study.canAnalyze(member), isTrue);
  });

  test('local study copies can preserve or reset membership metadata', () {
    const membership = StudyMembership(
      role: StudyMembershipRole.editor,
      manageInvites: true,
      monitorProgress: false,
    );
    final source = Study('study', owner.id)..membership = membership;
    final copy = Study.fromJson(source.toJson());

    expect(copy.membership, isNull);
    copy.copyJsonIgnoredAttributes(from: source);
    expect(copy.membership, membership);
    copy.resetJsonIgnoredAttributes();
    expect(copy.membership, isNull);
    expect(source.membership, membership);
  });
}
