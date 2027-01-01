@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/design/study_form_controller.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/features/study/settings/study_settings_form_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/fitbit_credentials_repository.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';

import '../../repositories/study_repository_test.mocks.dart';

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  late MockStudyUApiClient apiClient;
  late ProviderContainer container;
  late StudyRepository repository;
  late StudyFormViewModel openForm;
  // The study in the database and its state after each write
  late Study stored;
  late List<Study> writes;
  late List<Completer<void>> pending;
  // Holds only the answers, or the writes themselves
  late bool holdWrites;
  late bool holdBeforeWrite;

  Future<Study> write(Study study, Iterable<String> columns) async {
    final json = study.toJson();
    if (holdBeforeWrite) {
      final reached = Completer<void>();
      pending.add(reached);
      await reached.future;
    }
    stored = Study.fromJson({
      ...stored.toJson(),
      for (final column in columns) column: json[column],
    });
    final answer = stored;
    writes.add(answer);
    if (holdWrites) {
      final answered = Completer<void>();
      pending.add(answered);
      await answered.future;
    }
    return answer.exactDuplicate();
  }

  Future<void> openPage() async {
    openForm = StudyFormViewModel(
      router: MockGoRouter(),
      studyRepository: repository,
      authRepository: container.read(authRepositoryProvider),
      fitbitCredentialsRepository: _FakeFitbitCredentialsRepository(),
      formData: repository.get('study')!.model,
    );
    await pumpEventQueue();
  }

  setUp(() async {
    writes = [];
    pending = [];
    holdWrites = false;
    holdBeforeWrite = false;
    apiClient = MockStudyUApiClient();
    when(apiClient.saveStudy(any)).thenAnswer((invocation) {
      final study = invocation.positionalArguments.single as Study;
      return write(study, study.toJson().keys);
    });
    when(apiClient.updateStudyColumns(any, any)).thenAnswer((invocation) {
      final [study as Study, columns as List<String>] =
          invocation.positionalArguments;
      return write(study, columns);
    });
    when(apiClient.fetchStudy(any))
        .thenAnswer((_) async => repository.get('study')!.model);
    final user = MockUser();
    when(user.id).thenReturn('me');
    when(user.email).thenReturn('me@example.com');
    final authRepository = MockAuthRepository();
    when(authRepository.currentUser).thenReturn(user);
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(apiClient),
        authRepositoryProvider.overrideWithValue(authRepository),
        routerProvider.overrideWithValue(MockGoRouter()),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(studyRepositoryProvider, (_, _) {});
    addTearDown(subscription.close);
    repository = subscription.read();

    final study = Study('study', 'me')
      ..title = 'Study'
      ..description = 'Old'
      ..registryPublished = true
      ..resultSharing = ResultSharing.public;
    stored = study.exactDuplicate();
    repository.upsertLocally(study).markAsFetched();
    await openPage();
  });

  Future<void> describe(String description) async {
    final form = openForm.studyInfoFormViewModel;
    form.descriptionControl.value = description;
    await form.save();
    await pumpEventQueue();
  }

  Future<void> changeSettings({required bool publish}) async {
    final settings = StudySettingsFormViewModel(
      studyRepository: repository,
      initialStudy: repository.get('study')!.model,
    );
    settings.isPublishedToRegistryControl.value = publish;
    settings.isPublishedToRegistryResultsControl.value = publish;
    await settings.save();
    await pumpEventQueue();
  }

  Future<void> unpublishInSettings() => changeSettings(publish: false);

  void expectUnpublished(Study study) {
    expect(study.registryPublished, isFalse);
    expect(study.resultSharing, ResultSharing.private);
  }

  test('an edit after a settings change keeps the new settings', () async {
    await describe('First');
    await unpublishInSettings();
    expect(writes.last.description, 'First');

    await describe('Second');

    expect(writes.last.description, 'Second');
    expectUnpublished(writes.last);
  });

  test('every Design form keeps the new settings', () async {
    final forms = <FormViewModel>[
      openForm.studyInfoFormViewModel,
      openForm.enrollmentFormViewModel,
      openForm.interventionsFormViewModel,
      openForm.measurementsFormViewModel,
      openForm.reportsFormViewModel,
    ];
    await unpublishInSettings();

    for (final form in forms) {
      writes.clear();
      await openForm.onSave(form, FormMode.edit);
      await pumpEventQueue();
      expectUnpublished(writes.single);
    }
  });

  test('a late answer of an older save keeps the new settings', () async {
    holdWrites = true;
    await describe('First');
    await unpublishInSettings();
    pending[1].complete();
    await pumpEventQueue();
    pending[0].complete();
    await pumpEventQueue();

    await describe('Second');

    expectUnpublished(writes.last);
  });

  for (final openedAfter in [true, false]) {
    group('with a page opened ${openedAfter ? 'after' : 'before'} the '
        'settings change', () {
      test('saving Fitbit credentials keeps the new settings', () async {
        final fitbit = container.listen(
          fitbitCredentialsRepositoryProvider('study'),
          (_, _) {},
        );
        addTearDown(fitbit.close);
        final fitbitRepository = fitbit.read();
        await unpublishInSettings();
        if (openedAfter) await openPage();
        await fitbitRepository.save(
          StudyFitbitCredentials(
            'study',
            FitbitAuthCredentials(clientId: 'id', clientSecret: 'secret'),
          ),
        );
        await pumpEventQueue();

        await describe('Second');

        expectUnpublished(writes.last);
      });

      test('a failed older save keeps the new settings', () async {
        holdWrites = true;
        final errors = <Object>[];
        await runZonedGuarded(
          () => describe('First'),
          (error, _) => errors.add(error),
        );
        await unpublishInSettings();
        pending[1].complete();
        await pumpEventQueue();
        if (openedAfter) await openPage();
        pending[0].completeError(StateError('offline'));
        await pumpEventQueue();
        expect(errors, hasLength(1));

        await describe('Second');

        expectUnpublished(writes.last);
      });
    });
  }

  test('an edit during a running settings save keeps both', () async {
    holdWrites = true;
    await unpublishInSettings();
    await describe('Second');

    expect(stored.description, 'Second');
    expectUnpublished(stored);
  });

  for (final order in [
    [0, 1],
    [1, 0],
  ]) {
    test('a settings save and an edit that reach the database in the order '
        '$order keep both', () async {
      holdBeforeWrite = true;
      await unpublishInSettings();
      await describe('Second');
      for (final index in order) {
        pending[index].complete();
        await pumpEventQueue();
      }

      expect(stored.description, 'Second');
      expectUnpublished(stored);
    });
  }

  test('late answers of settings saves keep the newest settings', () async {
    holdWrites = true;
    await changeSettings(publish: true);
    await unpublishInSettings();
    pending[1].complete();
    await pumpEventQueue();
    pending[0].complete();
    await pumpEventQueue();

    await describe('Second');

    expectUnpublished(stored);
  });

  test('settings changed elsewhere are kept', () async {
    stored.registryPublished = false;

    await describe('Second');

    expect(stored.description, 'Second');
    expect(stored.registryPublished, isFalse);
  });

  test('a new study is saved completely', () async {
    repository.get('study')!.isLocalOnly = true;

    await describe('First');

    verify(apiClient.saveStudy(any)).called(1);
    verifyNever(apiClient.updateStudyColumns(any, any));
  });

  test('an autosave while the settings are open keeps both', () async {
    final study = container.listen(studyControllerProvider('study'), (_, _) {});
    addTearDown(study.close);
    await pumpEventQueue();
    final dialog = container.listen(
      studySettingsFormViewModelProvider('study'),
      (_, _) {},
    );
    addTearDown(dialog.close);
    final settings = dialog.read();
    await describe('First');
    expect(dialog.read(), same(settings));

    settings.isPublishedToRegistryControl.value = false;
    settings.isPublishedToRegistryResultsControl.value = false;
    await settings.save();
    await pumpEventQueue();

    expect(writes.last.description, 'First');
    expectUnpublished(writes.last);
  });

  group('with a late study list from the dashboard', () {
    // The list contains old settings and only the columns of the dashboard
    Future<void> receiveList() async {
      when(apiClient.getPinnedUserStudies(pinnedIds: {'study'})).thenAnswer(
        (_) async => [
          Study('study', 'me')
            ..title = 'Study'
            ..registryPublished = true
            ..resultSharing = ResultSharing.public,
        ],
      );
      await repository.fetchPinned({'study'});
    }

    setUp(() {
      repository.get('study')!.model.interventions = [Intervention('a', 'A')];
      stored.interventions = [Intervention('a', 'A')];
    });

    test('a save of the open settings keeps the study content', () async {
      final settings = StudySettingsFormViewModel(
        studyRepository: repository,
        initialStudy: repository.get('study')!.model,
      );
      await receiveList();
      settings.isPublishedToRegistryControl.value = false;
      settings.isPublishedToRegistryResultsControl.value = false;
      await settings.save();
      await pumpEventQueue();

      expect(writes.single.interventions, hasLength(1));
      expectUnpublished(writes.single);
    });

    test('an edit keeps the study content and the settings', () async {
      await unpublishInSettings();
      await receiveList();
      await describe('Second');

      expect(writes.last.description, 'Second');
      expect(writes.last.interventions, hasLength(1));
      expectUnpublished(writes.last);
    });
  });
}

class _FakeFitbitCredentialsRepository()
    extends Fake
    implements IFitbitCredentialsRepository;
