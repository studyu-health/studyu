import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/util/cache.dart';
import 'package:studyu_app/widgets/debug_information_card.dart';
import 'package:studyu_app/widgets/secure_storage_debug_card.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

// Runs on an Android device against the real flutter_secure_storage plugin
// and the native diagnostics channel in MainActivity. Web CI does not run
// this subdirectory. Run it with:
// fvm flutter test integration_test/android -d <android-device>

const _keyPrefix = 'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIHNlY3VyZSBzdG9yYWdlCg_';
const _algorithmKey = 'FlutterSecureSAlgorithmKey';
const _algorithmStorage = 'FlutterSecureSAlgorithmStorage';

SharedPreferencesAsync _rawPrefs(String fileName) => SharedPreferencesAsync(
  options: SharedPreferencesAsyncAndroidOptions(
    backend: SharedPreferencesAndroidBackendLibrary.SharedPreferences,
    originalSharedPreferencesOptions: AndroidSharedPreferencesStoreOptions(
      fileName: fileName,
    ),
  ),
);

final _data = _rawPrefs('FlutterSecureStorage');
final _config = _rawPrefs(
  'FlutterSecureStorageConfiguration:FlutterSecureStorage',
);
final _legacyConfig = _rawPrefs('FlutterSecureStorageConfiguration');
final _keys = _rawPrefs('FlutterSecureKeyStorage');

Future<Map<String, Map<String, Object?>>> _snapshot() async => {
  'data': await _data.getAll(),
  'config': await _config.getAll(),
  'legacyConfig': await _legacyConfig.getAll(),
  'keys': await _keys.getAll(),
};

Future<void> _pump(WidgetTester tester, Widget home) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: home,
    ),
  );
}

Future<String> _report(WidgetTester tester) async {
  await _pump(tester, const Scaffold(body: SecureStorageDebugCard()));
  final report = find.byType(SelectableText);
  for (var i = 0; i < 40 && report.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  return tester.widget<SelectableText>(report).data!;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await SecureStorage.deleteAll();
    // Production initializes the regular store at startup, before any
    // diagnostic screen opens.
    await SecureStorage.write(userEmailKey, 'participant@example.org');
    await SecureStorage.write(selectedSubjectIdKey, 'subject-1');
    await SecureStorage.write('onboarded', 'true');
  });

  tearDown(SecureStorage.deleteAll);

  testWidgets('lists every key when an unrelated value is corrupt', (
    tester,
  ) async {
    // Check the real plugin output before replacing an existing entry.
    expect(await _data.containsKey('${_keyPrefix}onboarded'), isTrue);
    await _data.setString('${_keyPrefix}onboarded', 'bm90LWNpcGhlcnRleHQ=');
    final before = await _snapshot();

    final report = await _report(tester);

    expect(report, contains('user_email: PRESENT'));
    expect(report, contains('selected_study_object_id: PRESENT'));
    expect(report, contains('onboarded'));
    expect(report, isNot(contains('participant@example.org')));
    expect(report, isNot(contains('subject-1')));
    expect(await _snapshot(), before);
  });

  testWidgets('does not write cipher markers while it reads the keys', (
    tester,
  ) async {
    final key = await _config.getString(_algorithmKey);
    final storage = await _config.getString(_algorithmStorage);
    expect([key, storage], everyElement(isNotNull));
    // Simulate a store whose markers are still in the v9 location.
    await _config.remove(_algorithmKey);
    await _config.remove(_algorithmStorage);
    await _legacyConfig.remove(_algorithmKey);
    await _legacyConfig.remove(_algorithmStorage);
    await _data.setString(_algorithmKey, key!);
    await _data.setString(_algorithmStorage, storage!);
    addTearDown(() async {
      await _data.remove(_algorithmKey);
      await _data.remove(_algorithmStorage);
      await _config.setString(_algorithmKey, key);
      await _config.setString(_algorithmStorage, storage);
    });
    final before = await _snapshot();

    final report = await _report(tester);

    expect(report, contains('user_email: PRESENT'));
    expect(await _snapshot(), before);
  });

  testWidgets('shows the copy result inside the debug dialog', (tester) async {
    await _pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const Dialog(
                child: DebugInformationCard(
                  information: 'report',
                  canCopy: true,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Copy all'));
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('All information copied to clipboard.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('reports the preview subject in preview mode', (tester) async {
    await SecureStorage.write('preview_selected_study_object_id', 'preview-1');
    final liveKey = selectedSubjectIdKey;
    previewSubjectIdKey();
    addTearDown(() => selectedSubjectIdKey = liveKey);

    final info = await Cache.getCachedUserData();

    expect(info, contains('Selected Subject ID: preview-1'));
  });

  testWidgets('does not log the contents of an invalid cached subject', (
    tester,
  ) async {
    await SecureStorage.write(
      cacheSubjectKey,
      '{"id":"sentinel-subject-data"}',
    );
    final logs = <String>[];

    await runZoned(
      () => expectLater(Cache.loadSubject(), throwsException),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => logs.add(line),
      ),
    );

    expect(logs, isNotEmpty);
    expect(logs.join('\n'), isNot(contains('sentinel-subject-data')));
  });
}
