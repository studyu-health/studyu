// The router imports screens that use `dart:js_interop`.
// Run with: `flutter test --platform chrome test/features/auth/password_recovery_confirm_test.dart`.
@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rxdart/rxdart.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/app_controller.dart';
import 'package:studyu_designer_v2/features/auth/password_recovery_confirm_view.dart';
import 'package:studyu_designer_v2/features/auth/password_recovery_form_view.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/app_repository.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuthRepository() extends Fake implements AuthRepository {
  final appStart = Completer<bool>();
  final verifiedTokenHashes = <String>[];
  Object? verifyError;
  final _authState = BehaviorSubject<User?>.seeded(null);

  @override
  bool allowPasswordReset = false;

  @override
  bool get isLoggedIn => false;

  @override
  User? get currentUser => null;

  @override
  BehaviorSubject<User?> watchAuthStateChanges({bool emitLastEvent = true}) =>
      _authState;

  @override
  Future<bool> onAppStart() => appStart.future;

  @override
  Future<AuthResponse> verifyPasswordRecovery({
    required String tokenHash,
  }) async {
    verifiedTokenHashes.add(tokenHash);
    if (verifyError != null) throw verifyError!;
    return AuthResponse();
  }
}

void main() {
  late _FakeAuthRepository auth;
  late GoRouter router;

  setUpAll(() {
    AppTranslation.setForTesting(lookupAppLocalizations(const Locale('en')));
  });

  Future<void> pumpRouterAt(
    WidgetTester tester,
    String location, {
    bool initialized = false,
  }) async {
    auth = _FakeAuthRepository();
    if (initialized) auth.appStart.complete(true);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        appConfigProvider.overrideWith((ref) => Completer<AppConfig>().future),
      ],
    );
    addTearDown(container.dispose);
    container.listen(appControllerProvider, (_, _) {});
    router = container.listen(routerProvider, (_, _) {}).read();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    router.go(location);
    await tester.pumpAndSettle();
  }

  testWidgets('email link opens the confirm page before app init and keeps '
      'the token until the button is pressed', (tester) async {
    await pumpRouterAt(tester, '/reset_password?token_hash=abc&type=recovery');

    expect(find.byType(PasswordRecoveryConfirmForm), findsOneWidget);
    expect(auth.verifiedTokenHashes, isEmpty);

    await tester.tap(find.text(tr.dialog_continue));
    await tester.pumpAndSettle();
    expect(auth.verifiedTokenHashes, ['abc']);

    auth.appStart.complete(true);
    await tester.pumpAndSettle();

    expect(find.byType(PasswordRecoveryForm), findsOneWidget);
    expect(auth.allowPasswordReset, isFalse);
  });

  testWidgets('expired token keeps the user on the confirm page', (
    tester,
  ) async {
    await pumpRouterAt(tester, '/reset_password?token_hash=used&type=recovery');
    auth.verifyError = const AuthException(
      'Email link is invalid or has expired',
    );

    await tester.tap(find.text(tr.dialog_continue));
    await tester.pumpAndSettle();

    expect(auth.verifiedTokenHashes, ['used']);
    expect(auth.allowPasswordReset, isFalse);
    expect(find.byType(PasswordRecoveryConfirmForm), findsOneWidget);
  });

  testWidgets('link without token goes to the forgot password page', (
    tester,
  ) async {
    await pumpRouterAt(tester, '/reset_password', initialized: true);

    expect(find.byType(PasswordRecoveryConfirmForm), findsNothing);
    expect(router.state.matchedLocation, '/forgot_password');
  });
}
