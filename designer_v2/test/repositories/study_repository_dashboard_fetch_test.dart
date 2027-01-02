@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter.dart';
import 'package:studyu_designer_v2/features/study/settings/study_settings_form_controller.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/routing/router_intent.dart';

import 'study_repository_test.mocks.dart';

Study _study(String id, {StudyStatus status = StudyStatus.draft}) {
  return Study(id, 'me')
    ..title = 'Study $id'
    ..status = status;
}

class _Harness() {
  this {
    apiClient = MockStudyUApiClient();
    authRepository = MockAuthRepository();
    router = MockGoRouter();
    user = MockUser();
    when(user.id).thenReturn('me');
    when(user.email).thenReturn('me@example.com');
    when(authRepository.currentUser).thenReturn(user);

    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(apiClient),
        authRepositoryProvider.overrideWithValue(authRepository),
        routerProvider.overrideWithValue(router),
      ],
    );
    addTearDown(container.dispose);
    subscription = container.listen(
      studyRepositoryProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);
    repository = subscription.read();
  }

  late final MockStudyUApiClient apiClient;
  late final MockAuthRepository authRepository;
  late final MockGoRouter router;
  late final MockUser user;
  late final ProviderContainer container;
  late final ProviderSubscription<StudyRepository> subscription;
  late final StudyRepository repository;
}

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  test(
    'dashboard page fetch caches studies and marks them as fetched',
    () async {
      final h = _Harness();
      final study = _study('page');
      when(
        h.apiClient.getUserStudiesPage(
          offset: anyNamed('offset'),
          limit: anyNamed('limit'),
          sortBy: anyNamed('sortBy'),
          ascending: anyNamed('ascending'),
          preset: anyNamed('preset'),
          currentUser: anyNamed('currentUser'),
          searchQuery: anyNamed('searchQuery'),
          advancedFilter: anyNamed('advancedFilter'),
          excludeIds: anyNamed('excludeIds'),
        ),
      ).thenAnswer((_) async => StudiesPage(studies: [study], totalCount: 1));

      final page = await h.repository.fetchPage(
        offset: 0,
        limit: 20,
        sortBy: StudiesTableColumn.createdAt,
        ascending: false,
        preset: StudiesFilter.owned,
        currentUser: h.user,
      );

      expect(page.studies, [study]);
      final cached = h.repository.get(study.id)!;
      expect(cached.model, same(study));
      expect(cached.isLocalOnly, isFalse);
      expect(cached.lastFetched, isNotNull);
    },
  );

  test('pinned fetch caches studies and marks them as fetched', () async {
    final h = _Harness();
    final study = _study('pinned');
    when(h.apiClient.getPinnedUserStudies(pinnedIds: {'pinned'}))
        .thenAnswer((_) async => [study]);

    final studies = await h.repository.fetchPinned({'pinned'});

    expect(studies, [study]);
    final cached = h.repository.get(study.id)!;
    expect(cached.model, same(study));
    expect(cached.isLocalOnly, isFalse);
    expect(cached.lastFetched, isNotNull);
  });

  for (final list in ['page', 'pinned', 'all']) {
    test('a late $list response keeps the open study complete', () async {
      final h = _Harness();
      final open = _study('open')
        ..interventions = [Intervention('a', 'A')]
        ..registryPublished = false;
      when(h.apiClient.fetchStudy('open')).thenAnswer((_) async => open);
      await h.repository.fetch('open');
      final listed = _study('open')..registryPublished = true;
      when(
        h.apiClient.getUserStudiesPage(
          offset: anyNamed('offset'),
          limit: anyNamed('limit'),
          sortBy: anyNamed('sortBy'),
          ascending: anyNamed('ascending'),
          preset: anyNamed('preset'),
          currentUser: anyNamed('currentUser'),
          searchQuery: anyNamed('searchQuery'),
          advancedFilter: anyNamed('advancedFilter'),
          excludeIds: anyNamed('excludeIds'),
        ),
      ).thenAnswer((_) async => StudiesPage(studies: [listed], totalCount: 1));
      when(h.apiClient.getPinnedUserStudies(pinnedIds: {'open'}))
          .thenAnswer((_) async => [listed]);
      when(h.apiClient.getUserStudies()).thenAnswer((_) async => [listed]);

      switch (list) {
        case 'page':
          final page = await h.repository.fetchPage(
            offset: 0,
            limit: 20,
            sortBy: StudiesTableColumn.createdAt,
            ascending: false,
            preset: StudiesFilter.owned,
            currentUser: h.user,
          );
          expect(page.studies, [same(listed)]);
        case 'pinned':
          expect(await h.repository.fetchPinned({'open'}), [same(listed)]);
        case 'all':
          await h.repository.fetchAll();
      }

      expect(h.repository.get('open')!.model, same(open));

      // The settings dialog writes the complete draft
      when(h.apiClient.saveStudy(any)).thenAnswer(
        (invocation) async => invocation.positionalArguments.single as Study,
      );
      final settings = StudySettingsFormViewModel(
        studyRepository: h.repository,
        initialStudy: h.repository.get('open')!.model,
      );
      await settings.save();
      await pumpEventQueue();
      final written =
          verify(h.apiClient.saveStudy(captureAny)).captured.single as Study;
      expect(written.interventions, hasLength(1));
      expect(written.registryPublished, isFalse);
    });
  }

  for (final (cachedStatus, listedStatus) in [
    (StudyStatus.draft, StudyStatus.running),
    (StudyStatus.running, StudyStatus.closed),
  ]) {
    test('a list replaces a ${cachedStatus.name} study that is now '
        '${listedStatus.name}', () async {
      final h = _Harness();
      h.repository.upsertLocally(_study('open', status: cachedStatus));
      final listed = _study('open', status: listedStatus);
      when(h.apiClient.getPinnedUserStudies(pinnedIds: {'open'}))
          .thenAnswer((_) async => [listed]);

      await h.repository.fetchPinned({'open'});

      expect(h.repository.get('open')!.model, same(listed));
    });

    test('an old list keeps a study that is already '
        '${listedStatus.name}', () async {
      final h = _Harness();
      final current = _study('open', status: listedStatus);
      h.repository.upsertLocally(current);
      when(h.apiClient.getPinnedUserStudies(pinnedIds: {'open'}))
          .thenAnswer((_) async => [_study('open', status: cachedStatus)]);

      await h.repository.fetchPinned({'open'});

      expect(h.repository.get('open')!.model, same(current));
    });
  }

  test('launching a study that was launched elsewhere keeps its '
      'participants', () async {
    final h = _Harness();
    final participant = StudySubject.fromStudy(_study('open'), 'p', [], null);
    when(h.apiClient.deleteParticipants(any, any)).thenAnswer((_) async => []);
    when(h.apiClient.saveStudy(any)).thenAnswer(
      (invocation) async => invocation.positionalArguments.single as Study,
    );
    h.repository.upsertLocally(_study('open')..participants = [participant]);
    when(h.apiClient.getPinnedUserStudies(pinnedIds: {'open'}))
        .thenAnswer((_) async => [_study('open', status: StudyStatus.running)]);
    await h.repository.fetchPinned({'open'});
    when(h.apiClient.fetchStudy('open'))
        .thenAnswer((_) async => _study('open', status: StudyStatus.running));

    await h.repository.launch(h.repository.get('open')!.model);
    await pumpEventQueue();

    verifyNever(h.apiClient.deleteParticipants(any, argThat(isNotEmpty)));
  });

  test('opening a listed study loads the complete study', () async {
    final h = _Harness();
    when(h.apiClient.getPinnedUserStudies(pinnedIds: {'open'}))
        .thenAnswer((_) async => [_study('open')]);
    final full = _study('open')..interventions = [Intervention('a', 'A')];
    when(h.apiClient.fetchStudy('open')).thenAnswer((_) async => full);
    await h.repository.fetchPinned({'open'});

    h.repository.markForRefresh('open');
    final opened = await h.repository.watch('open').first;

    expect(opened.model, same(full));
  });

  test('dashboard duplicate actions do not redirect back to studies', () async {
    final h = _Harness();
    final studies = [
      _study('draft'),
      _study('running', status: StudyStatus.running),
    ];
    when(h.apiClient.fetchStudy(any)).thenAnswer(
      (invocation) async => _study(
        invocation.positionalArguments.single as String,
        status: studies
            .singleWhere(
              (study) =>
                  study.id == invocation.positionalArguments.single as String,
            )
            .status,
      ),
    );
    when(h.apiClient.saveStudy(any)).thenAnswer(
      (invocation) async => invocation.positionalArguments.single as Study,
    );

    for (final study in studies) {
      final type = study.status == StudyStatus.draft
          ? StudyActionType.duplicate
          : StudyActionType.duplicateDraft;
      final action = h.repository
          .availableActions(study)
          .singleWhere((action) => action.type == type);
      await action.onExecute();
    }

    verifyNever(
      h.router.goNamed(
        RoutingIntents.studies.routeName,
        pathParameters: anyNamed('pathParameters'),
        queryParameters: anyNamed('queryParameters'),
        extra: anyNamed('extra'),
      ),
    );
  });

  test(
    'duplicateAndSave waits for backend persistence before returning',
    () async {
      final h = _Harness();
      final study = _study('study');
      when(h.apiClient.fetchStudy(study.id)).thenAnswer((_) async => study);
      final persistence = Completer<Study>();
      Study? duplicate;
      when(h.apiClient.saveStudy(any)).thenAnswer((invocation) {
        duplicate = invocation.positionalArguments.single as Study;
        return persistence.future;
      });

      var completed = false;
      final duplication = h.repository.duplicateAndSave(study).then((_) {
        completed = true;
      });
      for (var i = 0; i < 5 && duplicate == null; i++) {
        await Future<void>.delayed(Duration.zero);
      }

      expect(completed, isFalse);
      expect(duplicate, isNotNull);
      persistence.complete(duplicate!);
      await duplication;
      expect(completed, isTrue);
    },
  );

  test('duplicateAndSave returns the distinct persisted draft', () async {
    final h = _Harness();
    final study = _study('study');
    when(h.apiClient.fetchStudy(study.id)).thenAnswer((_) async => study);
    Study? duplicate;
    Study? savedDraft;
    when(h.apiClient.saveStudy(any)).thenAnswer((invocation) async {
      duplicate = invocation.positionalArguments.single as Study;
      savedDraft = _study(duplicate!.id)..title = 'Persisted title';
      return savedDraft!;
    });

    final result = await h.repository.duplicateAndSave(study);

    expect(result, same(savedDraft));
    expect(result, isNot(same(duplicate)));
    expect(result.id, duplicate!.id);
    expect(result.title, 'Persisted title');
  });
}
