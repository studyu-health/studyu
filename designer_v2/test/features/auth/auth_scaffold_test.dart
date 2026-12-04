@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/auth/auth_form_controller.dart';
import 'package:studyu_designer_v2/features/auth/auth_scaffold.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/localization/locale_state.dart';
import 'package:studyu_designer_v2/repositories/app_repository.dart';

class _TestAuthFormController() extends AuthFormController {
  @override
  AsyncValue<void> build(AuthFormKey formKeyArg) => const AsyncValue.data(null);
}

class _TestLocaleStateNotifier() extends LocaleStateNotifier {
  @override
  LocaleState build() => const LocaleState(Locale('en'));
}

void main() {
  testWidgets(
    'keeps the footer controls and version in one right-aligned row',
    (tester) async {
      AppTranslation.setForTesting(lookupAppLocalizations(const Locale('en')));
      PackageInfo.setMockInitialValues(
        appName: 'StudyU Designer',
        packageName: 'studyu_designer_v2',
        version: '1.0.0',
        buildNumber: '',
        buildSignature: '',
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authFormControllerProvider(AuthFormKey.login)
                .overrideWith(_TestAuthFormController.new),
            localeStateProvider.overrideWith(_TestLocaleStateNotifier.new),
            appConfigProvider.overrideWith(
              (ref) => AppConfig(
                'prod',
                appMinVersion: '1.0.0',
                appPrivacy: {},
                appTerms: {},
                designerPrivacy: {},
                designerTerms: {},
                contact: Contact(),
                imprint: {},
                analytics: null,
              ),
            ),
          ],
          child: const MaterialApp(
            home: AuthScaffold(
              body: SizedBox.shrink(),
              formKey: AuthFormKey.login,
            ),
          ),
        ),
      );

      for (final size in [const Size(390, 844), const Size(1440, 900)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpAndSettle();

        final languagePicker = find.byTooltip(tr.language_select_tooltip);
        final versionLabel = find.text('Version 1.0.0');
        final footerRow = find.ancestor(
          of: languagePicker,
          matching: find.byType(Wrap),
        );
        final footerAlignment = find.ancestor(
          of: footerRow,
          matching: find.byWidgetPredicate(
            (widget) => widget is Align && widget.child is Wrap,
          ),
        );
        expect(tester.widget<Wrap>(footerRow).alignment, WrapAlignment.end);
        expect(
          tester.getTopRight(footerRow).dx,
          closeTo(tester.getTopRight(footerAlignment).dx, 0.01),
        );
        expect(
          find.descendant(of: footerRow, matching: find.text(tr.imprint)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: footerRow, matching: versionLabel),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is SelectableText &&
                (widget.data?.contains('HPI Digital Health Cluster') ?? false),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}
