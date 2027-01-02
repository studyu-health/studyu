// Pagination controller tests must run on the browser platform: the
// dashboard controller transitively imports `lib/features/account/study_import.dart`
// (via study_repository.dart's action callbacks) which uses `dart:js_interop`.
// Run with: `flutter test --platform chrome test/features/dashboard/dashboard_controller_pagination_test.dart`.
@TestOn('browser')
library;

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/search.dart'
    as dashboard_search;
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/dashboard/dashboard_controller.dart';
import 'package:studyu_designer_v2/features/dashboard/dashboard_navigation.dart';
import 'package:studyu_designer_v2/features/dashboard/dashboard_state.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter/filter_to_postgrest.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter/filter_types.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart'
    show StudyNotFoundException;
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/repositories/user_repository.dart';
import 'package:studyu_designer_v2/services/notification_service.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'dashboard_controller_pagination_test.mocks.dart';

@GenerateNiceMocks([
  MockSpec<StudyRepository>(),
  MockSpec<AuthRepository>(),
  MockSpec<UserRepository>(),
  MockSpec<sb.User>(),
])
Study _study(String id, {String? title}) {
  return Study.withId(id)
    ..id = id
    ..title = title ?? 'Study $id'
    ..status = StudyStatus.draft
    ..participation = Participation.invite
    ..resultSharing = ResultSharing.private
    ..registryPublished = false
    ..participantCount = 0
    ..activeSubjectCount = 0
    ..endedCount = 0;
}

class _PendingStudy(var Completer<Study> saved) extends Study {
  this : super.withId('new-study');

  int saveCount = 0;

  @override
  Future<Study> save({bool onlyUpdate = false}) {
    saveCount++;
    return saved.future;
  }
}

class _NewStudyDelegate(
  final Study study, {
  final Study? persisted,
  final Object? fetchError,
}) extends Fake implements IModelRepositoryDelegate<Study> {
  @override
  Study createNewInstance() => study;

  @override
  Future<Study> fetch(String id) async {
    if (fetchError != null) throw fetchError!;
    if (persisted?.id == id) return persisted!;
    throw StudyNotFoundException();
  }
}

class _Harness({
  Study? newStudy,
  DashboardDispatch? onDispatch,
  Set<String> pinnedIds = const {},
  StudiesPage? initialPage,
  List<Study> initialPinned = const [],
  Object? pinnedError,
  ({String? sortColumn, bool? sortAscending}) activeSort = (
    sortColumn: null,
    sortAscending: null,
  ),
  StudiesFilter? initialFilter,
}) {
  this {
    studyRepo = MockStudyRepository();
    if (newStudy != null) {
      when(studyRepo.delegate).thenReturn(_NewStudyDelegate(newStudy));
    }
    authRepo = MockAuthRepository();
    userRepo = MockUserRepository();
    user = MockUser();
    when(user.id).thenReturn('me');
    when(user.email).thenReturn('me@x.test');
    studyUUser = StudyUUser(
      id: 'me',
      email: 'me@x.test',
      preferences: Preferences(pinnedStudies: pinnedIds),
    );

    when(authRepo.currentUser).thenReturn(user);
    when(userRepo.fetchUser()).thenAnswer((_) async => studyUUser);
    when(userRepo.user).thenReturn(studyUUser);
    when(userRepo.getCustomPresets()).thenReturn(const []);
    when(userRepo.getActiveFilter(any))
        .thenReturn((presetId: null, filterGroup: null));
    when(userRepo.getActiveSort(any)).thenReturn(activeSort);

    final defaultPage =
        initialPage ?? const StudiesPage(studies: [], totalCount: 0);
    when(
      studyRepo.fetchPage(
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
    ).thenAnswer((_) async => defaultPage);

    if (pinnedError == null) {
      when(studyRepo.fetchPinned(any)).thenAnswer((_) async => initialPinned);
    } else {
      when(studyRepo.fetchPinned(any)).thenThrow(pinnedError);
    }

    container = ProviderContainer(
      overrides: [
        studyRepositoryProvider.overrideWithValue(studyRepo),
        authRepositoryProvider.overrideWithValue(authRepo),
        userRepositoryProvider.overrideWithValue(userRepo),
        dashboardDispatchProvider.overrideWithValue(onDispatch ?? (_) {}),
        dashboardMyStudiesDispatchProvider.overrideWithValue(() {
          myStudiesDispatchCount++;
          unawaited(controller.setStudiesFilter(null));
        }),
      ],
    );
    addTearDown(dispose);

    container.listen(
      dashboardControllerProvider,
      (_, _) {},
      fireImmediately: true,
    );

    // Mirror DashboardScreen.initState — the widget always kicks off a
    // setStudiesFilter call (with widget.filter, possibly null) after build.
    // The controller itself no longer drives an initial fetch from build();
    // setStudiesFilter is the single load path.
    container
        .read(dashboardControllerProvider.notifier)
        .setStudiesFilter(initialFilter);
  }

  late final MockStudyRepository studyRepo;
  late final MockAuthRepository authRepo;
  late final MockUserRepository userRepo;
  late final MockUser user;
  late final StudyUUser studyUUser;
  late final ProviderContainer container;
  int myStudiesDispatchCount = 0;
  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    container.dispose();
  }

  DashboardController get controller =>
      container.read(dashboardControllerProvider.notifier);

  DashboardState get state => container.read(dashboardControllerProvider);

  Completer<StudiesPage> holdPage() {
    final completer = Completer<StudiesPage>();
    when(
      studyRepo.fetchPage(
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
    ).thenAnswer((_) => completer.future);
    return completer;
  }

  Future<void> copyDraft(
    Study source,
    Study draft, {
    StudyActionType type = StudyActionType.duplicateDraft,
  }) async {
    when(studyRepo.duplicateAndSave(source)).thenAnswer((_) async => draft);
    when(studyRepo.availableActions(source))
        .thenReturn([ModelAction(type: type, label: 'copy', onExecute: () {})]);
    await controller
        .availableActions(source)
        .firstWhere((action) => action.type == type)
        .onExecute();
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  setUpAll(() => AppTranslation.setForTesting(AppLocalizationsEn()));

  group('DashboardController study creation', () {
    test('opens the editor only after the study is saved', () async {
      final saved = Completer<Study>();
      final study = _PendingStudy(saved);
      final openedStudies = <String>[];
      final h = _Harness(newStudy: study, onDispatch: openedStudies.add);
      addTearDown(() {
        if (!saved.isCompleted) saved.complete(study);
      });

      final creation = Future<void>.sync(h.controller.onClickNewStudy);
      expect(openedStudies, isEmpty);

      saved.complete(study);
      await creation;
      expect(openedStudies, [study.id]);
    });

    test('reports a failed save and allows a later creation attempt', () async {
      final saved = Completer<Study>();
      final study = _PendingStudy(saved);
      final openedStudies = <String>[];
      final h = _Harness(newStudy: study, onDispatch: openedStudies.add);
      final error = StateError('save failed');

      final notifications = h.container.read(notificationServiceProvider);
      addTearDown(notifications.dispose);
      final notification = notifications.watchNotifications().first;
      final creation = Future<void>.sync(h.controller.onClickNewStudy);
      saved.completeError(error);
      await creation;
      expect(openedStudies, isEmpty);
      expect(
        (await notification).message,
        'The study could not be created. Please try again.',
      );

      study.saved = Completer<Study>();
      final retry = h.controller.onClickNewStudy();
      study.saved.complete(study);
      await retry;
      expect(study.saveCount, 2);
      expect(openedStudies, [study.id]);
    });

    test(
      'retry opens the saved draft after a lost response without writing again',
      () async {
        final saved = Completer<Study>();
        final study = _PendingStudy(saved);
        final openedStudies = <String>[];
        final h = _Harness(newStudy: study, onDispatch: openedStudies.add);
        addTearDown(h.container.read(notificationServiceProvider).dispose);
        final creation = h.controller.onClickNewStudy();
        saved.completeError(StateError('response lost'));
        await creation;
        expect(openedStudies, isEmpty);

        final other = _PendingStudy(Completer<Study>())..id = 'another-id';
        other.saved.complete(other);
        when(h.studyRepo.delegate)
            .thenReturn(_NewStudyDelegate(other, persisted: study));
        await h.controller.onClickNewStudy();
        expect(openedStudies, [study.id]);
        expect(study.saveCount, 1);
        expect(other.saveCount, 0);
      },
    );

    test('retry does not write again when the draft lookup fails', () async {
      final saved = Completer<Study>();
      final study = _PendingStudy(saved);
      final openedStudies = <String>[];
      final h = _Harness(newStudy: study, onDispatch: openedStudies.add);
      final notifications = h.container.read(notificationServiceProvider);
      addTearDown(notifications.dispose);
      final creation = h.controller.onClickNewStudy();
      saved.completeError(StateError('response lost'));
      await creation;

      when(
        h.studyRepo.delegate,
      ).thenReturn(_NewStudyDelegate(study, fetchError: StateError('offline')));
      // The stream replays the notification of the first failure.
      final notification = notifications.watchNotifications().skip(1).first;
      await h.controller.onClickNewStudy();
      expect(
        (await notification).message,
        'The study could not be created. Please try again.',
      );
      expect(study.saveCount, 1);
      expect(openedStudies, isEmpty);

      when(h.studyRepo.delegate)
          .thenReturn(_NewStudyDelegate(study, persisted: study));
      await h.controller.onClickNewStudy();
      expect(study.saveCount, 1);
      expect(openedStudies, [study.id]);
    });

    test('ignores repeated creation clicks while saving', () async {
      final saved = Completer<Study>();
      final study = _PendingStudy(saved);
      final openedStudies = <String>[];
      final h = _Harness(newStudy: study, onDispatch: openedStudies.add);
      final first = h.controller.onClickNewStudy();
      final second = h.controller.onClickNewStudy();
      expect(study.saveCount, 1);
      saved.complete(study);
      await Future.wait([first, second]);
      expect(openedStudies, [study.id]);
    });

    test('opens only the study selected while a new draft is saving', () async {
      final saved = Completer<Study>();
      final study = _PendingStudy(saved);
      final openedStudies = <String>[];
      final h = _Harness(newStudy: study, onDispatch: openedStudies.add);

      final creation = h.controller.onClickNewStudy();
      h.controller.onSelectStudy(_study('existing-study'));
      saved.complete(study);
      await creation;

      expect(study.saveCount, 1);
      expect(openedStudies, ['existing-study']);
    });

    test(
      'opens the draft when creation is clicked after a selection',
      () async {
        final saved = Completer<Study>();
        final study = _PendingStudy(saved);
        final openedStudies = <String>[];
        final h = _Harness(newStudy: study, onDispatch: openedStudies.add);

        final creation = h.controller.onClickNewStudy();
        h.controller.onSelectStudy(_study('existing-study'));
        final repeated = h.controller.onClickNewStudy();
        saved.complete(study);
        await Future.wait([creation, repeated]);

        expect(study.saveCount, 1);
        expect(openedStudies, ['existing-study', study.id]);
      },
    );

    test('handles a failed save after disposal without notification', () async {
      final saved = Completer<Study>();
      final h = _Harness(newStudy: _PendingStudy(saved));
      final notifications = h.container.read(notificationServiceProvider);
      addTearDown(notifications.dispose);
      final messages = <Object>[];
      final subscription = notifications.watchNotifications().listen(
        messages.add,
      );
      addTearDown(subscription.cancel);
      final creation = h.controller.onClickNewStudy();
      h.dispose();
      saved.completeError(StateError('save failed'));
      await creation;
      expect(messages, isEmpty);
    });

    test('does not navigate after the dashboard is disposed', () async {
      final saved = Completer<Study>();
      final study = _PendingStudy(saved);
      final openedStudies = <String>[];
      final h = _Harness(newStudy: study, onDispatch: openedStudies.add);

      final creation = Future<void>.sync(h.controller.onClickNewStudy);
      h.dispose();
      saved.complete(study);
      await creation;
      expect(openedStudies, isEmpty);
    });
  });

  group('DashboardController pagination', () {
    test('initial fetch requests page 0 with default params', () async {
      final h = _Harness(
        initialPage: StudiesPage(
          studies: List.generate(25, (i) => _study('s$i')),
          totalCount: 60,
        ),
      );
      await h.settle();

      verify(
        h.studyRepo.fetchPage(
          offset: 0,
          limit: DashboardState.pageSize,
          sortBy: StudiesTableColumn.createdAt,
          ascending: false,
          preset: StudiesFilter.owned,
          currentUser: h.user,
          searchQuery: '',
          advancedFilter: anyNamed('advancedFilter'),
          excludeIds: anyNamed('excludeIds'),
        ),
      ).called(greaterThanOrEqualTo(1));

      expect(h.state.loadedStudies, hasLength(25));
      expect(h.state.totalCount, 60);
      expect(h.state.hasMore, isTrue);
      expect(h.state.isLoadingInitial, isFalse);
    });

    test('keeps the initial count loading until the total is known', () async {
      final h = _Harness();
      final pageCompleter = Completer<StudiesPage>();
      final totalCompleter = Completer<StudiesPage>();
      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer((invocation) {
        final limit = invocation.namedArguments[#limit] as int;
        return limit == 1 ? totalCompleter.future : pageCompleter.future;
      });

      await Future<void>.delayed(Duration.zero);
      pageCompleter.complete(
        StudiesPage(studies: [_study('s1')], totalCount: 4),
      );
      await h.settle();

      expect(h.state.loadedStudies, hasLength(1));
      expect(h.state.isLoadingInitial, isTrue);

      totalCompleter.complete(const StudiesPage(studies: [], totalCount: 4));
      await h.settle();

      expect(h.state.isLoadingInitial, isFalse);
      expect(h.state.displayTotalStudyCount, 4);
    });

    for (final change in ['sort', 'filter', 'search']) {
      test('$change retains rows until replacement results arrive', () async {
        final h = _Harness(
          initialFilter: StudiesFilter.all,
          pinnedIds: {'p'},
          initialPinned: [_study('p')],
          initialPage: StudiesPage(studies: [_study('a')], totalCount: 40),
        );
        await h.settle();
        final pending = h.holdPage();

        switch (change) {
          case 'sort':
            h.controller.setSorting(StudiesTableColumn.title, true);
          case 'filter':
            unawaited(
              h.controller.updateFilter(
                FilterGroup(
                  children: [
                    FilterCondition(
                      property: StudyProperty.participantCount,
                      operator: FilterOperator.greaterThan,
                      value: 5,
                    ),
                  ],
                ),
              ),
            );
          case 'search':
            await h.controller.filterStudies('no match');
            expect(h.state.displayedStudies.requireValue.map((s) => s.id), [
              'p',
              'a',
            ]);
            await Future<void>.delayed(const Duration(milliseconds: 350));
        }
        await h.settle();

        expect(h.state.isLoadingInitial, isFalse);
        expect(h.state.isRefreshing, isTrue);
        expect(h.state.displayedStudies.requireValue.map((s) => s.id), [
          'p',
          'a',
        ]);
        clearInteractions(h.studyRepo);
        await h.controller.loadMore();
        verifyZeroInteractions(h.studyRepo);

        pending.complete(const StudiesPage(studies: [], totalCount: 0));
        await h.settle();
        expect(h.state.isRefreshing, isFalse);
        expect(h.state.retainedStudies, isNull);
        expect(h.state.loadedStudies, isEmpty);
      });
    }

    test('failed search retains rows and retry replaces them', () async {
      final h = _Harness(
        initialPage: StudiesPage(studies: [_study('a')], totalCount: 1),
      );
      await h.settle();
      final pending = h.holdPage();
      await h.controller.filterStudies('no match');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final error = StateError('refresh failed');
      pending.completeError(error);
      await h.settle();

      expect(h.state.isRefreshing, isFalse);
      expect(h.state.loadError, same(error));
      expect(h.state.displayedStudies.requireValue.map((s) => s.id), ['a']);

      final retryPage = h.holdPage();
      final retry = h.controller.retry();
      expect(h.state.displayedStudies.requireValue.map((s) => s.id), ['a']);
      retryPage.complete(const StudiesPage(studies: [], totalCount: 0));
      await retry;
      expect(h.state.displayedStudies.requireValue, isEmpty);
      expect(h.state.loadError, isNull);
    });

    test(
      'unpin keeps the only row visible and blocks repeat actions',
      () async {
        final pinned = _study('p');
        final h = _Harness(
          initialFilter: StudiesFilter.all,
          pinnedIds: {'p'},
          initialPinned: [pinned],
        );
        await h.settle();
        final save = Completer<StudyUUser>();
        when(h.userRepo.updatePreferences(PreferenceAction.pinOff, 'p'))
            .thenAnswer((_) => save.future);
        final page = h.holdPage();

        final action = h.controller.pinOffStudy('p');
        await h.controller.pinOffStudy('p');
        expect(h.state.pendingStudyIds, {'p'});
        verify(h.userRepo.updatePreferences(PreferenceAction.pinOff, 'p'))
            .called(1);
        expect(h.state.displayedStudies.requireValue, [pinned]);

        h.studyUUser.preferences.pinnedStudies.clear();
        save.complete(h.studyUUser);
        await h.settle();
        expect(h.state.pinnedStudiesList, isEmpty);
        expect(h.state.isLoadingInitial, isFalse);
        expect(h.state.isRefreshing, isTrue);
        expect(h.state.pendingStudyIds, {'p'});
        expect(h.state.displayedStudies.requireValue, [pinned]);

        page.complete(StudiesPage(studies: [pinned], totalCount: 1));
        await action;
        expect(h.state.displayedStudies.requireValue, [pinned]);
        expect(h.state.isRefreshing, isFalse);
        expect(h.state.pendingStudyIds, isEmpty);
      },
    );

    test('failed pin keeps rows and releases the action lock', () async {
      final study = _study('a');
      final h = _Harness(
        initialPage: StudiesPage(studies: [study], totalCount: 1),
      );
      await h.settle();
      final error = StateError('save failed');
      when(h.userRepo.updatePreferences(PreferenceAction.pin, 'a'))
          .thenAnswer((_) => Future<StudyUUser>.error(error));

      await h.controller.pinStudy('a');
      expect(h.state.displayedStudies.requireValue, [study]);
      expect(h.state.pendingStudyIds, isEmpty);
      expect(h.state.loadError, same(error));
    });

    test(
      'duplicate stays busy through refresh and blocks repeat actions',
      () async {
        final study = _study('a');
        final h = _Harness(
          initialPage: StudiesPage(studies: [study], totalCount: 1),
        );
        await h.settle();
        final save = Completer<Study>();
        var executions = 0;
        when(h.studyRepo.duplicateAndSave(study)).thenAnswer((_) {
          executions++;
          return save.future;
        });
        when(h.studyRepo.availableActions(study)).thenReturn([
          ModelAction(
            type: StudyActionType.duplicate,
            label: 'duplicate',
            onExecute: () {},
          ),
        ]);
        final page = h.holdPage();
        final action = h.controller
            .availableActions(study)
            .firstWhere((action) => action.type == StudyActionType.duplicate);
        final execution = action.onExecute();
        await action.onExecute();
        expect(executions, 1);
        expect(h.state.pendingStudyIds, {'a'});

        save.complete(_study('copy'));
        await h.settle();
        await action.onExecute();
        expect(executions, 1);
        expect(h.state.pendingStudyIds, {'a'});
        expect(h.state.displayedStudies.requireValue.map((study) => study.id), [
          'copy',
          'a',
        ]);

        page.complete(StudiesPage(studies: [study], totalCount: 1));
        await execution;
        expect(h.state.pendingStudyIds, isEmpty);
        expect(h.state.displayedStudies.requireValue, hasLength(2));
      },
    );

    test(
      'copied draft stays separate and pagination does not skip rows',
      () async {
        final source = _study('public')..status = StudyStatus.running;
        final copy = _study('copy');
        final h = _Harness(initialFilter: StudiesFilter.public);
        await h.settle();
        final serverRows = [...List.generate(40, (i) => _study('s$i')), copy];
        final offsets = <int>[];
        when(
          h.studyRepo.fetchPage(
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
        ).thenAnswer((call) async {
          final excluded = call.namedArguments[#excludeIds] as List<String>;
          final rows = serverRows
              .where((study) => !excluded.contains(study.id))
              .toList();
          final offset = call.namedArguments[#offset] as int;
          final limit = call.namedArguments[#limit] as int;
          if (limit > 1) offsets.add(offset);
          return StudiesPage(
            studies: rows.skip(offset).take(limit).toList(),
            totalCount: rows.length,
          );
        });
        await h.copyDraft(source, copy);
        expect(h.myStudiesDispatchCount, 1);
        expect(h.state.studiesFilter, StudiesFilter.owned);
        expect(
          h.state.loadedStudies.map((study) => study.id),
          List.generate(20, (i) => 's$i'),
        );
        expect(h.state.displayedStudies.requireValue.first, same(copy));
        await h.controller.loadMore();
        expect(offsets, [0, 20]);
        expect(h.state.displayedStudies.requireValue.map((study) => study.id), [
          'copy',
          ...List.generate(40, (i) => 's$i'),
        ]);
        expect(h.state.hasMore, isFalse);
        expect(h.state.displayTotalStudyCount, 41);
      },
    );

    for (final type in [
      StudyActionType.duplicate,
      StudyActionType.duplicateDraft,
    ]) {
      test(
        '$type on my studies shows and highlights copy without navigating',
        () async {
          final h = _Harness();
          await h.settle();
          final copy = _study('copy');
          await h.copyDraft(_study('source'), copy, type: type);
          expect(h.myStudiesDispatchCount, 0);
          expect(h.state.displayedStudies.requireValue, [copy]);
          expect(h.state.copiedStudy, same(copy));
          expect(h.state.highlightedStudyId, copy.id);
        },
      );
    }

    test(
      'copied draft remains visible outside saved filters and search',
      () async {
        final h = _Harness(initialFilter: StudiesFilter.public);
        await h.settle();
        final active = FilterGroup(
          children: [
            FilterCondition(
              property: StudyProperty.status,
              operator: FilterOperator.equals,
              value: StudyStatus.running.name,
            ),
          ],
        );
        when(h.userRepo.getActiveFilter('my_studies'))
            .thenReturn((presetId: 'running', filterGroup: active));
        await h.controller.filterStudies('different title');
        await h.copyDraft(_study('source'), _study('copy'));
        expect(h.state.activeFilter, active);
        expect(h.state.query, 'different title');
        expect(h.state.displayedStudies.requireValue.map((study) => study.id), [
          'copy',
        ]);
        await h.controller.updateFilter(FilterGroup());
        expect(h.state.copiedStudy, isNull);
        expect(h.state.displayedStudies.requireValue, isEmpty);
      },
    );

    test(
      'copy as draft failure stays on public studies without highlight',
      () async {
        final publicStudy = _study('public')..status = StudyStatus.running;
        final error = StateError('copy failed');
        final h = _Harness(
          initialFilter: StudiesFilter.public,
          initialPage: StudiesPage(studies: [publicStudy], totalCount: 1),
        );
        await h.settle();
        when(h.studyRepo.duplicateAndSave(publicStudy))
            .thenAnswer((_) => Future<Study>.error(error));
        when(h.studyRepo.availableActions(publicStudy)).thenReturn([
          ModelAction(
            type: StudyActionType.duplicateDraft,
            label: 'copy as draft',
            onExecute: () {
              fail('controller should use duplicateAndSave return value');
            },
          ),
        ]);

        final action = h.controller
            .availableActions(publicStudy)
            .firstWhere(
              (action) => action.type == StudyActionType.duplicateDraft,
            );

        await action.onExecute();
        await h.settle();

        expect(h.myStudiesDispatchCount, 0);
        expect(h.state.studiesFilter, StudiesFilter.public);
        expect(h.state.loadError, same(error));
        expect(h.state.highlightedStudyId, isNull);
      },
    );

    test('highlight expires without removing the copied draft', () {
      fakeAsync((async) {
        final h = _Harness();
        async.flushMicrotasks();
        final source = _study('source');
        final copy = _study('copy');
        when(h.studyRepo.duplicateAndSave(source))
            .thenAnswer((_) async => copy);
        when(h.studyRepo.availableActions(source)).thenReturn([
          ModelAction(
            type: StudyActionType.duplicateDraft,
            label: 'copy',
            onExecute: () {},
          ),
        ]);
        h.controller
            .availableActions(source)
            .firstWhere(
              (action) => action.type == StudyActionType.duplicateDraft,
            )
            .onExecute();
        async.flushMicrotasks();
        expect(h.state.highlightedStudyId, copy.id);
        async.elapse(const Duration(milliseconds: 1499));
        expect(h.state.highlightedStudyId, copy.id);
        async.elapse(const Duration(milliseconds: 1));
        expect(h.state.highlightedStudyId, isNull);
        expect(h.state.displayedStudies.requireValue, [copy]);
      });
    });

    for (final change in ['page', 'sort', 'search', 'delete']) {
      test('$change clears the separate copied row', () async {
        final h = _Harness();
        await h.settle();
        final copy = _study('copy');
        await h.copyDraft(_study('source'), copy);
        switch (change) {
          case 'page':
            await h.controller.setStudiesFilter(StudiesFilter.public);
          case 'sort':
            h.controller.setSorting(StudiesTableColumn.title, true);
          case 'search':
            await h.controller.filterStudies('other');
          case 'delete':
            when(h.studyRepo.availableActions(copy)).thenReturn([
              ModelAction(
                type: StudyActionType.delete,
                label: 'delete',
                onExecute: () {},
              ),
            ]);
            await h.controller
                .availableActions(copy)
                .firstWhere((action) => action.type == StudyActionType.delete)
                .onExecute();
        }
        expect(h.state.copiedStudy, isNull);
        expect(
          h.state.displayedStudies.asData?.value.map((study) => study.id),
          isNot(contains(copy.id)),
        );
      });
    }

    test('saved copy remains visible when dashboard reload fails', () async {
      final h = _Harness(initialFilter: StudiesFilter.public);
      await h.settle();
      final error = StateError('reload failed');
      when(
        h.studyRepo.fetchPage(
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
      ).thenThrow(error);
      await h.copyDraft(_study('source'), _study('copy'));
      expect(h.state.loadError, same(error));
      expect(h.state.displayedStudies.requireValue.map((study) => study.id), [
        'copy',
      ]);
    });

    test('copy retains earlier drafts until retry replaces the rows', () async {
      final h = _Harness();
      await h.settle();
      final first = _study('copy-1');
      final second = _study('copy-2');
      await h.copyDraft(_study('source'), first);

      final page = h.holdPage();
      final copying = h.copyDraft(_study('source'), second);
      await h.settle();
      expect(h.state.displayedStudies.requireValue, [second, first]);
      expect(h.state.fetchedStudyCount, 0);
      page.completeError(StateError('reload failed'));
      await copying;
      expect(h.state.displayedStudies.requireValue, [second, first]);

      final replacement = h.holdPage();
      final retry = h.controller.retry();
      expect(h.state.displayedStudies.requireValue, [second, first]);
      replacement.complete(StudiesPage(studies: [first], totalCount: 1));
      await retry;
      expect(h.state.retainedStudies, isNull);
      expect(h.state.loadError, isNull);
      expect(h.state.displayedStudies.requireValue, [second, first]);
      expect(h.state.fetchedStudyCount, 1);
      expect(h.state.displayTotalStudyCount, 2);
    });

    test('new copy highlight expires after a failed reload', () {
      fakeAsync((async) {
        final publicStudy = _study('public')..status = StudyStatus.running;
        final firstDraft = _study('copy-1');
        final secondDraft = _study('copy-2');
        final error = StateError('reload failed');
        final h = _Harness(
          initialFilter: StudiesFilter.public,
          initialPage: StudiesPage(studies: [publicStudy], totalCount: 1),
        );
        async.flushMicrotasks();
        clearInteractions(h.studyRepo);

        var duplicateCount = 0;
        when(h.studyRepo.duplicateAndSave(publicStudy)).thenAnswer((_) async {
          duplicateCount++;
          return duplicateCount == 1 ? firstDraft : secondDraft;
        });
        var reloadCount = 0;
        when(
          h.studyRepo.fetchPage(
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
        ).thenAnswer((_) {
          reloadCount++;
          if (reloadCount <= 2) {
            return Future.value(const StudiesPage(studies: [], totalCount: 0));
          }
          return Future<StudiesPage>.error(error);
        });
        when(h.studyRepo.availableActions(publicStudy)).thenReturn([
          ModelAction(
            type: StudyActionType.duplicateDraft,
            label: 'copy as draft',
            onExecute: () {
              fail('controller should use duplicateAndSave return value');
            },
          ),
        ]);

        final action = h.controller
            .availableActions(publicStudy)
            .firstWhere(
              (action) => action.type == StudyActionType.duplicateDraft,
            );

        Future<void>.sync(action.onExecute);
        async.flushMicrotasks();
        expect(h.state.highlightedStudyId, firstDraft.id);
        async.elapse(const Duration(milliseconds: 1000));

        Future<void>.sync(action.onExecute);
        async.flushMicrotasks();
        expect(h.state.loadError, same(error));
        expect(h.state.highlightedStudyId, secondDraft.id);
        expect(h.state.displayedStudies.requireValue, [
          secondDraft,
          firstDraft,
        ]);

        async.elapse(const Duration(milliseconds: 500));
        expect(h.state.highlightedStudyId, secondDraft.id);
        async.elapse(const Duration(milliseconds: 1000));
        async.flushMicrotasks();

        expect(h.state.highlightedStudyId, isNull);
      });
    });

    test('hasMore is false when total <= loaded', () async {
      final h = _Harness(
        initialPage: StudiesPage(
          studies: List.generate(10, (i) => _study('s$i')),
          totalCount: 10,
        ),
      );
      await h.settle();
      expect(h.state.hasMore, isFalse);
    });

    test('loadMore appends next page with offset', () async {
      final h = _Harness();
      // First call: full page.
      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer(
        (inv) async => StudiesPage(
          studies: List.generate(
            25,
            (i) => _study('s${(inv.namedArguments[#offset] as int) + i}'),
          ),
          totalCount: 60,
        ),
      );
      await h.settle();
      expect(h.state.loadedStudies.first.id, 's0');

      await h.controller.loadMore();
      await h.settle();

      expect(h.state.loadedStudies, hasLength(50));
      expect(h.state.loadedStudies[25].id, 's25');
      expect(h.state.hasMore, isTrue);
    });

    test('loadMore is a no-op when hasMore is false', () async {
      final h = _Harness(
        initialPage: StudiesPage(
          studies: List.generate(5, (i) => _study('s$i')),
          totalCount: 5,
        ),
      );
      await h.settle();
      clearInteractions(h.studyRepo);

      await h.controller.loadMore();
      await h.settle();

      verifyNever(
        h.studyRepo.fetchPage(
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
      );
    });

    test('loadMore is a no-op while a load is in flight', () async {
      final h = _Harness();
      final firstPage = StudiesPage(
        studies: List.generate(25, (i) => _study('s$i')),
        totalCount: 100,
      );
      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer((_) async => firstPage);
      await h.settle();
      clearInteractions(h.studyRepo);

      // Hold the next page open via a manual completer.
      final completer = Completer<StudiesPage>();
      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer((_) => completer.future);

      // Two rapid loadMore calls — only the first should hit the repo.
      final firstLoad = h.controller.loadMore();
      final secondLoad = h.controller.loadMore();
      await Future<void>.delayed(Duration.zero);

      verify(
        h.studyRepo.fetchPage(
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
      ).called(1);

      completer.complete(
        StudiesPage(
          studies: List.generate(25, (i) => _study('p${i + 25}')),
          totalCount: 100,
        ),
      );
      await Future.wait([firstLoad, secondLoad]);
    });

    test('setSorting resets pagination and reloads with new sort', () async {
      final h = _Harness(
        initialPage: StudiesPage(
          studies: List.generate(25, (i) => _study('s$i')),
          totalCount: 100,
        ),
      );
      await h.settle();
      clearInteractions(h.studyRepo);

      h.controller.setSorting(StudiesTableColumn.title, true);
      await h.settle();

      verify(
        h.studyRepo.fetchPage(
          offset: 0,
          limit: DashboardState.pageSize,
          sortBy: StudiesTableColumn.title,
          ascending: true,
          preset: anyNamed('preset'),
          currentUser: anyNamed('currentUser'),
          searchQuery: anyNamed('searchQuery'),
          advancedFilter: anyNamed('advancedFilter'),
          excludeIds: anyNamed('excludeIds'),
        ),
      ).called(1);
      expect(h.state.sortByColumn, StudiesTableColumn.title);
      expect(h.state.sortAscending, isTrue);
    });

    test(
      'setStudiesFilter resets pagination and reloads with new preset',
      () async {
        final h = _Harness();
        await h.settle();
        clearInteractions(h.studyRepo);

        await h.controller.setStudiesFilter(StudiesFilter.public);
        await h.settle();

        verify(
          h.studyRepo.fetchPage(
            offset: 0,
            limit: DashboardState.pageSize,
            sortBy: anyNamed('sortBy'),
            ascending: anyNamed('ascending'),
            preset: StudiesFilter.public,
            currentUser: anyNamed('currentUser'),
            searchQuery: anyNamed('searchQuery'),
            advancedFilter: anyNamed('advancedFilter'),
            excludeIds: anyNamed('excludeIds'),
          ),
        ).called(1);
        expect(h.state.studiesFilter, StudiesFilter.public);
      },
    );

    test('search query change is debounced before triggering reload', () {
      fakeAsync((async) {
        final h = _Harness();
        async.flushMicrotasks();
        clearInteractions(h.studyRepo);

        h.controller.filterStudies('foo');
        async.elapse(const Duration(milliseconds: 50));
        verifyNever(
          h.studyRepo.fetchPage(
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
        );

        async.elapse(const Duration(milliseconds: 300));
        async.flushMicrotasks();
        verify(
          h.studyRepo.fetchPage(
            offset: 0,
            limit: anyNamed('limit'),
            sortBy: anyNamed('sortBy'),
            ascending: anyNamed('ascending'),
            preset: anyNamed('preset'),
            currentUser: anyNamed('currentUser'),
            searchQuery: 'foo',
            advancedFilter: anyNamed('advancedFilter'),
            excludeIds: anyNamed('excludeIds'),
          ),
        ).called(1);
      });
    });

    test('rapid keystrokes only trigger one fetch (debounce coalesces)', () {
      fakeAsync((async) {
        final h = _Harness();
        async.flushMicrotasks();
        clearInteractions(h.studyRepo);

        h.controller.filterStudies('f');
        async.elapse(const Duration(milliseconds: 50));
        h.controller.filterStudies('fo');
        async.elapse(const Duration(milliseconds: 50));
        h.controller.filterStudies('foo');
        async.elapse(const Duration(milliseconds: 301));
        async.flushMicrotasks();

        verify(
          h.studyRepo.fetchPage(
            offset: anyNamed('offset'),
            limit: anyNamed('limit'),
            sortBy: anyNamed('sortBy'),
            ascending: anyNamed('ascending'),
            preset: anyNamed('preset'),
            currentUser: anyNamed('currentUser'),
            searchQuery: 'foo',
            advancedFilter: anyNamed('advancedFilter'),
            excludeIds: anyNamed('excludeIds'),
          ),
        ).called(1);
      });
    });

    test('stale fetch responses are discarded by token mechanism', () async {
      final h = _Harness();
      await h.settle();
      clearInteractions(h.studyRepo);

      // First reload (filter=public) — will be intentionally slow.
      final slowCompleter = Completer<StudiesPage>();
      // Second reload (filter=all) — fast.
      final fastPage = StudiesPage(
        studies: [_study('fast1'), _study('fast2')],
        totalCount: 2,
      );

      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer((invocation) {
        final limit = invocation.namedArguments[#limit] as int;
        final preset = invocation.namedArguments[#preset] as StudiesFilter;
        if (limit == DashboardState.pageSize &&
            preset == StudiesFilter.public) {
          return slowCompleter.future;
        }
        return Future.value(fastPage);
      });

      // Kick off the slow reload.
      h.controller.setStudiesFilter(StudiesFilter.public);
      await Future<void>.delayed(Duration.zero);

      // Trigger the second reload while the first is still pending.
      h.controller.setStudiesFilter(StudiesFilter.all);
      await h.settle();

      expect(h.state.loadedStudies.map((s) => s.id), ['fast1', 'fast2']);

      // Now resolve the slow first call — its result must NOT overwrite state.
      slowCompleter.complete(
        StudiesPage(studies: [_study('slow1'), _study('slow2')], totalCount: 2),
      );
      await h.settle();
      expect(h.state.loadedStudies.map((s) => s.id), ['fast1', 'fast2']);
    });

    test('in-flight fetches do not update state after disposal', () async {
      final studyRepo = MockStudyRepository();
      final authRepo = MockAuthRepository();
      final userRepo = MockUserRepository();
      final user = MockUser();
      final studyUUser = StudyUUser(
        id: 'me',
        email: 'me@x.test',
        preferences: Preferences(),
      );
      when(user.id).thenReturn('me');
      when(user.email).thenReturn('me@x.test');
      when(authRepo.currentUser).thenReturn(user);
      when(userRepo.fetchUser()).thenAnswer((_) async => studyUUser);
      when(userRepo.user).thenReturn(studyUUser);
      when(userRepo.getCustomPresets()).thenReturn(const []);
      when(userRepo.getActiveFilter(any))
          .thenReturn((presetId: null, filterGroup: null));
      when(userRepo.getActiveSort(any))
          .thenReturn((sortColumn: null, sortAscending: null));
      final pageCompleter = Completer<StudiesPage>();
      when(
        studyRepo.fetchPage(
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
      ).thenAnswer((_) => pageCompleter.future);

      final container = ProviderContainer(
        overrides: [
          studyRepositoryProvider.overrideWithValue(studyRepo),
          authRepositoryProvider.overrideWithValue(authRepo),
          userRepositoryProvider.overrideWithValue(userRepo),
          dashboardDispatchProvider.overrideWithValue((_) {}),
          dashboardMyStudiesDispatchProvider.overrideWithValue(() {}),
        ],
      );
      final subscription = container.listen(
        dashboardControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final loading = container
          .read(dashboardControllerProvider.notifier)
          .setStudiesFilter(null);
      await Future<void>.delayed(Duration.zero);

      subscription.close();
      container.dispose();
      pageCompleter.complete(const StudiesPage(studies: [], totalCount: 0));

      await loading;
    });

    test(
      'UnsupportedFilterException flips advancedFilterUnsupported',
      () async {
        final h = _Harness();
        await h.settle();
        clearInteractions(h.studyRepo);

        when(
          h.studyRepo.fetchPage(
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
        ).thenAnswer(
          (_) async => throw const UnsupportedFilterException('unsupported'),
        );

        await h.controller.updateFilter(
          FilterGroup(
            children: [
              FilterCondition(
                property: StudyProperty.participantCount,
                operator: FilterOperator.greaterThan,
                value: 5,
              ),
            ],
          ),
        );
        await h.settle();

        expect(h.state.advancedFilterUnsupported, isTrue);
        expect(h.state.loadedStudies, isEmpty);
        expect(h.state.hasMore, isFalse);
      },
    );

    test('pinStudy moves a loaded study locally without reloading', () async {
      final h = _Harness(
        initialPage: StudiesPage(
          studies: [_study('a'), _study('b'), _study('c')],
          totalCount: 3,
        ),
      );
      await h.settle();

      var currentUser = h.studyUUser;
      when(h.userRepo.user).thenAnswer((_) => currentUser);
      final updatedUser = StudyUUser(
        id: 'me',
        email: 'me@x.test',
        preferences: Preferences(pinnedStudies: {'b'}),
      );
      when(h.userRepo.updatePreferences(any, any)).thenAnswer((_) async {
        currentUser = updatedUser;
        return updatedUser;
      });
      clearInteractions(h.studyRepo);

      await h.controller.pinStudy('b');

      expect(h.state.loadedStudies.map((s) => s.id), ['a', 'c']);
      expect(h.state.pinnedStudiesList.map((s) => s.id), ['b']);
      expect(h.state.totalCount, 2);
      expect(h.state.pageTotalCount, 2);
      expect(h.state.hasMore, isFalse);
      verifyNever(
        h.studyRepo.fetchPage(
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
      );
      verifyNever(h.studyRepo.fetchPinned(any));
    });

    test('pinStudy reloads when the study is not loaded', () async {
      final h = _Harness(
        initialPage: StudiesPage(
          studies: [_study('a'), _study('b')],
          totalCount: 2,
        ),
      );
      await h.settle();

      var currentUser = h.studyUUser;
      when(h.userRepo.user).thenAnswer((_) => currentUser);
      final updatedUser = StudyUUser(
        id: 'me',
        email: 'me@x.test',
        preferences: Preferences(pinnedStudies: {'missing'}),
      );
      when(h.userRepo.updatePreferences(any, any)).thenAnswer((_) async {
        currentUser = updatedUser;
        return updatedUser;
      });
      when(h.studyRepo.fetchPinned(any))
          .thenAnswer((_) async => [_study('missing')]);
      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer(
        (_) async =>
            StudiesPage(studies: [_study('a'), _study('b')], totalCount: 2),
      );
      clearInteractions(h.studyRepo);

      await h.controller.pinStudy('missing');
      await h.settle();

      verify(h.studyRepo.fetchPinned(any)).called(1);
      verify(
        h.studyRepo.fetchPage(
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
      ).called(greaterThanOrEqualTo(1));
      expect(h.state.pinnedStudiesList.map((s) => s.id), ['missing']);
    });

    test('pinOffStudy reloads the unpinned study in server order', () async {
      final h = _Harness(
        pinnedIds: {'p'},
        initialPage: StudiesPage(studies: [_study('a')], totalCount: 1),
        initialPinned: [_study('p')],
      );
      await h.settle();

      var currentUser = h.studyUUser;
      when(h.userRepo.user).thenAnswer((_) => currentUser);
      final updatedUser = StudyUUser(
        id: 'me',
        email: 'me@x.test',
        preferences: Preferences(),
      );
      when(h.userRepo.updatePreferences(any, any)).thenAnswer((_) async {
        currentUser = updatedUser;
        return updatedUser;
      });
      when(h.studyRepo.fetchPinned(any)).thenAnswer((_) async => const []);
      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer(
        (_) async =>
            StudiesPage(studies: [_study('p'), _study('a')], totalCount: 2),
      );
      clearInteractions(h.studyRepo);

      await h.controller.pinOffStudy('p');
      await h.settle();

      verify(
        h.studyRepo.fetchPage(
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
      ).called(greaterThanOrEqualTo(1));
      expect(h.state.pinnedStudiesList, isEmpty);
      expect(h.state.loadedStudies.map((s) => s.id), ['p', 'a']);
    });

    test(
      'initial fetch excludes pinned ids from the paginated query',
      () async {
        final h = _Harness(
          pinnedIds: {'pinA', 'pinB'},
          initialPinned: [_study('pinA'), _study('pinB')],
        );
        await h.settle();

        final captured = verify(
          h.studyRepo.fetchPage(
            offset: 0,
            limit: anyNamed('limit'),
            sortBy: anyNamed('sortBy'),
            ascending: anyNamed('ascending'),
            preset: anyNamed('preset'),
            currentUser: anyNamed('currentUser'),
            searchQuery: anyNamed('searchQuery'),
            advancedFilter: anyNamed('advancedFilter'),
            excludeIds: captureAnyNamed('excludeIds'),
          ),
        ).captured;
        final excludeIds = captured.last as List<String>;
        expect(excludeIds, containsAll(<String>['pinA', 'pinB']));
        expect(h.state.pinnedStudiesList.map((s) => s.id), ['pinA', 'pinB']);
      },
    );

    test(
      'pinned fetch failure keeps pinned studies in the page query',
      () async {
        final pinnedError = StateError('pinned fetch failed');
        final h = _Harness(
          pinnedIds: {'pin'},
          pinnedError: pinnedError,
          initialPage: StudiesPage(
            studies: [_study('pin'), _study('other')],
            totalCount: 2,
          ),
        );
        await h.settle();

        final captured = verify(
          h.studyRepo.fetchPage(
            offset: anyNamed('offset'),
            limit: anyNamed('limit'),
            sortBy: anyNamed('sortBy'),
            ascending: anyNamed('ascending'),
            preset: anyNamed('preset'),
            currentUser: anyNamed('currentUser'),
            searchQuery: anyNamed('searchQuery'),
            advancedFilter: anyNamed('advancedFilter'),
            excludeIds: captureAnyNamed('excludeIds'),
          ),
        ).captured.cast<List<String>>();

        expect(captured, everyElement(isEmpty));
        expect(h.state.loadedStudies.map((study) => study.id), [
          'pin',
          'other',
        ]);
        expect(h.state.loadError, same(pinnedError));
      },
    );

    test(
      'page count failure preserves its previous value and is retryable',
      () async {
        final h = _Harness(
          initialPage: StudiesPage(
            studies: [_study('a'), _study('b')],
            totalCount: 3,
          ),
        );
        await h.settle();
        expect(h.state.pageTotalCount, 3);

        final countError = StateError('count failed');
        when(
          h.studyRepo.fetchPage(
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
        ).thenAnswer((invocation) {
          if (invocation.namedArguments[#limit] == 1) {
            return Future<StudiesPage>.error(countError);
          }
          return Future.value(
            StudiesPage(studies: [_study('a'), _study('b')], totalCount: 3),
          );
        });

        await h.controller.retry();
        await h.settle();

        expect(h.state.pageTotalCount, 3);
        expect(h.state.loadError, same(countError));
      },
    );

    test('displayedStudies filters pinned rows like paginated rows', () {
      final user = MockUser();
      when(user.id).thenReturn('me');
      when(user.email).thenReturn('me@x.test');

      final matching = _study('matching', title: 'Target public')
        ..registryPublished = true
        ..participantCount = 10;
      final wrongPreset = _study('wrong-preset', title: 'Target private')
        ..participantCount = 10;
      final wrongSearch = _study('wrong-search', title: 'Other public')
        ..registryPublished = true
        ..participantCount = 10;
      final wrongFilter = _study('wrong-filter', title: 'Target public low')
        ..registryPublished = true
        ..participantCount = 1;
      final pageStudy = _study('page');

      final state = DashboardState(
        currentUser: user,
        searchController: dashboard_search.SearchController(),
        studiesFilter: StudiesFilter.public,
        query: 'target',
        activeFilter: FilterGroup(
          children: [
            FilterCondition(
              property: StudyProperty.participantCount,
              operator: FilterOperator.greaterThan,
              value: 5,
            ),
          ],
        ),
        pinnedStudiesList: [matching, wrongPreset, wrongSearch, wrongFilter],
        loadedStudies: [pageStudy],
        isLoadingInitial: false,
      );

      expect(state.displayedStudies.requireValue.map((study) => study.id), [
        'matching',
      ]);
    });

    test('displayedStudies stays on the data path when the load failed', () {
      final user = MockUser();
      when(user.id).thenReturn('me');
      when(user.email).thenReturn('me@x.test');

      final state = DashboardState(
        currentUser: user,
        searchController: dashboard_search.SearchController(),
        isLoadingInitial: false,
        loadError: () => StateError('fetch failed'),
      );

      // Regression: returning AsyncValue.error here let the default
      // AsyncValueWidget error builder show a raw exception string and
      // hid the localized unsupported-filter/retry notices.
      expect(state.displayedStudies.hasValue, isTrue);
      expect(state.displayedStudies.requireValue, isEmpty);
    });

    test('setSorting persists sort to user preferences', () async {
      final h = _Harness();
      when(
        h.userRepo.saveActiveSort(
          page: anyNamed('page'),
          sortColumn: anyNamed('sortColumn'),
          sortAscending: anyNamed('sortAscending'),
        ),
      ).thenAnswer((_) async => h.studyUUser);
      await h.settle();

      h.controller.setSorting(StudiesTableColumn.title, true);
      await h.settle();

      verify(
        h.userRepo.saveActiveSort(
          page: 'my_studies',
          sortColumn: 'title',
          sortAscending: true,
        ),
      ).called(1);
    });

    test(
      'initial load restores persisted sort and uses it for fetch',
      () async {
        final h = _Harness(
          activeSort: (sortColumn: 'title', sortAscending: true),
        );
        await h.settle();

        expect(h.state.sortByColumn, StudiesTableColumn.title);
        expect(h.state.sortAscending, isTrue);
        verify(
          h.studyRepo.fetchPage(
            offset: 0,
            limit: anyNamed('limit'),
            sortBy: StudiesTableColumn.title,
            ascending: true,
            preset: anyNamed('preset'),
            currentUser: anyNamed('currentUser'),
            searchQuery: anyNamed('searchQuery'),
            advancedFilter: anyNamed('advancedFilter'),
            excludeIds: anyNamed('excludeIds'),
          ),
        ).called(greaterThanOrEqualTo(1));
      },
    );

    test('unknown persisted sort column falls back to default', () async {
      final h = _Harness(
        activeSort: (sortColumn: 'someRemovedColumn', sortAscending: true),
      );
      await h.settle();

      expect(h.state.sortByColumn, StudiesTableColumn.createdAt);
      expect(h.state.sortAscending, isFalse);
    });

    test('controller does not double-fetch on first build (no race with '
        'setStudiesFilter)', () async {
      // Regression: previously, build() -> _loadInitial -> _resetAndReload
      // raced against initState's setStudiesFilter(widget.filter), firing
      // two HTTP fetches per navigation. The fix routes the single load
      // through setStudiesFilter only.
      final h = _Harness();
      await h.settle();

      verify(
        h.studyRepo.fetchPage(
          offset: 0,
          limit: DashboardState.pageSize,
          sortBy: StudiesTableColumn.createdAt,
          ascending: false,
          preset: StudiesFilter.owned,
          currentUser: h.user,
          searchQuery: '',
        ),
      ).called(1);
      verify(
        h.studyRepo.fetchPage(
          offset: 0,
          limit: 1,
          sortBy: StudiesTableColumn.createdAt,
          ascending: false,
          preset: StudiesFilter.owned,
          currentUser: h.user,
        ),
      ).called(1);
    });

    test('delete keeps list populated while refresh is in flight', () async {
      final firstStudy = _study('s1');
      final secondStudy = _study('s2');
      final h = _Harness(
        initialPage: StudiesPage(
          studies: [firstStudy, secondStudy],
          totalCount: 2,
        ),
      );
      await h.settle();
      clearInteractions(h.studyRepo);

      when(h.studyRepo.availableActions(firstStudy)).thenReturn([
        ModelAction(
          type: StudyActionType.delete,
          label: 'delete',
          onExecute: () {},
        ),
      ]);

      final pageCompleter = Completer<StudiesPage>();
      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer((invocation) {
        final limit = invocation.namedArguments[#limit] as int;
        return limit == 1
            ? Future.value(const StudiesPage(studies: [], totalCount: 1))
            : pageCompleter.future;
      });

      final deleteAction = h.controller
          .availableActions(firstStudy)
          .firstWhere((action) => action.type == StudyActionType.delete);

      deleteAction.onExecute();
      await h.settle();

      expect(h.state.loadedStudies.map((study) => study.id), ['s2']);
      expect(h.state.isLoadingInitial, isFalse);

      pageCompleter.complete(
        StudiesPage(studies: [secondStudy], totalCount: 1),
      );
      await h.settle();

      expect(h.state.loadedStudies.map((study) => study.id), ['s2']);
      expect(h.state.totalCount, 1);
    });

    test('deleting a pinned study does not decrement page counts', () async {
      final pinnedStudy = _study('pinned');
      final pageStudy = _study('page');
      final h = _Harness(
        pinnedIds: {'pinned'},
        initialPinned: [pinnedStudy],
        initialPage: StudiesPage(studies: [pageStudy], totalCount: 1),
      );
      await h.settle();
      clearInteractions(h.studyRepo);

      var currentUser = h.studyUUser;
      when(h.userRepo.user).thenAnswer((_) => currentUser);
      when(h.studyRepo.availableActions(pinnedStudy)).thenReturn([
        ModelAction(
          type: StudyActionType.delete,
          label: 'delete',
          onExecute: () {
            currentUser = StudyUUser(
              id: 'me',
              email: 'me@x.test',
              preferences: Preferences(),
            );
          },
        ),
      ]);
      final pageCompleter = Completer<StudiesPage>();
      when(
        h.studyRepo.fetchPage(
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
      ).thenAnswer((invocation) {
        if (invocation.namedArguments[#limit] == 1) {
          return Future.value(const StudiesPage(studies: [], totalCount: 1));
        }
        return pageCompleter.future;
      });

      final action = h.controller
          .availableActions(pinnedStudy)
          .firstWhere((action) => action.type == StudyActionType.delete);
      final execution = action.onExecute();
      await h.settle();

      expect(h.state.pinnedStudiesList, isEmpty);
      expect(h.state.totalCount, 1);
      expect(h.state.pageTotalCount, 1);

      pageCompleter.complete(StudiesPage(studies: [pageStudy], totalCount: 1));
      await execution;
    });

    test('duplicate action failures update loadError', () async {
      final study = _study('study');
      final error = StateError('duplicate failed');
      final h = _Harness(
        initialPage: StudiesPage(studies: [study], totalCount: 1),
      );
      await h.settle();
      when(h.studyRepo.duplicateAndSave(study))
          .thenAnswer((_) => Future<Study>.error(error));
      when(h.studyRepo.availableActions(study)).thenReturn([
        ModelAction(
          type: StudyActionType.duplicate,
          label: 'duplicate',
          onExecute: () => Future<void>.error(error),
        ),
      ]);

      final action = h.controller
          .availableActions(study)
          .firstWhere((action) => action.type == StudyActionType.duplicate);
      await action.onExecute();

      expect(h.state.loadError, same(error));
    });

    test(
      'duplicate refresh keeps current row budget instead of first-page reset',
      () async {
        final studies = List.generate(25, (i) => _study('s$i'));
        final h = _Harness(
          initialPage: StudiesPage(studies: studies, totalCount: 80),
        );
        await h.settle();
        clearInteractions(h.studyRepo);
        when(h.studyRepo.duplicateAndSave(studies.first))
            .thenAnswer((_) async => _study('copy'));

        when(h.studyRepo.availableActions(studies.first)).thenReturn([
          ModelAction(
            type: StudyActionType.duplicate,
            label: 'duplicate',
            onExecute: () {},
          ),
        ]);

        when(
          h.studyRepo.fetchPage(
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
        ).thenAnswer(
          (_) async => StudiesPage(studies: studies, totalCount: 81),
        );

        final duplicateAction = h.controller
            .availableActions(studies.first)
            .firstWhere((action) => action.type == StudyActionType.duplicate);

        await duplicateAction.onExecute();
        await h.settle();

        verify(
          h.studyRepo.fetchPage(
            offset: 0,
            limit: 25,
            sortBy: anyNamed('sortBy'),
            ascending: anyNamed('ascending'),
            preset: anyNamed('preset'),
            currentUser: anyNamed('currentUser'),
            searchQuery: anyNamed('searchQuery'),
            advancedFilter: anyNamed('advancedFilter'),
            excludeIds: anyNamed('excludeIds'),
          ),
        ).called(1);
        expect(h.state.loadedStudies, hasLength(25));
        expect(h.state.isLoadingInitial, isFalse);
      },
    );
  });
}
