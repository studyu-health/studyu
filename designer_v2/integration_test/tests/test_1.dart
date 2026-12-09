import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/src/custom_finders/patrol_tester.dart';
import 'package:studyu_core/src/env/env.dart' as env;
import 'package:studyu_designer_v2/common_views/icon_picker.dart';
import 'package:supabase/supabase.dart';

import '../mockup/mockup_studies.dart';
import '../test_log.dart';
import 'study_base_test.dart';

class Test1.go(PatrolTester $) extends StudyBaseTest {
  this : super.go($, MockupStudies.study1);

  static const _editorEmail = String.fromEnvironment('STUDYU_E2E_EDITOR_EMAIL');
  static const _editorPassword = String.fromEnvironment(
    'STUDYU_E2E_EDITOR_PASSWORD',
  );

  @override
  Future<void> execute(String email, String password) async {
    if (randomTest) {
      await _step(
        'sign up: navigate',
        () => authRobot.navigateToSignUpScreen(),
      );
      await _step('sign up: enter email', () => authRobot.enterEmail(email));
      await _step(
        'sign up: enter password',
        () => authRobot.enterPassword(password),
      );
      await _step(
        'sign up: confirm password',
        () => authRobot.enterPasswordConfirmation(password),
      );
      await _step('sign up: accept terms', authRobot.tapTermsCheckbox);
      await _step('sign up: submit', authRobot.tapSignUpButton);
      await _step('sign up: sign out', studiesRobot.tapSignOutButton);
    }

    await _step('sign in: enter email', () => authRobot.enterEmail(email));
    await _step(
      'sign in: enter password',
      () => authRobot.enterPassword(password),
    );
    await _step('sign in: submit', authRobot.tapSignInButton);

    await _step('init controller from current user', () async {
      await studiesRobot.waitForStudiesScreen();
      await controller.init(env.client.auth.currentUser!.id);
    });

    await _step('create study: tap new study', studiesRobot.tapNewStudyButton);
    await _step('create study: fill title', controller.fillTitle);
    await _step(
      'create study: open left drawer',
      studyDesignRobot.tapLeftDrawerButton,
    );
    await _step(
      'create study: return to my studies',
      studyDesignRobot.tapMyStudiesButton,
    );

    await _step(
      'draft study: open existing draft',
      studiesRobot.tapOnExistingStudy,
    );
    await _step('draft study: verify title saved before leaving', () async {
      await $(MockupStudies.study.title).waitUntilVisible();
    });
    if (_editorEmail.isEmpty != _editorPassword.isEmpty) {
      throw StateError('Set both Designer editor test account credentials.');
    }
    if (_editorEmail.isNotEmpty) {
      await _step(
        'draft study: receive a live collaborator edit',
        _verifyLiveTitle,
      );
    }
    await _step('draft study: fill info page', controller.fillInfoPage);
    final studyIcon = IconPack.resolveIconByName(mockStudyIconName);
    if (studyIcon == null) {
      throw StateError('The configured study test icon is unavailable.');
    }
    await _step(
      'draft study: select study icon',
      () => studyDesignRobot.selectStudyIcon(studyIcon),
    );
    await _step(
      'draft study: navigate participation screen',
      studyDesignRobot.navigateToParticipationScreen,
    );
    await _step(
      'draft study: navigate interventions screen',
      studyDesignRobot.navigateToInterventionsScreen,
    );
    await _step(
      'draft study: fill first intervention',
      () => controller.fillInterventions(
        (interventionList) => [interventionList.first],
      ),
    );
    await _step(
      'draft study: fill second intervention',
      () => controller.fillInterventions(
        (interventionList) => [interventionList.last],
      ),
    );
    await _step(
      'draft study: navigate measurements screen',
      studyDesignRobot.navigateToMeasurementsScreen,
    );
    await _step(
      'draft study: fill observations',
      () => controller.fillObservations((observationList) => observationList),
    );

    await _step(
      'publish study: verify publish button enabled',
      studyDesignRobot.waitForPublishButtonEnabled,
    );
    await _step(
      'publish study: tap publish button',
      studyDesignRobot.tapPublishButton,
    );
    await _step(
      'publish study: verify confirmation dialog',
      studyDesignRobot.waitForPublishConfirmationDialog,
    );
    await _step(
      'publish study: confirm publish',
      studyDesignRobot.tapConfirmPublishButton,
    );
    await _step(
      'publish study: skip follow-up',
      studyDesignRobot.tapSkipForNowButton,
    );
    await _step(
      'publish study: validate live status',
      studyDesignRobot.validateStudyPublished,
    );
    await _step(
      'publish study: open left drawer',
      studyDesignRobot.tapLeftDrawerButton,
    );
    await _step(
      'publish study: return to my studies',
      studyDesignRobot.tapMyStudiesButton,
    );
  }

  Future<void> _verifyLiveTitle() async {
    const collaboratorTitle = 'Title from a collaborator';
    final owner = env.client;
    final ownerId = owner.auth.currentUser!.id;
    final study = await owner
        .from('study')
        .select('id, title')
        .eq('user_id', ownerId)
        .eq('status', 'draft')
        .single();
    final studyId = study['id'] as String;
    final originalTitle = study['title'] as String;
    expect(originalTitle, MockupStudies.study.title);

    final ownerUrl = Uri.parse(env.supabaseUrl);
    final editorHost = switch (ownerUrl.host) {
      '127.0.0.1' => 'localhost',
      'localhost' => '127.0.0.1',
      _ => throw StateError('Use a local Supabase stack for this test.'),
    };
    // Supabase shares browser sessions by host. Give the editor its own session.
    final editor = SupabaseClient(
      ownerUrl.replace(host: editorHost).toString(),
      env.supabaseAnonKey,
    );
    try {
      final session = await editor.auth.signInWithPassword(
        email: _editorEmail,
        password: _editorPassword,
      );
      expect(owner.auth.currentUser?.id, ownerId);
      final membership = await owner
          .from('study_membership')
          .select('role')
          .eq('study_id', studyId)
          .eq('account_id', session.user!.id)
          .maybeSingle();
      expect(
        membership?['role'],
        'editor',
        reason: 'Seed editor access for the test draft.',
      );

      Future<void> saveTitle(String title) async {
        final snapshot = await editor.rpc<Map<String, dynamic>>(
          'get_realtime_study_design',
          params: {'study_uuid': studyId},
        );
        final design = snapshot['design'] as Map<String, dynamic>;
        final saved = await editor.rpc<Map<String, dynamic>>(
          'save_realtime_study_design',
          params: {
            'study_uuid': studyId,
            'base_design': design,
            'edited_design': {...design, 'title': title},
          },
        );
        expect(saved['conflict'], false);
      }

      await saveTitle(collaboratorTitle);
      await $(collaboratorTitle).waitUntilVisible();
      await saveTitle(originalTitle);
      await $(originalTitle).waitUntilVisible();
      expect(owner.auth.currentUser?.id, ownerId);
    } finally {
      await editor.dispose();
    }
  }

  Future<T> _step<T>(String name, Future<T> Function() action) async {
    final result = await runLoggedStep(name, action);
    _drainFrameworkExceptions(name);
    return result;
  }

  void _drainFrameworkExceptions(String afterStep) {
    Object? firstException;
    Object? exception;
    while ((exception = $.tester.takeException()) != null) {
      firstException ??= exception;
      markTestStep(
        'taken-framework-exception',
        'after $afterStep',
        error: exception,
      );
    }

    if (firstException != null) {
      throw TestFailure(
        'Flutter framework exception after $afterStep: $firstException',
      );
    }
  }
}
