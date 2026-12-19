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

  group('StudyRepository status changes', () {
    late _CommandApi apiClient;
    late StudyRepository repository;
    late Study study;

    setUp(() {
      apiClient = _CommandApi();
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

    test(
      'launch waits for the server and preserves the draft on conflict',
      () async {
        study
          ..status = StudyStatus.draft
          ..serverVersion = '2026-12-18T12:00:00.123456Z';
        final response = Completer<Study>();
        apiClient.launch = (copy) {
          expect(copy.serverVersion, study.serverVersion);
          return response.future;
        };
        final launch = repository.launch(study);
        await Future<void>.delayed(Duration.zero);
        expect(repository.get(study.id)!.model.isDraft, isTrue);
        final failure = expectLater(launch, throwsA(isA<StateError>()));
        response.completeError(StateError('conflict'));
        await failure;
        verifyNever(apiClient.deleteParticipants(any, any));
        verifyNever(apiClient.saveStudy(any));
        expect(repository.get(study.id)!.model.isDraft, isTrue);
      },
    );

    test(
      'autosaves use the preceding commit and block stale launches',
      () async {
        study
          ..status = StudyStatus.draft
          ..serverVersion = 'v0';
        final first = Completer<Study>();
        final sent = <Study>[];
        when(apiClient.saveStudy(any)).thenAnswer((call) async {
          final copy = call.positionalArguments.single as Study;
          sent.add(copy);
          if (sent.length == 1) return await first.future;
          return copy.exactDuplicate()..serverVersion = 'v2';
        });
        final a = repository.saveEdit(
          study,
          (s) => s..schedule.blindInterventions = true,
        );
        final b = repository.saveEdit(study, (s) => s..title = 'Second edit');
        await expectLater(repository.launch(study), throwsStateError);
        await Future<void>.delayed(Duration.zero);
        expect(sent, hasLength(1));
        first.complete(sent.first.exactDuplicate()..serverVersion = 'v1');
        await Future.wait([a, b]);
        expect(sent.last.serverVersion, 'v1');
        expect(sent.last.schedule.blindInterventions, isTrue);
        expect(sent.last.title, 'Second edit');
        expect(repository.canLaunchDraft(study), isFalse);
        expect(
          repository.canLaunchDraft(repository.get(study.id)!.model),
          isTrue,
        );
      },
    );

    test('a later edit from a stale snapshot uses the last commit', () async {
      study
        ..status = StudyStatus.draft
        ..serverVersion = 'v0';
      final stale = study.exactDuplicate();
      final sent = <Study>[];
      var version = 0;
      when(apiClient.saveStudy(any)).thenAnswer((call) async {
        final copy = call.positionalArguments.single as Study;
        sent.add(copy);
        return copy.exactDuplicate()..serverVersion = 'v${++version}';
      });
      await repository.saveEdit(stale, (s) => s..title = 'One');
      await repository.saveEdit(stale, (s) => s..description = 'Two');
      expect(sent.map((s) => s.serverVersion), ['v0', 'v1']);
      expect(sent.last.title, 'One');
      expect(sent.last.description, 'Two');
      expect(repository.get(study.id)!.model.serverVersion, 'v2');
    });

    test('a rejected edit cancels dependent edits and blocks launch', () async {
      study
        ..status = StudyStatus.draft
        ..serverVersion = 'v0';
      when(apiClient.saveStudy(any)).thenThrow(StateError('conflict'));
      final a = repository.saveEdit(study, (s) => s..title = 'One');
      final b = repository.saveEdit(study, (s) => s..title = 'Two');
      await Future.wait([
        expectLater(a, throwsStateError),
        expectLater(b, throwsStateError),
      ]);
      verify(apiClient.saveStudy(any)).called(1);
      expect(repository.canLaunchDraft(study), isFalse);
    });

    test('waits for persistence before updating the cached study', () async {
      final persistence = Completer<Study>();
      late Study persistedStudy;
      apiClient.close = (copy) {
        persistedStudy = copy;
        return persistence.future;
      };

      final closing = repository.close(study);
      await Future<void>.delayed(Duration.zero);

      expect(persistedStudy.status, StudyStatus.closed);
      expect(study.status, StudyStatus.running);
      expect(repository.get(study.id)!.model.status, StudyStatus.running);

      persistence.complete(persistedStudy);
      await closing;

      expect(repository.get(study.id)!.model.status, StudyStatus.closed);
    });

    test('failed persistence leaves the cached study unchanged', () async {
      apiClient.close = (_) => throw StateError('save failed');

      await expectLater(repository.close(study), throwsA(isA<StateError>()));

      expect(study.status, StudyStatus.running);
      expect(repository.get(study.id)!.model.status, StudyStatus.running);
    });
  });
}

class _CommandApi() extends MockStudyUApiClient {
  late Future<Study> Function(Study) launch;
  late Future<Study> Function(Study) close;

  @override
  Future<Study> launchStudy(Study? study) => launch(study!);

  @override
  Future<Study> closeStudy(Study? study) => close(study!);
}
