import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/study/realtime_study_design.dart';
import 'package:studyu_designer_v2/features/study/study_base_controller.dart';
import 'package:studyu_designer_v2/features/study/study_controller_state.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository_events.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/repositories/supabase_client.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/routing/router_intent.dart';

part 'study_controller.g.dart';

@riverpod
class StudyController() extends _$StudyController {
  @override
  StudyControllerState build(StudyID studyId) {
    final repository = ref.watch(studyRepositoryProvider);
    final auth = ref.watch(authRepositoryProvider);
    final account = auth.currentUser;
    final router = ref.watch(routerProvider);
    final baseProvider = studyBaseControllerProvider(studyId);
    var active = true;
    final controllerState = StudyControllerState(
      studyId: studyId,
      studyRepository: repository,
      router: router,
      currentUser: account,
      studyWithMetadata: ref.read(baseProvider).studyWithMetadata,
    );
    state = controllerState;

    ref.listen(baseProvider, (_, next) {
      if (auth.currentUser?.id != account?.id) return;
      final currentModel = next.studyWithMetadata;
      if (currentModel != null) {
        final snapshot = _latestDesign;
        final current = currentModel.model;
        final model =
            snapshot != null && current.isDraft && !snapshot.matches(current)
            ? snapshot.applyTo(current)
            : current;
        state = state.copyWith(studyWithMetadata: currentModel.snapshot(model));
      }
      _syncDesign();
    });
    final authSubscription = auth.watchAuthStateChanges().listen((user) {
      if (user?.id == account?.id || !active) return;
      _stopDesign();
      _designFailures.clear();
      state = StudyControllerState(
        studyId: studyId,
        studyRepository: repository,
        router: router,
        currentUser: null,
      );
    });
    final eventsSubscription = repository.watchChanges(studyId).listen((event) {
      if (_pendingSaves > 0 || state.isDirty) return;
      if (event is IsSaving) {
        state = state.copyWith(syncState: const AsyncValue<void>.loading());
      } else if (event is IsSaved) {
        state = state.copyWith(
          syncState: const AsyncValue<void>.data(null),
          lastSynced: DateTime.now(),
        );
      }
    });
    ref.onDispose(() {
      active = false;
      _stopDesign();
      _designFailures.clear();
      unawaited(authSubscription.cancel());
      unawaited(eventsSubscription.cancel());
    });
    scheduleMicrotask(() {
      if (active && auth.currentUser?.id == account?.id) _syncDesign();
    });
    return controllerState;
  }

  RealtimeStudyDesign? _design;
  SupabaseStudyDesignTransport? _transport;
  StudyDesignSnapshot? _latestDesign;
  int _pendingSaves = 0;
  Future<void>? _draftCreation;

  void _syncDesign() {
    final account = state.currentUser;
    final repository = state.studyRepository;
    final operationRef = ref;
    final model = state.studyValue;
    if (account == null ||
        model == null ||
        !model.isDraft ||
        state.studyWithMetadata!.isLocalOnly ||
        (!model.isOwner(account) && model.membership == null)) {
      _stopDesign();
      return;
    }
    if (_design != null) return;
    final transport = SupabaseStudyDesignTransport(
      ref.read(supabaseClientProvider),
      model.id,
      account.id,
    );
    _transport = transport;
    _design = RealtimeStudyDesign(
      transport: transport,
      onSnapshot: _onDesignSnapshot,
      reloadStudy: () async {
        final id = model.id;
        await repository.fetch(id);
      },
      onRefreshError: (error, stackTrace) {
        if (operationRef.mounted &&
            transport.isCurrentAccount &&
            _pendingSaves == 0 &&
            !state.isDirty) {
          state = state.copyWith(
            syncState: AsyncValue<void>.error(error, stackTrace),
          );
        }
      },
    )..start();
  }

  void _stopDesign() {
    _design?.dispose();
    _design = null;
    _transport = null;
    _latestDesign = null;
  }

  void _onDesignSnapshot(StudyDesignSnapshot snapshot) {
    _latestDesign = snapshot;
    final current = state.studyValueRequired;
    if (snapshot.matches(current)) {
      studyWithRawDesign(current, snapshot.design);
    } else {
      final updated = snapshot.applyTo(current);
      final wrapped = state.studyRepository.upsertLocally(
        updated,
        emitUpdate: true,
      );
      state = state.copyWith(studyWithMetadata: wrapped.snapshot());
    }
    if (state.syncState.hasError && !state.isDirty) {
      state = state.copyWith(syncState: const AsyncValue<void>.data(null));
    }
  }

  Future<Study> saveDraftDesign({
    required Study base,
    required Study edited,
    Object? source,
  }) {
    final current = state.studyValue;
    final account = state.currentUser;
    final operationRef = ref;
    final participationChanged = edited.participation != base.participation;
    return _trackSave(source, () async {
      if (current == null ||
          account == null ||
          !current.canEditDraft(account) ||
          base.id != current.id ||
          edited.id != current.id ||
          (participationChanged && !current.isOwner(account))) {
        throw const StudyDesignUnavailable();
      }
      final repository = state.studyRepository;
      if (state.studyWithMetadata!.isLocalOnly) {
        final creation = _draftCreation ??= _createDraft(current, account.id);
        try {
          await creation;
        } finally {
          if (identical(_draftCreation, creation)) _draftCreation = null;
        }
      }
      if (!operationRef.mounted || state.currentUser?.id != account.id) {
        throw const StudyDesignUnavailable();
      }
      final design = _design;
      final transport = _transport;
      if (design == null || transport == null) {
        throw const StudyDesignUnavailable();
      }
      final snapshot = await design.save(
        base: base,
        edited: edited,
        saveMetadata: participationChanged
            ? () async {
                try {
                  await transport.saveParticipation(
                    base.participation,
                    edited.participation,
                  );
                } finally {
                  if (transport.isCurrentAccount) {
                    await repository.fetch(current.id);
                  }
                }
              }
            : null,
      );
      if (!operationRef.mounted || !transport.isCurrentAccount) {
        throw const StudyDesignUnavailable();
      }
      return snapshot.applyTo(state.studyValueRequired);
    });
  }

  Future<void> _createDraft(Study study, String accountId) async {
    final operationRef = ref;
    final repository = state.studyRepository;
    final transport = SupabaseStudyDesignTransport(
      ref.read(supabaseClientProvider),
      study.id,
      accountId,
    );
    await transport.createDraft(study);
    final wrapped = await repository.fetch(study.id);
    if (!operationRef.mounted || !transport.isCurrentAccount) {
      throw const StudyDesignUnavailable();
    }
    state = state.copyWith(studyWithMetadata: wrapped.snapshot());
    _syncDesign();
  }

  final _designFailures = <Object?, (Object, StackTrace)>{};

  Future<T> _trackSave<T>(Object? source, Future<T> Function() save) async {
    final operationRef = ref;
    final accountId = state.currentUser?.id;
    _pendingSaves++;
    state = state.copyWith(
      isDirty: true,
      syncState: const AsyncValue<void>.loading(),
    );
    try {
      final result = await save();
      if (operationRef.mounted && state.currentUser?.id == accountId) {
        _designFailures.remove(source);
      }
      return result;
    } catch (error, stackTrace) {
      if (operationRef.mounted && state.currentUser?.id == accountId) {
        _designFailures[source] = (error, stackTrace);
      }
      rethrow;
    } finally {
      _pendingSaves--;
      if (operationRef.mounted && state.currentUser?.id == accountId) {
        _updateSaveStatus(saved: true);
      }
    }
  }

  Future<void> refreshDraftDesign() async {
    final design = _design;
    if (design == null) throw const StudyDesignUnavailable();
    await design.refresh();
  }

  Object? draftDesignFailureFor(Object source) => _designFailures[source]?.$1;

  void discardDraftDesignFailure([Object? source]) {
    _designFailures.remove(source);
    _updateSaveStatus();
  }

  void _updateSaveStatus({bool saved = false}) {
    final failure = _designFailures.values.lastOrNull;
    final syncState = _pendingSaves > 0
        ? const AsyncValue<void>.loading()
        : failure != null
        ? AsyncValue<void>.error(failure.$1, failure.$2)
        : const AsyncValue<void>.data(null);
    state = state.copyWith(
      syncState: syncState,
      isDirty: _pendingSaves > 0 || failure != null,
      lastSynced: saved && failure == null ? DateTime.now() : null,
    );
  }

  Future<void> publishStudy({
    required Study reviewed,
    bool toRegistry = false,
  }) async {
    final study = state.studyValueRequired;
    final transport = _transport;
    final design = _design;
    if (design == null ||
        transport == null ||
        state.isDirty ||
        reviewed.id != study.id ||
        !study.isOwner(state.currentUser)) {
      throw const StudyDesignUnavailable();
    }
    final repository = state.studyRepository;
    await design.publish(reviewed, (revision) async {
      try {
        await transport.publish(
          revision: revision,
          participation: reviewed.participation,
          toRegistry: toRegistry,
        );
      } finally {
        if (transport.isCurrentAccount) await repository.fetch(study.id);
      }
    });
  }

  Future<Study> saveSettings(Study study) async {
    final current = state.studyValueRequired;
    final account = state.currentUser;
    if (study.id != current.id ||
        account == null ||
        !current.isOwner(account)) {
      throw const StudyDesignUnavailable();
    }
    final repository = state.studyRepository;
    final transport = SupabaseStudyDesignTransport(
      ref.read(supabaseClientProvider),
      study.id,
      account.id,
    );
    await transport.saveSettings(study);
    return (await repository.fetch(study.id)).model;
  }

  Future<void> closeStudy() {
    final study = state.studyValueRequired;
    return ref.read(studyRepositoryProvider).close(study);
  }

  void onChangeStudyParticipation() {
    state.router.dispatch(RoutingIntents.studyEditEnrollment(state.studyId));
  }

  void onAddParticipants() {
    state.router.dispatch(RoutingIntents.studyRecruit(state.studyId));
  }

  void onSettingsPressed() {
    state.router.dispatch(RoutingIntents.studySettings(state.studyId));
  }
}
