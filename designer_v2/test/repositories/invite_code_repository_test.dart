@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/domain/study_invite.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/invite_code_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository_events.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show SupabaseClient, User;

final _refProvider = Provider<Ref>((ref) => ref);

class _MockAuthRepository() extends Mock implements IAuthRepository;

class _FakeStudyRepository(Study study) implements IStudyRepository {
  final WrappedModel<Study> _study = WrappedModel(study);
  final List<Study> upsertedStudies = [];
  int emitUpdateCount = 0;

  @override
  WrappedModel<Study>? get(ModelID modelId, {bool strict = false}) => _study;

  @override
  WrappedModel<Study> upsertLocally(Study model, {bool emitUpdate = false}) {
    upsertedStudies.add(model);
    _study.model = model;
    if (emitUpdate) {
      this.emitUpdate();
    }
    return _study;
  }

  @override
  void emitUpdate() {
    emitUpdateCount += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeApiClient() implements StudyUApi {
  final pages = <List<StudyInvite>>[];
  final deletedInvites = <StudyInvite>[];

  @override
  Future<List<StudyInvite>> fetchStudyInvitesPage(
    StudyID studyId, {
    required int offset,
    required int limit,
    String? query,
    InviteCodesSortColumn sortBy = InviteCodesSortColumn.code,
    bool ascending = true,
  }) async => pages.removeAt(0);

  @override
  Future<void> deleteStudyInvite(StudyInvite invite) async {
    deletedInvites.add(invite);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Study study;
  late _FakeStudyRepository studyRepository;
  late _FakeApiClient apiClient;
  late ProviderContainer container;
  late InviteCodeRepository repository;

  setUpAll(() {
    AppTranslation.setForTesting(AppLocalizationsEn());
    const url = 'https://example.supabase.co';
    setEnv(url, 'test', supabaseClient: SupabaseClient(url, 'test'));
  });

  setUp(() {
    study = Study('study-id', 'owner-id');
    studyRepository = _FakeStudyRepository(study);
    apiClient = _FakeApiClient();
    container = ProviderContainer();
    repository = InviteCodeRepository(
      studyId: study.id,
      apiClient: apiClient,
      authRepository: _MockAuthRepository(),
      studyRepository: studyRepository,
      ref: container.read(_refProvider),
    );
  });

  tearDown(() {
    repository.dispose();
    container.dispose();
  });

  test(
    'page cache evicts stale invites and preserves shared wrappers',
    () async {
      final firstA = StudyInvite('invite-a', study.id);
      final firstB = StudyInvite('invite-b', study.id);
      final nextB = StudyInvite('invite-b', study.id);
      final nextC = StudyInvite('invite-c', study.id);
      apiClient.pages.addAll([
        [firstA, firstB],
        [nextB, nextC],
      ]);

      await repository.fetchPage(offset: 0, limit: 2);
      final firstBWrapper = repository.get(firstB.code);

      await repository.fetchPage(offset: 2, limit: 2);

      expect(repository.get(firstA.code), isNull);
      expect(repository.get(nextB.code), same(firstBWrapper));
      expect(repository.get(nextC.code), isNotNull);
    },
  );

  test('page cache retains watched invites until the next refresh', () async {
    final watchedInvite = StudyInvite('invite-a', study.id);
    final nextInvite = StudyInvite('invite-b', study.id);
    apiClient.pages.addAll([
      [watchedInvite],
      [nextInvite],
      [nextInvite],
    ]);

    await repository.fetchPage(offset: 0, limit: 1);
    final watchedWrapper = repository.get(watchedInvite.code);
    final subscription = repository
        .watch(watchedInvite.code, fetchOnSubscribe: false)
        .listen((_) {});

    await repository.fetchPage(offset: 1, limit: 1);
    expect(repository.get(watchedInvite.code), same(watchedWrapper));

    await subscription.cancel();
    await repository.fetchPage(offset: 1, limit: 1);
    expect(repository.get(watchedInvite.code), isNull);
  });

  testWidgets('delete dialog explains who stays and what happens to answers', (
    tester,
  ) async {
    when(repository.authRepository.currentUser).thenReturn(
      User(
        id: study.userId,
        appMetadata: const {},
        userMetadata: null,
        aud: 'authenticated',
        createdAt: '',
      ),
    );
    final action = repository
        .availableActions(StudyInvite('invite-a', study.id))
        .singleWhere((action) => action.type == ModelActionType.delete);
    // Allow both action labels to fit with the wide Ahem test font.
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          textTheme: const TextTheme(labelLarge: TextStyle(fontSize: 10)),
        ),
        home: const Scaffold(),
      ),
    );
    final result = action.execute(tester.element(find.byType(Scaffold)));
    await tester.pumpAndSettle();

    expect(find.text('Delete invite code?'), findsOneWidget);
    expect(
      find.text(
        'Nobody new can join with invite code INVITE-A. '
        'Participants who already joined stay in the study, and their answers are kept.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await result;
  });

  test('delete uses the API and emits IsDeleted', () async {
    final invite = StudyInvite('invite-a', study.id);
    apiClient.pages.add([invite]);
    await repository.fetchPage(offset: 0, limit: 1);
    final deletedEvent = repository.watchAllChanges().firstWhere(
      (event) => event is IsDeleted<StudyInvite>,
    );

    await repository.delete(invite.code, runOptimistically: false);

    expect(apiClient.deletedInvites, [invite]);
    expect(await deletedEvent, isA<IsDeleted<StudyInvite>>());
    expect(repository.get(invite.code), isNull);
    expect(study.invites, isNull);
  });

  test(
    'delete detaches matching cached participants without removing them',
    () async {
      final invite = StudyInvite('invite-a', study.id);
      final matchedNormalized = StudySubject(
        'subject-1',
        study.id,
        'user-1',
        const [],
      )..inviteCode = 'INVITE-A';
      final matchedLegacy = StudySubject(
        'subject-2',
        study.id,
        'user-2',
        const [],
      )..inviteCode = ' invite-a ';
      final unaffected = StudySubject('subject-3', study.id, 'user-3', const [])
        ..inviteCode = 'INVITE-B';
      study.participants = [matchedNormalized, matchedLegacy, unaffected];
      apiClient.pages.add([invite]);
      await repository.fetchPage(offset: 0, limit: 1);

      await repository.delete(invite.code, runOptimistically: false);

      expect(study.participants, hasLength(3));
      expect(matchedNormalized.inviteCode, isNull);
      expect(matchedLegacy.inviteCode, isNull);
      expect(unaffected.inviteCode, 'INVITE-B');
      expect(studyRepository.upsertedStudies, [study]);
      expect(studyRepository.emitUpdateCount, 1);
    },
  );

  test('dispose closes all model change streams', () async {
    final allChangesSubscription = repository.watchAllChanges().listen((_) {});
    final inviteChangesSubscription = repository
        .watchChanges('invite-a')
        .listen((_) {});
    final allChangesDone = allChangesSubscription.asFuture<void>();
    final inviteChangesDone = inviteChangesSubscription.asFuture<void>();

    repository.dispose();

    await Future.wait([allChangesDone, inviteChangesDone]);
    await allChangesSubscription.cancel();
    await inviteChangesSubscription.cancel();
  });
}
