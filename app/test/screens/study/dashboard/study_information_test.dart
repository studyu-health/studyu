import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/study/dashboard/settings.dart';
import 'package:studyu_app/screens/study/dashboard/study_information.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase/supabase.dart';

void main() {
  testWidgets('shows study and participant details', (tester) async {
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText =
              (call.arguments as Map<Object?, Object?>)['text']! as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    PackageInfo.setMockInitialValues(
      appName: 'StudyU',
      packageName: 'health.studyu.app',
      version: '2.14.0',
      buildNumber: '42',
      buildSignature: '',
    );
    final study = Study('study-1', 'researcher-1')
      ..title = 'Sleep study'
      ..contact.email = 'researcher@example.org';
    final subject = StudySubject('subject-1', study.id, 'user-1', const [])
      ..study = study
      ..startedAt = DateTime(2026, 7, 10);
    final appState = AppState()..activeSubject = subject;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appState,
        child: const MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          locale: Locale('en'),
          home: StudyInformationScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Study information'), findsOneWidget);
    expect(find.text('Sleep study'), findsOneWidget);
    expect(find.text('study-1'), findsOneWidget);
    expect(find.text('subject-1'), findsOneWidget);
    expect(find.text('2.14.0 (42)'), findsOneWidget);
    expect(find.byTooltip('Copy to clipboard'), findsNothing);

    expect(find.widgetWithText(TextButton, 'Copy all'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Copy all'), findsNothing);

    await tester.tap(find.text('Copy all'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(clipboardText, contains('Study ID: study-1\nSubject ID: subject-1'));
    expect(find.text('All information copied to clipboard.'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Contact study team'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Contact study team'),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('opens study information from settings', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'StudyU',
      packageName: 'health.studyu.app',
      version: '2.14.0',
      buildNumber: '42',
      buildSignature: '',
    );
    final study = Study('study-1', 'researcher-1')
      ..title = 'Sleep study'
      ..interventions = [
        Intervention('first', 'First'),
        Intervention('second', 'Second'),
      ];
    final subject = StudySubject('subject-1', study.id, 'user-1', const [])
      ..study = study
      ..startedAt = DateTime(2026, 7, 10);
    final appState = AppState()..activeSubject = subject;
    final appLanguage = _TestAppLanguage();
    addTearDown(appLanguage.dispose);
    final reflectsImperativeApis = GoRouter.optionURLReflectsImperativeAPIs;
    GoRouter.optionURLReflectsImperativeAPIs = true;
    addTearDown(
      () => GoRouter.optionURLReflectsImperativeAPIs = reflectsImperativeApis,
    );
    final router = createAppRouter(
      queryParameters: const {},
      initialLocation: '/${RouteNames.appSettings}',
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: appState),
          ChangeNotifierProvider<AppLanguage>.value(value: appLanguage),
        ],
        child: MaterialApp.router(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          locale: const Locale('en'),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Use device language'), findsOneWidget);
    expect(find.text('Study settings'), findsOneWidget);
    expect(find.text('Dashboard tour'), findsOneWidget);
    expect(find.text('View tour again'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(
              const ValueKey('settings_show_dashboard_showcase_again'),
            ),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('Show dashboard tour again'), findsNothing);
    expect(find.byIcon(Icons.language), findsOneWidget);
    expect(find.byIcon(Icons.help_outline), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(
          const ValueKey('settings_show_dashboard_showcase_again'),
        ),
        matching: find.byType(Icon),
      ),
      findsNothing,
    );
    final studyCards = [
      tester.widget<Card>(
        find.byKey(const ValueKey('settings_dashboard_showcase_card')),
      ),
      tester.widget<Card>(
        find.byKey(const ValueKey('settings_recovery_phrase_card')),
      ),
      tester.widget<Card>(
        find.byKey(const ValueKey('settings_study_information_card')),
      ),
    ];
    expect(studyCards[0].margin, studyCards[1].margin);
    expect(studyCards[1].margin, studyCards[2].margin);
    expect(find.text('Sleep study'), findsNothing);
    expect(find.text('Study information'), findsOneWidget);
    expect(find.text('View details'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('settings_study_information')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byIcon(Icons.science_outlined), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('settings_study_information')),
        matching: find.byType(Icon),
      ),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.text('Manage participation'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Manage participation'), findsOneWidget);
    expect(find.text('Leave study and delete my data'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('settings_study_information')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('settings_study_information')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(Settings), findsOneWidget);
    expect(find.byType(StudyInformationScreen), findsOneWidget);

    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/${RouteNames.studyInformation}',
    );
    expect(find.byType(StudyInformationScreen), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.path,
      '/${RouteNames.appSettings}',
    );
    expect(find.byType(Settings), findsOneWidget);
  });

  testWidgets('shows destructive study dialogs consistently', (tester) async {
    final study = Study('study-1', 'researcher-1')..title = 'Sleep study';
    final subject = StudySubject('subject-1', study.id, 'user-1', const [])
      ..study = study;

    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('en'),
        home: OptOutAlertDialog(subject: subject),
      ),
    );

    expect(find.text('Leave study and keep your data?'), findsOneWidget);
    expect(
      tester
          .widget<AlertDialog>(find.byType(AlertDialog))
          .actionsOverflowButtonSpacing,
      12,
    );
    expect(
      find.text(
        'You will stop participating in the study “Sleep study”. We will keep the progress and responses you have already submitted, and researchers may continue to use your anonymized data.\n\nYou cannot rejoin this participation after leaving. Your previous studies will not be affected.',
      ),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'Stay in study'),
      findsOneWidget,
    );
    final acknowledgement = find.text(
      'I have read this information and understand the consequences.',
    );
    expect(acknowledgement, findsOneWidget);
    expect(
      tester.widget<Text>(acknowledgement).style,
      Theme.of(tester.element(acknowledgement)).textTheme.bodyMedium,
    );
    var leaveButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Leave and keep my data'),
    );
    expect(leaveButton.onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    leaveButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Leave and keep my data'),
    );
    expect(leaveButton.onPressed, isNotNull);
    expect(
      leaveButton.style?.backgroundColor?.resolve(const {}),
      Theme.of(tester.element(acknowledgement)).colorScheme.error,
    );

    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('en'),
        home: DeleteAlertDialog(subject: subject),
      ),
    );

    expect(find.text('Leave study and delete my data?'), findsOneWidget);
    expect(
      tester
          .widget<AlertDialog>(find.byType(AlertDialog))
          .actionsOverflowButtonSpacing,
      12,
    );
    expect(
      find.text(
        'You will stop participating in the study “Sleep study”. We will permanently delete your progress and responses for this study from our servers and remove its saved data from this device.\n\nThis cannot be undone. Neither you nor anyone from the study team will be able to recover this data.',
      ),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'Stay in study'),
      findsOneWidget,
    );
    var deleteButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Leave and delete my data'),
    );
    expect(deleteButton.onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    deleteButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Leave and delete my data'),
    );
    expect(deleteButton.onPressed, isNotNull);
    expect(
      deleteButton.style?.backgroundColor?.resolve(const {}),
      Theme.of(tester.element(acknowledgement)).colorScheme.error,
    );
  });

  testWidgets('retries local cleanup after deleting the remote subject', (
    tester,
  ) async {
    final study = Study('study', 'researcher')..title = 'Nutrition study';
    final subject = _DeletedSubject()..study = study;
    await tester.runAsync(() async {
      final supabaseClient = SupabaseClient(
        'http://localhost',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/storage/v1/object/list/nutrition-photos');
          return http.Response(
            '[]',
            200,
            headers: const {'content-type': 'application/json'},
          );
        }),
      );
      setEnv('http://localhost', 'test-key', supabaseClient: supabaseClient);
      addTearDown(supabaseClient.dispose);
      await supabaseClient.auth.recoverSession(
        jsonEncode({
          'access_token': 'participant-token',
          'token_type': 'bearer',
          'user': {'id': subject.userId, 'app_metadata': <String, dynamic>{}},
        }),
      );
    });

    var cleanupAttempts = 0;
    const secureStorage = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(secureStorage, (call) async {
      if (call.method == 'delete' &&
          (call.arguments as Map)['key'] ==
              'studyu_nutrition_drafts_v1_${subject.id}') {
        cleanupAttempts++;
        throw PlatformException(code: 'test cleanup error');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(secureStorage, null));
    final state = AppState()..activeSubject = subject;
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          locale: const Locale('en'),
          home: Scaffold(body: DeleteAlertDialog(subject: subject)),
        ),
      ),
    );

    final delete = find.widgetWithText(
      ElevatedButton,
      'Leave and delete my data',
    );
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(subject.deleteCalls, 1);
    expect(cleanupAttempts, 1);

    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(subject.deleteCalls, 1);
    expect(cleanupAttempts, 2);
  });
}

class _TestAppLanguage() extends ChangeNotifier implements AppLanguage {
  @override
  Locale? get appLocal => null;

  @override
  List<Locale> get supportedLocales => AppLocalizations.supportedLocales;

  @override
  Future<void> changeLanguage(Locale? locale) async {}

  @override
  Future<void> fetchLocale() async {}

  @override
  Future<void> synchronizeWithServer() async {}
}

class _DeletedSubject() extends StudySubject {
  this : super('subject', 'study', 'user', []);

  int deleteCalls = 0;

  @override
  Future<StudySubject> delete() async {
    deleteCalls++;
    return this;
  }
}
