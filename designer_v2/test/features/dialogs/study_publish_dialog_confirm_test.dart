@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/primary_button.dart';
import 'package:studyu_designer_v2/features/dialogs/publish/study_publish_dialog_confirm.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller_state.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';
import 'package:studyu_designer_v2/repositories/study_repository_interface.dart';

class _Repository() extends Mock implements IStudyRepository {
  Study? launchedStudy;

  @override
  Future<void> launch(Study study) async {
    launchedStudy = study;
  }
}

class _Controller(final StudyControllerState initialState)
    extends StudyController {
  @override
  StudyControllerState build(String studyId) => initialState;

  void emitSaving() =>
      state = state.copyWith(syncState: const AsyncValue.loading());
}

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  for (final (published, sharing, toRegistry, expected) in [
    (false, ResultSharing.private, true, ResultSharing.private),
    (true, ResultSharing.public, false, ResultSharing.private),
    (true, ResultSharing.public, true, ResultSharing.public),
    (false, ResultSharing.organization, false, ResultSharing.organization),
  ]) {
    testWidgets('Launch $sharing with registry $published to $toRegistry', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final study = Study('study', 'owner')
        ..participation = Participation.invite
        ..registryPublished = published
        ..resultSharing = sharing;
      final repository = _Repository();
      final router = GoRouter(routes: []);
      addTearDown(router.dispose);
      final controller = _Controller(
        StudyControllerState(
          studyId: study.id,
          studyRepository: repository,
          router: router,
          currentUser: null,
          studyWithMetadata: WrappedModel(study),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            studyControllerProvider(study.id).overrideWith(() => controller),
          ],
          child: MaterialApp(
            home: Scaffold(body: PublishConfirmationDialog(study.id)),
          ),
        ),
      );

      bool? isChecked() => tester.widget<Checkbox>(find.byType(Checkbox)).value;
      expect(isChecked(), published);
      if (published != toRegistry) {
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
      }

      // An autosave can finish while the dialog is open
      controller.emitSaving();
      await tester.pumpAndSettle();
      expect(isChecked(), toRegistry);

      await tester.tap(find.byType(PrimaryButton));
      await tester.pumpAndSettle();
      expect(repository.launchedStudy!.registryPublished, toRegistry);
      expect(repository.launchedStudy!.resultSharing, expected);

      // The draft only changes when the launch is saved
      expect(study.registryPublished, published);
      expect(study.resultSharing, sharing);
    });
  }
}
