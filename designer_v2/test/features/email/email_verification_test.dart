import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/features/email/change_email_dialog.dart';
import 'package:studyu_designer_v2/features/email/email_status.dart';
import 'package:studyu_designer_v2/features/email/verify_email_banner.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';

void main() {
  final strings = AppLocalizationsEn();

  testWidgets('resend disables its action until verification was sent', (
    tester,
  ) async {
    final response = Completer<Map<String, dynamic>>();
    final repository = _EmailRepository()..response = response.future;
    await tester.pumpWidget(_app(repository));
    final resend = find.widgetWithText(
      TextButton,
      strings.designer_email_resend,
    );

    await tester.tap(resend);
    await tester.pump();

    final (action, args) = repository.requests.single;
    expect(action, 'verification_resend');
    expect(args, isEmpty);
    expect(tester.widget<TextButton>(resend).onPressed, isNull);

    response.complete({});
    await tester.pumpAndSettle();

    expect(find.text(strings.designer_email_verification_sent), findsOneWidget);
    expect(tester.widget<TextButton>(resend).onPressed, isNotNull);
  });

  testWidgets('resend reports a rate limit and allows a later retry', (
    tester,
  ) async {
    final response = Completer<Map<String, dynamic>>();
    final repository = _EmailRepository()..response = response.future;
    await tester.pumpWidget(_app(repository));
    final resend = find.widgetWithText(
      TextButton,
      strings.designer_email_resend,
    );

    await tester.tap(resend);
    await tester.pump();
    response.completeError(const DesignerEmailException('rate_limit'));
    await tester.pumpAndSettle();

    expect(find.text(strings.designer_email_rate_limit), findsOneWidget);
    expect(tester.widget<TextButton>(resend).onPressed, isNotNull);
  });

  testWidgets('email change validates fields and clears a rejected password', (
    tester,
  ) async {
    final repository = _EmailRepository();
    await tester.pumpWidget(_app(repository));
    await tester.tap(find.text(strings.designer_email_change));
    await tester.pumpAndSettle();
    final send = find.widgetWithText(
      FilledButton,
      strings.designer_email_send_link,
    );
    final email = find.widgetWithText(
      TextFormField,
      strings.designer_email_new,
    );
    final password = find.widgetWithText(
      TextFormField,
      strings.form_field_password_current,
    );

    await tester.enterText(email, 'not-an-email');
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(find.text(strings.designer_email_invalid), findsOneWidget);
    expect(find.text(strings.form_field_password_current_hint), findsOneWidget);
    expect(repository.requests, isEmpty);

    final failed = Completer<Map<String, dynamic>>();
    repository.response = failed.future;
    await tester.enterText(email, '  new@example.test  ');
    await tester.enterText(password, 'wrong-password');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    final (firstAction, firstArgs) = repository.requests.single;
    expect(firstAction, 'change_request');
    expect(firstArgs, {
      'email': 'new@example.test',
      'password': 'wrong-password',
    });

    failed.completeError(const DesignerEmailException('password'));
    await tester.pumpAndSettle();

    expect(
      find.text(strings.designer_email_incorrect_password),
      findsOneWidget,
    );
    expect(tester.widget<TextFormField>(password).controller?.text, isEmpty);
    expect(
      tester.widget<TextFormField>(email).controller?.text,
      '  new@example.test  ',
    );

    repository.response = Future.value({});
    await tester.enterText(password, 'fixture-password');
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(find.byType(ChangeEmailDialog), findsNothing);
    expect(find.text(strings.designer_email_change_sent), findsOneWidget);
    final (lastAction, lastArgs) = repository.requests.last;
    expect(lastAction, 'change_request');
    expect(lastArgs, {
      'email': 'new@example.test',
      'password': 'fixture-password',
    });
  });

  testWidgets('cancel closes the email change dialog without sending', (
    tester,
  ) async {
    final repository = _EmailRepository();
    await tester.pumpWidget(_app(repository));
    await tester.tap(find.text(strings.designer_email_change));
    await tester.pumpAndSettle();

    await tester.tap(find.text(strings.dialog_cancel));
    await tester.pumpAndSettle();

    expect(find.byType(ChangeEmailDialog), findsNothing);
    expect(repository.requests, isEmpty);
  });

  test('email errors use specific messages and a fallback', () {
    final messages = {
      'invalid_link': strings.designer_email_link_unavailable,
      'password': strings.designer_email_incorrect_password,
      'rate_limit': strings.designer_email_rate_limit,
      'delivery_failed': strings.designer_email_delivery_failed,
      'email_change_failed': strings.designer_email_change_failed,
      'invalid_request': strings.designer_email_invalid_request,
      'unknown': strings.sync_failed,
    };
    for (final entry in messages.entries) {
      expect(
        emailErrorText(strings, DesignerEmailException(entry.key)),
        entry.value,
      );
    }
    expect(
      emailErrorText(strings, const FormatException()),
      strings.sync_failed,
    );
  });

  testWidgets('both invitation badge styles expose the invitation count', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final dot in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(body: InvitationBadge(count: 2, dot: dot)),
          ),
        );
        expect(
          find.bySemanticsLabel(strings.designer_invitation_count(2)),
          findsOneWidget,
        );
        expect(find.text('2'), dot ? findsNothing : findsOneWidget);
      }
    } finally {
      semantics.dispose();
    }
  });
}

Widget _app(_EmailRepository repository) => ProviderScope(
  overrides: [designerEmailRepositoryProvider.overrideWithValue(repository)],
  child: const MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: Locale('en'),
    home: Scaffold(body: VerifyEmailBanner()),
  ),
);

class _EmailRepository() implements DesignerEmailRepository {
  final requests = <(String, Map<String, Object>)>[];
  late Future<Map<String, dynamic>> response;

  @override
  Future<Map<String, dynamic>> request(
    String action, [
    Map<String, Object> args = const {},
  ]) {
    requests.add((action, args));
    return response;
  }

  @override
  Future<List<Map<String, dynamic>>> ownerInvitations(String studyId) =>
      throw UnimplementedError();

  @override
  Future<void> refreshEmail() => throw UnimplementedError();
}
