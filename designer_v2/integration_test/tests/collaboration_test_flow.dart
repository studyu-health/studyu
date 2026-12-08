import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_core/env.dart' as env;
import 'package:studyu_designer_v2/features/app.dart';
import 'package:studyu_designer_v2/features/dashboard/dashboard_navigation.dart';
import 'package:studyu_designer_v2/features/dashboard/dashboard_scaffold.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/routing/router_intent.dart';
import 'package:uuid/uuid.dart';

import '../test_log.dart';

Future<void> testCollaboration(PatrolTester $) async {
  final client = env.client;
  final suffix = const Uuid().v4();
  final ownerEmail = 'activity-owner-$suffix@studyu.health';
  final memberEmail = 'activity-member-$suffix@studyu.health';
  const password = 'activity-test-password';
  const title = 'Private collaboration test study';
  await client.auth.signOut();
  final member = await client.auth.signUp(
    email: memberEmail,
    password: password,
  );
  await client.auth.signOut();
  final owner = await client.auth.signUp(email: ownerEmail, password: password);
  final study = Study.withId(owner.user!.id)..title = title;
  await client.from('study').insert(study.toJson());
  addTearDown(() => client.auth.signOut());

  await $.tester.pumpWidget(
    ProviderScope(
      overrides: [
        dashboardDispatchProvider.overrideWith(
          (ref) =>
              (studyId) => ref
                  .read(routerProvider)
                  .dispatch(RoutingIntents.studyEdit(studyId)),
        ),
        dashboardMyStudiesDispatchProvider.overrideWith(
          (ref) =>
              () => ref.read(routerProvider).dispatch(RoutingIntents.studies),
        ),
      ],
      child: const ExcludeSemantics(child: App()),
    ),
  );
  Future<void> navigate(RoutingIntent intent) async {
    final container = ProviderScope.containerOf(
      $.tester.element(find.byType(App)),
    );
    container.read(routerProvider).dispatch(intent);
    await $.pumpAndSettle();
  }

  Future<void> signIn(String email) async {
    await client.auth.signOut();
    await $(tr.action_button_login).waitUntilVisible();
    await client.auth.signInWithPassword(email: email, password: password);
    await $(DashboardScaffold).waitUntilVisible();
  }

  Future<void> openStudyMenu() async {
    await $(find.byKey(ValueKey('study_row_actions_${study.id}'))).tap();
  }

  Future<void> openInbox() async {
    final notifications = find.text(tr.collaboration_notifications);
    if (!$.tester.any(notifications.hitTestable())) {
      await $(
        find.byTooltip(
          MaterialLocalizations.of(
            $.tester.element(find.byType(DashboardScaffold)),
          ).openAppDrawerTooltip,
        ),
      ).tap();
    }
    await $(notifications).tap();
  }

  Future<void> closeInbox() async {
    final dialog = find.byType(Dialog);
    final context = $.tester.element(dialog);
    await $(
      find.descendant(
        of: dialog,
        matching: find.text(MaterialLocalizations.of(context).closeButtonLabel),
      ),
    ).tap();
  }

  await runLoggedStep('Owner grants study access', () async {
    await $(DashboardScaffold).waitUntilVisible();
    await openStudyMenu();
    await $(tr.study_manage_access).tap();
    await $(TextFormField).enterText(member.user!.id);
    await $(tr.study_access_grant).tap();
    await $(member.user!.id).waitUntilVisible();
    await $(tr.collaboration_activity).tap();
    await $(tr.collaboration_access_granted).waitUntilVisible();

    final activityContext = $.tester.element(find.byType(Dialog));
    Navigator.of(activityContext).pop();
    await $.pumpAndSettle();
  });

  await runLoggedStep('Collaborator reads activity and the inbox', () async {
    await signIn(memberEmail);
    await navigate(RoutingIntents.studiesShared);
    await openStudyMenu();
    await $(tr.collaboration_my_activity).tap();
    await $(tr.collaboration_access_granted).waitUntilVisible();
    final activityContext = $.tester.element(find.byType(Dialog));
    Navigator.of(activityContext).pop();
    await $.pumpAndSettle();
    await openInbox();
    await $(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.textContaining(title),
      ),
    ).waitUntilVisible();
    await $(tr.collaboration_mark_all_read).tap();
    await closeInbox();
  });

  await runLoggedStep(
    'Former collaborator receives a generic revocation notice',
    () async {
      await signIn(ownerEmail);
      await client
          .from('study_membership')
          .delete()
          .eq('study_id', study.id)
          .eq('account_id', member.user!.id);
      await signIn(memberEmail);
      await openInbox();
      await $(tr.collaboration_access_revoked).waitUntilVisible();
      final dialog = find.byType(Dialog);
      expect(
        find.descendant(of: dialog, matching: find.textContaining(title)),
        findsNothing,
      );
      expect(
        find.descendant(of: dialog, matching: find.byIcon(Icons.arrow_forward)),
        findsNothing,
      );
      await closeInbox();
    },
  );
}
