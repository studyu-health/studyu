import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/app_onboarding/preview.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    'live study remains authoritative while preview authorization completes',
    (tester) async {
      final state = AppState();
      final preview = Preview({'studyid': 'study-id'});
      final appLanguage = AppLanguage(const [Locale('en')]);
      addTearDown(appLanguage.dispose);
      final initialStudy = Study('study-id', 'owner-id')..title = 'A';
      final liveStudy = Study('study-id', 'owner-id')..title = 'B';
      final authorization = Completer<void>();

      state.updateStudy(initialStudy);
      preview.study = initialStudy;
      final authorizationResult = preview.handleAuthorization(
        'session',
        appLanguage: appLanguage,
        recoverSession: (_) => authorization.future,
      );
      await tester.pump();

      state.updateStudy(liveStudy);
      preview.study = liveStudy;
      authorization.complete();

      expect(await authorizationResult, isTrue);
      state.selectedStudy = preview.study;
      expect(preview.study, same(liveStudy));
      expect(state.selectedStudy, same(liveStudy));
    },
  );

  testWidgets('only an authorized preview changes its display language', (
    tester,
  ) async {
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final storageWrites = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'read') return 'en';
      storageWrites.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final auth = _AuthClient();
    final appLanguage = AppLanguage(
      AppLocalizations.supportedLocales,
      accountLocale: AccountLocaleService(auth),
    );
    addTearDown(appLanguage.dispose);

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: appLanguage,
        builder: (context, child) => MaterialApp(
          locale: appLanguage.appLocal,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) =>
                Text(Localizations.localeOf(context).languageCode),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final preview = Preview({'studyid': 'study-id', 'languageCode': 'de'})
      ..study = Study('study-id', 'owner-id');

    expect(
      await preview.handleAuthorization(
        'session',
        appLanguage: appLanguage,
        recoverSession: (_) async => throw StateError('invalid session'),
      ),
      isFalse,
    );
    await tester.pumpAndSettle();
    expect(find.text('en'), findsOneWidget);

    expect(
      await preview.handleAuthorization(
        'session',
        appLanguage: appLanguage,
        recoverSession: (_) async {},
      ),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(find.text('de'), findsOneWidget);

    await appLanguage.changeLanguage(const Locale('ko'));
    await tester.pumpAndSettle();
    expect(find.text('ko'), findsOneWidget);
    expect(storageWrites, isEmpty);
    expect(auth.updates, isEmpty);
  });
}

class _AuthClient() implements GoTrueClient {
  final updates = <UserAttributes>[];

  @override
  User get currentUser => const User(
    id: 'preview-user',
    appMetadata: {},
    userMetadata: {'locale': 'en'},
    aud: 'authenticated',
    createdAt: '',
  );

  @override
  Future<UserResponse> updateUser(
    UserAttributes attributes, {
    String? emailRedirectTo,
  }) async {
    updates.add(attributes);
    return UserResponse.fromJson(currentUser.toJson());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
