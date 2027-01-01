import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_designer_v2/common_views/sync_indicator.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  setUp(() {
    AppTranslation.setForTesting(AppLocalizationsEn());
  });

  Future<Color?> pumpIndicator(
    WidgetTester tester,
    IconData icon, {
    AsyncValue<void> state = const AsyncValue.data(null),
    bool isDirty = false,
    DateTime? lastSynced,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SyncIndicator(
          state: state,
          isDirty: isDirty,
          lastSynced: lastSynced,
        ),
      ),
    );
    return tester.widget<Icon>(find.byIcon(icon)).color;
  }

  testWidgets('shows a green icon when all changes are saved', (tester) async {
    const icon = Icons.check_circle_rounded;

    expect(await pumpIndicator(tester, icon), Colors.green);
    expect(
      await pumpIndicator(tester, icon, lastSynced: DateTime.now()),
      Colors.green,
    );
  });

  testWidgets('shows no green icon when changes are not saved', (tester) async {
    expect(
      await pumpIndicator(tester, Icons.sync_disabled_rounded, isDirty: true),
      isNot(Colors.green),
    );
    expect(
      await pumpIndicator(
        tester,
        Icons.sync_rounded,
        state: const AsyncValue.loading(),
      ),
      isNot(Colors.green),
    );
    expect(
      await pumpIndicator(
        tester,
        Icons.sync_problem_outlined,
        state: const AsyncValue.error('error', StackTrace.empty),
      ),
      isNot(Colors.green),
    );
  });
}
