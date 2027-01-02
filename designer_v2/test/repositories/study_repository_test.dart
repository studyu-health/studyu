@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository_events.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/routing/router_intent.dart';
import 'package:studyu_designer_v2/services/notification_service.dart';
import 'package:studyu_designer_v2/services/notifications.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'study_repository_test.mocks.dart';

@GenerateNiceMocks([
  MockSpec<StudyUApiClient>(),
  MockSpec<AuthRepository>(),
  MockSpec<GoRouter>(),
  MockSpec<GoRouteInformationProvider>(),
  MockSpec<NotificationService>(),
  MockSpec<User>(),
])
void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  group('StudyRepository deletion routing', () {
    late MockStudyUApiClient apiClient;
    late MockAuthRepository authRepository;
    late MockGoRouter router;
    late MockGoRouteInformationProvider routeInformationProvider;
    late MockNotificationService notificationService;
    late StudyRepository repository;
    late Study study;

    setUp(() {
      apiClient = MockStudyUApiClient();
      authRepository = MockAuthRepository();
      router = MockGoRouter();
      routeInformationProvider = MockGoRouteInformationProvider();
      notificationService = MockNotificationService();
      final user = MockUser();
      when(user.id).thenReturn('me');
      when(authRepository.currentUser).thenReturn(user);
      when(router.routeInformationProvider)
          .thenReturn(routeInformationProvider);
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(authRepository),
          routerProvider.overrideWithValue(router),
          notificationServiceProvider.overrideWithValue(notificationService),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        studyRepositoryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);
      repository = subscription.read();
      study = Study('study', 'me')..title = 'Study';
      repository.upsertLocally(study).markAsFetched();
    });

    ModelAction deleteAction() => repository
        .availableActions(study)
        .singleWhere((action) => action.type == StudyActionType.delete);

    void setRoute(String path) {
      when(routeInformationProvider.value)
          .thenReturn(RouteInformation(uri: Uri.parse(path)));
    }

    void verifyNoRedirect() {
      verifyNever(
        router.goNamed(
          RoutingIntents.studies.routeName,
          pathParameters: anyNamed('pathParameters'),
          queryParameters: anyNamed('queryParameters'),
          extra: anyNamed('extra'),
        ),
      );
    }

    test('dashboard deletion does not redirect', () async {
      setRoute(RoutingIntents.studies.route.path);
      when(apiClient.deleteStudy(study)).thenAnswer((_) => Future.value());

      await deleteAction().onExecute();

      verifyNoRedirect();
      verify(notificationService.show(Notifications.studyDeleted)).called(1);
    });

    test('detail deletion redirects only after persistence succeeds', () async {
      setRoute('/studies/study/edit');
      final persistence = Completer<void>();
      when(apiClient.deleteStudy(study)).thenAnswer((_) => persistence.future);

      final deletion = deleteAction().onExecute();
      await Future<void>.delayed(Duration.zero);
      verifyNoRedirect();

      persistence.complete();
      await deletion;

      verify(router.goNamed(RoutingIntents.studies.routeName)).called(1);
      verify(notificationService.show(Notifications.studyDeleted)).called(1);
    });

    test('failed detail deletion does not redirect or show success', () async {
      setRoute('/studies/study/edit');
      when(apiClient.deleteStudy(study)).thenThrow(StateError('delete failed'));

      await deleteAction().onExecute();

      verifyNoRedirect();
      verifyNever(notificationService.show(Notifications.studyDeleted));
      verify(notificationService.showMessage(tr.sync_failed)).called(1);
    });

    test('failed dashboard deletion still propagates', () async {
      setRoute(RoutingIntents.studies.route.path);
      when(apiClient.deleteStudy(study)).thenThrow(StateError('delete failed'));

      await expectLater(deleteAction().onExecute(), throwsA(isA<StateError>()));

      verifyNoRedirect();
      verifyNever(notificationService.show(Notifications.studyDeleted));
      verifyNever(notificationService.showMessage(any));
    });

    test(
      'redirect decision uses the route after persistence completes',
      () async {
        setRoute('/studies/study/edit');
        final persistence = Completer<void>();
        when(apiClient.deleteStudy(study))
            .thenAnswer((_) => persistence.future);

        final deletion = deleteAction().onExecute();
        await Future<void>.delayed(Duration.zero);
        setRoute(RoutingIntents.studies.route.path);
        persistence.complete();
        await deletion;

        verifyNoRedirect();
        verify(notificationService.show(Notifications.studyDeleted)).called(1);
      },
    );
  });

  test('a failed launch keeps the settings of the cached draft', () async {
    final apiClient = MockStudyUApiClient();
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(apiClient),
        authRepositoryProvider.overrideWithValue(MockAuthRepository()),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      studyRepositoryProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);
    final repository = subscription.read();
    final draft = Study('study', 'me')
      ..registryPublished = true
      ..resultSharing = ResultSharing.public;
    repository.upsertLocally(draft).markAsFetched();
    when(apiClient.fetchStudy('study')).thenAnswer((_) async => draft);
    when(apiClient.saveStudy(any)).thenThrow(Exception('offline'));

    final launched = draft.exactDuplicate()
      ..registryPublished = false
      ..resultSharing = ResultSharing.private;
    final errors = <Object>[];
    final changes = repository
        .watch(draft.id, fetchOnSubscribe: false)
        .listen((_) {}, onError: errors.add);
    addTearDown(changes.cancel);
    await repository.launch(launched);
    await pumpEventQueue();

    verify(apiClient.saveStudy(any)).called(1);
    expect(errors, isNotEmpty);
    final cached = repository.get(draft.id)!.model;
    expect(cached.status, StudyStatus.draft);
    expect(cached.registryPublished, isTrue);
    expect(cached.resultSharing, ResultSharing.public);
  });

  test('a launch waits until the participants are deleted', () async {
    final apiClient = MockStudyUApiClient();
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(apiClient),
        authRepositoryProvider.overrideWithValue(MockAuthRepository()),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      studyRepositoryProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);
    final repository = subscription.read();
    final draft = Study('study', 'me');
    repository.upsertLocally(draft).markAsFetched();
    when(apiClient.fetchStudy('study')).thenAnswer((_) async => draft);
    final cleanup = Completer<List<StudySubject>>();
    when(apiClient.deleteParticipants(any, any))
        .thenAnswer((_) => cleanup.future);
    when(apiClient.saveStudy(any)).thenAnswer(
      (invocation) async => invocation.positionalArguments.single as Study,
    );

    final launching = repository.launch(
      draft.exactDuplicate()..registryPublished = true,
    );
    await pumpEventQueue();
    verifyNever(apiClient.saveStudy(any));
    cleanup.complete([]);
    await launching;
    await pumpEventQueue();

    final cached = repository.get(draft.id)!.model;
    expect(cached.status, StudyStatus.running);
    expect(cached.registryPublished, isTrue);
  });

  group('StudyRepository.launch', () {
    late MockStudyUApiClient apiClient;
    late StudyRepository repository;
    late Study draft;

    setUp(() {
      apiClient = MockStudyUApiClient();
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        studyRepositoryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);
      repository = subscription.read();
      draft = Study('study', 'me')..participation = Participation.open;
      draft.participants = [StudySubject.fromStudy(draft, 'tester', [], null)];
      repository.upsertLocally(draft).markAsFetched();
      when(apiClient.deleteParticipants(any, any)).thenAnswer((_) async => []);
      when(apiClient.saveStudy(any)).thenAnswer(
        (invocation) async => invocation.positionalArguments.single as Study,
      );
    });

    test('deletes the test data of a draft and launches it', () async {
      when(apiClient.fetchStudy('study')).thenAnswer((_) async => draft);

      await repository.launch(draft.exactDuplicate());
      await pumpEventQueue();

      verify(apiClient.deleteStudyInvites('study')).called(1);
      verify(apiClient.deleteParticipants(any, argThat(hasLength(1))))
          .called(1);
      expect(repository.get('study')!.model.status, StudyStatus.running);
    });

    test(
      'deletes test participants who joined after the draft was opened',
      () async {
        final current = draft.exactDuplicate()
          ..participants = draft.participants;
        draft.participants = [];
        when(apiClient.fetchStudy('study')).thenAnswer((_) async => current);

        await repository.launch(draft.exactDuplicate());
        await pumpEventQueue();

        verify(apiClient.deleteParticipants(any, argThat(hasLength(1))))
            .called(1);
        final launched = repository.get('study')!.model;
        expect(launched.status, StudyStatus.running);
        expect(launched.participants, isEmpty);
      },
    );

    for (final status in [StudyStatus.running, StudyStatus.closed]) {
      test('changes nothing if the study is already ${status.name}', () async {
        final current = draft.exactDuplicate()..status = status;
        when(apiClient.fetchStudy('study')).thenAnswer((_) async => current);
        final update = expectLater(
          repository.watchChanges('study'),
          emitsThrough(isA<IsSaved<Study>>()),
        );

        await repository.launch(draft.exactDuplicate());
        await pumpEventQueue();

        verifyNever(apiClient.deleteStudyInvites(any));
        verifyNever(apiClient.deleteParticipants(any, any));
        verifyNever(apiClient.saveStudy(any));
        expect(repository.get('study')!.model, same(current));
        await update;
      });
    }

    test('changes nothing if the status cannot be read', () async {
      when(apiClient.fetchStudy('study')).thenThrow(Exception('offline'));
      final errors = <Object>[];
      final changes = repository
          .watch('study', fetchOnSubscribe: false)
          .listen((_) {}, onError: errors.add);
      addTearDown(changes.cancel);

      await repository.launch(draft.exactDuplicate());
      await pumpEventQueue();

      expect(errors, isNotEmpty);
      verifyNever(apiClient.deleteStudyInvites(any));
      verifyNever(apiClient.deleteParticipants(any, any));
      verifyNever(apiClient.saveStudy(any));
    });

    test('stays a draft if the participants cannot be deleted', () async {
      when(apiClient.fetchStudy('study')).thenAnswer((_) async => draft);
      when(apiClient.deleteParticipants(any, any))
          .thenAnswer((_) async => throw Exception('offline'));
      final errors = <Object>[];
      final changes = repository
          .watch('study', fetchOnSubscribe: false)
          .listen((_) {}, onError: errors.add);
      addTearDown(changes.cancel);

      await repository.launch(draft.exactDuplicate());
      await pumpEventQueue();

      expect(errors, hasLength(1));
      verifyNever(apiClient.saveStudy(any));
      final cached = repository.get('study')!.model;
      expect(cached.status, StudyStatus.draft);
      expect(cached.participants, hasLength(1));

      // The next try must work
      when(apiClient.deleteParticipants(any, any)).thenAnswer((_) async => []);
      await repository.launch(draft.exactDuplicate());
      await pumpEventQueue();
      expect(repository.get('study')!.model.status, StudyStatus.running);
    });

    test('ignores a second click while the launch is running', () async {
      when(apiClient.fetchStudy('study')).thenAnswer((_) async => draft);
      final cleanup = Completer<List<StudySubject>>();
      when(apiClient.deleteParticipants(any, any))
          .thenAnswer((_) => cleanup.future);

      await repository.launch(draft.exactDuplicate());
      await repository.launch(draft.exactDuplicate());
      await pumpEventQueue();
      cleanup.complete([]);
      await pumpEventQueue();

      verify(apiClient.deleteParticipants(any, any)).called(1);
      verify(apiClient.saveStudy(any)).called(1);
    });

    test('launches a study that was never saved', () async {
      repository.get('study')!.isLocalOnly = true;

      await repository.launch(draft.exactDuplicate());
      await pumpEventQueue();

      verify(apiClient.saveStudy(any)).called(1);
    });
  });

  group('StudyRepository.close', () {
    late MockStudyUApiClient apiClient;
    late StudyRepository repository;
    late Study study;

    setUp(() {
      apiClient = MockStudyUApiClient();
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        studyRepositoryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);
      repository = subscription.read();
      study = Study('study', 'me')
        ..title = 'Study'
        ..status = StudyStatus.running;
      repository.upsertLocally(study).markAsFetched();
    });

    test('waits for persistence before updating the cached study', () async {
      final persistence = Completer<Study>();
      late Study persistedStudy;
      when(apiClient.updateStudyColumns(any, any)).thenAnswer((invocation) {
        persistedStudy = invocation.positionalArguments.first as Study;
        return persistence.future;
      });

      final closing = repository.close(study);
      await Future<void>.delayed(Duration.zero);

      expect(persistedStudy.status, StudyStatus.closed);
      expect(study.status, StudyStatus.running);
      expect(repository.get(study.id)!.model.status, StudyStatus.running);

      persistence.complete(persistedStudy);
      await closing;

      expect(repository.get(study.id)!.model.status, StudyStatus.closed);
    });

    test('writes only the status', () async {
      when(apiClient.updateStudyColumns(any, any)).thenAnswer(
        (invocation) async => invocation.positionalArguments.first as Study,
      );

      await repository.close(study);

      verify(apiClient.updateStudyColumns(any, ['status'])).called(1);
      verifyNever(apiClient.saveStudy(any));
    });

    test('failed persistence leaves the cached study unchanged', () async {
      when(apiClient.updateStudyColumns(any, any))
          .thenThrow(StateError('save failed'));

      await expectLater(repository.close(study), throwsA(isA<StateError>()));

      expect(study.status, StudyStatus.running);
      expect(repository.get(study.id)!.model.status, StudyStatus.running);
    });
  });

  group('StudyRepository.saveSettings', () {
    late MockStudyUApiClient apiClient;
    late StudyRepository repository;

    setUp(() {
      apiClient = MockStudyUApiClient();
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        studyRepositoryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);
      repository = subscription.read();
      when(apiClient.saveStudy(any)).thenAnswer(
        (invocation) async => invocation.positionalArguments.single as Study,
      );
      when(apiClient.updateStudyColumns(any, any)).thenAnswer(
        (invocation) async => invocation.positionalArguments.first as Study,
      );
    });

    Study cachedStudy(StudyStatus status) {
      final study = Study('study', 'me')
        ..status = status
        ..registryPublished = true
        ..resultSharing = ResultSharing.public;
      repository.upsertLocally(study).markAsFetched();
      return study;
    }

    Study unpublished(Study study) => study.exactDuplicate()
      ..registryPublished = false
      ..resultSharing = ResultSharing.private;

    for (final status in [StudyStatus.running, StudyStatus.closed]) {
      test('writes only the settings of a ${status.name} study', () async {
        final study = cachedStudy(status);

        await repository.saveSettings(unpublished(study));
        await pumpEventQueue();

        final persisted =
            verify(
                  apiClient.updateStudyColumns(captureAny, [
                    'registry_published',
                    'result_sharing',
                  ]),
                ).captured.single
                as Study;
        expect(persisted.registryPublished, isFalse);
        expect(persisted.resultSharing, ResultSharing.private);
        verifyNever(apiClient.saveStudy(any));
        final cached = repository.get(study.id)!.model;
        expect(cached.registryPublished, isFalse);
        expect(cached.status, status);
      });
    }

    test('writes the full study while it is a draft', () async {
      final study = cachedStudy(StudyStatus.draft);

      await repository.saveSettings(unpublished(study));
      await pumpEventQueue();

      verify(apiClient.saveStudy(any)).called(1);
      verifyNever(apiClient.updateStudyColumns(any, any));
    });
  });
}
