import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/dashboard/studies_filter/filter_types.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/user_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final initialUser = StudyUUser(id: 'user-id');

  ProviderContainer createContainer(_FakeApi api) {
    return ProviderContainer(
      overrides: [
        userRepositoryProvider.overrideWith(
          (ref) => UserRepository(
            authRepository: _FakeAuthRepository(),
            apiClient: api,
            ref: ref,
          ),
        ),
      ],
    );
  }

  test('consecutive date and time updates use the loaded user', () async {
    final api = _FakeApi(initialUser);
    final container = createContainer(api);
    addTearDown(container.dispose);

    final repository = container.read(userRepositoryProvider);
    await repository.fetchUser();

    final savedDate = await repository.updateDateFormat(
      DateFormatPreference.iso,
    );
    final savedTime = await repository.updateTimeFormat(
      TimeFormatPreference.h12,
    );

    expect(savedDate.preferences.dateFormat, DateFormatPreference.iso);
    expect(savedTime.preferences.timeFormat, TimeFormatPreference.h12);
    expect(repository.cachedUser, same(savedTime));
    expect(api.savedUsers, hasLength(2));
    expect(api.patches, [
      {'date_format': 'iso'},
      {'time_format': 'h12'},
    ]);
  });

  test(
    'a stale client does not overwrite unrelated server preferences',
    () async {
      final api = _FakeApi(initialUser);
      final container = createContainer(api);
      addTearDown(container.dispose);
      final repository = container.read(userRepositoryProvider);
      await repository.fetchUser();

      // Another device changes the time format after this client fetches.
      api.user = StudyUUser(
        id: initialUser.id,
        preferences: Preferences(timeFormat: TimeFormatPreference.h12),
      );
      await repository.updateDateFormat(DateFormatPreference.german);

      expect(api.patches.single, {'date_format': 'german'});
      expect(repository.user.preferences.timeFormat, TimeFormatPreference.h12);
    },
  );

  test('clearing a date format sends an explicit null patch', () async {
    final api = _FakeApi(
      StudyUUser(
        id: initialUser.id,
        preferences: Preferences(dateFormat: DateFormatPreference.german),
      ),
    );
    final container = createContainer(api);
    addTearDown(container.dispose);
    final repository = container.read(userRepositoryProvider);

    await repository.updateDateFormat(null);

    expect(api.patches.single, {'date_format': null});
    expect(repository.user.preferences.dateFormat, isNull);
  });

  test('overlapping date and time updates preserve both values', () async {
    final api = _FakeApi(initialUser)..firstSaveBlocker = Completer<void>();
    final container = createContainer(api);
    addTearDown(container.dispose);

    final repository = container.read(userRepositoryProvider);
    await repository.fetchUser();

    final dateUpdate = repository.updateDateFormat(DateFormatPreference.iso);
    final timeUpdate = repository.updateTimeFormat(TimeFormatPreference.h12);
    await Future<void>.delayed(Duration.zero);

    expect(api.saveCalls, 1);
    api.firstSaveBlocker!.complete();
    await Future.wait([dateUpdate, timeUpdate]);

    expect(
      repository.cachedUser?.preferences.dateFormat,
      DateFormatPreference.iso,
    );
    expect(
      repository.cachedUser?.preferences.timeFormat,
      TimeFormatPreference.h12,
    );
    expect(api.savedUsers, hasLength(2));
  });

  test('overlapping date and pin updates preserve both values', () async {
    final api = _FakeApi(initialUser)..firstSaveBlocker = Completer<void>();
    final container = createContainer(api);
    addTearDown(container.dispose);

    final repository = container.read(userRepositoryProvider);
    await repository.fetchUser();

    final dateUpdate = repository.updateDateFormat(DateFormatPreference.iso);
    final pinUpdate = repository.updatePreferences(
      PreferenceAction.pin,
      'study-two',
    );
    await Future<void>.delayed(Duration.zero);

    expect(api.saveCalls, 1);
    api.firstSaveBlocker!.complete();
    await Future.wait([dateUpdate, pinUpdate]);

    expect(
      repository.cachedUser?.preferences.dateFormat,
      DateFormatPreference.iso,
    );
    expect(repository.cachedUser?.preferences.pinnedStudies, {'study-two'});
    expect(api.savedUsers, hasLength(2));
  });

  test('user state publishes the saved preferences to consumers', () async {
    final api = _FakeApi(initialUser);
    final container = createContainer(api);
    addTearDown(container.dispose);

    await container.read(userStateProvider.future);
    final savedUser = await container
        .read(userRepositoryProvider)
        .updateDateFormat(DateFormatPreference.german);
    container.read(userStateProvider.notifier).setUser(savedUser);

    expect(
      container.read(userStateProvider).value?.preferences.dateFormat,
      DateFormatPreference.german,
    );
  });

  test('failed preference save does not mutate the cached user', () async {
    final api = _FakeApi(initialUser)..throwOnSave = true;
    final container = createContainer(api);
    addTearDown(container.dispose);

    final repository = container.read(userRepositoryProvider);
    await repository.fetchUser();

    await expectLater(
      repository.updateDateFormat(DateFormatPreference.german),
      throwsStateError,
    );

    expect(repository.cachedUser?.preferences.dateFormat, isNull);
  });

  test('fetches once, saves, and updates pinned studies', () async {
    final fetchBlocker = Completer<void>();
    final api = _FakeApi(initialUser)..fetchBlocker = fetchBlocker;
    final container = createContainer(api);
    addTearDown(container.dispose);
    final repository = container.read(userRepositoryProvider);

    final firstFetch = repository.fetchUser();
    final secondFetch = repository.fetchUser();
    fetchBlocker.complete();

    expect(await firstFetch, same(await secondFetch));
    expect(api.fetchCalls, 1);
    expect(await repository.fetchUser(), same(repository.user));

    await repository.updatePreferences(PreferenceAction.pin, 'study-id');
    expect(repository.user.preferences.pinnedStudies, {'study-id'});
    await repository.updatePreferences(PreferenceAction.pinOff, 'study-id');
    expect(repository.user.preferences.pinnedStudies, isEmpty);
  });

  test('saves, replaces, lists, and deletes custom presets', () async {
    final api = _FakeApi(initialUser);
    final container = createContainer(api);
    addTearDown(container.dispose);
    final repository = container.read(userRepositoryProvider);
    await repository.fetchUser();

    final preset = SavedFilter(
      id: 'preset-id',
      name: 'First',
      root: FilterGroup(id: 'root'),
    );
    await repository.saveCustomPreset(preset);
    expect(repository.getCustomPresets().single.name, 'First');

    final replacement = SavedFilter(
      id: 'preset-id',
      name: 'Replacement',
      root: FilterGroup(id: 'root'),
    );
    await repository.saveCustomPreset(replacement);
    expect(repository.getCustomPresets().single.name, 'Replacement');

    await repository.deleteCustomPreset('preset-id');
    expect(repository.getCustomPresets(), isEmpty);
  });

  test('saves and reads active filters and sorting', () async {
    final api = _FakeApi(initialUser);
    final container = createContainer(api);
    addTearDown(container.dispose);
    final repository = container.read(userRepositoryProvider);
    await repository.fetchUser();

    expect(repository.getActiveFilter('studies'), (
      presetId: null,
      filterGroup: null,
    ));
    expect(repository.getActiveSort('studies'), (
      sortColumn: null,
      sortAscending: null,
    ));

    final filter = FilterGroup(
      id: 'group-id',
      children: [
        FilterCondition(
          id: 'condition-id',
          property: StudyProperty.status,
          operator: FilterOperator.equals,
          value: 'running',
        ),
      ],
    );
    await repository.saveActiveFilter(
      page: 'studies',
      presetId: 'preset-id',
      filterGroup: filter,
    );
    await repository.saveActiveSort(
      page: 'studies',
      sortColumn: 'createdAt',
      sortAscending: false,
    );

    final activeFilter = repository.getActiveFilter('studies');
    expect(activeFilter.presetId, 'preset-id');
    expect(activeFilter.filterGroup, filter);
    expect(repository.getActiveFilter('other'), (
      presetId: null,
      filterGroup: null,
    ));
    expect(repository.getActiveSort('studies'), (
      sortColumn: 'createdAt',
      sortAscending: false,
    ));
    expect(repository.getActiveSort('other'), (
      sortColumn: null,
      sortAscending: null,
    ));
  });
  test(
    'filter and sort changes send only the selected dashboard page',
    () async {
      final api = _FakeApi(initialUser);
      final container = createContainer(api);
      addTearDown(container.dispose);
      final repository = container.read(userRepositoryProvider);

      await repository.saveActiveFilter(page: 'owned', presetId: 'drafts');
      await repository.saveActiveSort(
        page: 'public',
        sortColumn: 'title',
        sortAscending: true,
      );
      expect(api.patches, [
        {
          'study_filtering': {
            'active_filters': {
              'owned': {'preset_id': 'drafts', 'filter_group': null},
            },
          },
        },
        {
          'study_filtering': {
            'active_sort': {
              'public': {'sort_column': 'title', 'sort_ascending': true},
            },
          },
        },
      ]);
      expect(repository.getActiveFilter('owned').presetId, 'drafts');
      await repository.saveActiveFilter(page: 'owned');
      expect(repository.getActiveFilter('owned').presetId, isNull);
      expect(repository.getActiveSort('public').sortColumn, 'title');
    },
  );
}

class _FakeApi(var StudyUUser user) implements StudyUApi {
  bool throwOnSave = false;
  int fetchCalls = 0;
  int saveCalls = 0;
  Completer<void>? fetchBlocker;
  Completer<void>? firstSaveBlocker;
  final savedUsers = <StudyUUser>[];
  final patches = <Map<String, dynamic>>[];

  @override
  Future<StudyUUser> fetchUser(String userId) async {
    fetchCalls++;
    await fetchBlocker?.future;
    return user;
  }

  @override
  Future<StudyUUser> patchUserPreferences(
    String userId,
    Map<String, dynamic> patch,
  ) async {
    final saveCall = ++saveCalls;
    if (throwOnSave) throw StateError('save failed');
    if (saveCall == 1 && firstSaveBlocker != null) {
      await firstSaveBlocker!.future;
    }
    expect(userId, user.id);
    patches.add(patch);
    final preferences = Map<String, dynamic>.from(user.preferences.toJson());
    for (final entry in patch.entries) {
      if (entry.value == null) {
        preferences.remove(entry.key);
      } else if (entry.key == 'study_filtering') {
        final filtering = Map<String, dynamic>.from(
          preferences[entry.key] as Map? ?? {},
        );
        final filteringPatch = Map<String, dynamic>.from(entry.value as Map);
        for (final section in ['active_filters', 'active_sort']) {
          if (filteringPatch[section] is Map) {
            filteringPatch[section] = {
              ...?filtering[section] as Map?,
              ...filteringPatch[section] as Map,
            };
          }
        }
        preferences[entry.key] = {...filtering, ...filteringPatch};
      } else {
        preferences[entry.key] = entry.value;
      }
    }
    user = StudyUUser(
      id: userId,
      preferences: Preferences.fromJson(preferences),
    );
    savedUsers.add(user);
    return user;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthRepository() implements IAuthRepository {
  @override
  User? get currentUser => const User(
    id: 'user-id',
    appMetadata: {},
    userMetadata: null,
    aud: 'authenticated',
    createdAt: '',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
