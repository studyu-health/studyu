import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/services/pending_deep_link_service.dart';
import 'package:studyu_app/util/cache.dart';
import 'package:studyu_app/util/dashboard_showcase.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

/// Creates the study subject on the backend and navigates to the next screen
/// (recovery phrase or dashboard).
///
/// Callers own the loading UI: show a spinner while this runs and treat a
/// `false` result as failure. On success this method navigates away, so the
/// calling screen is disposed.
class const StudyStartService._() {
  /// Returns `true` when the study was started and navigation happened;
  /// `false` when the subject could not be created.
  static Future<bool> startStudy(
    BuildContext context,
    StudySubject subject, {
    @visibleForTesting String? Function()? currentUserId,
    @visibleForTesting
    Future<StudySubject?> Function(String) fetchSubject = _fetchRemoteSubject,
    @visibleForTesting void Function(AppState, BuildContext)? initState,
  }) async {
    final state = context.read<AppState>();
    final expectedPhase = subject.study.hasConsentCheck
        ? StudyOnboardingPhase.consent
        : StudyOnboardingPhase.journey;
    // Defense in depth: only the current enrollment step may start an
    // un-started subject. The route policy normally enforces this first.
    if (!state.isPreview &&
        (subject.startedAt != null ||
            state.effectiveOnboardingPhase != expectedPhase)) {
      StudyULogger.warning('Study start skipped: invalid enrollment state');
      if (context.mounted) {
        context.go(onboardingStepRoute(state.effectiveOnboardingPhase));
      }
      return false;
    }

    try {
      final userId = currentUserId == null
          ? client.auth.currentUser?.id
          : currentUserId();
      if (userId == null) {
        StudyULogger.warning('Study start skipped: no auth session');
        return false;
      }
      if (subject.userId != userId) {
        // RLS requires the current user ID for a new enrollment.
        if (subject.startedAt != null) {
          StudyULogger.warning(
            'Study start skipped: participant session changed',
          );
          return false;
        }
        StudyULogger.warning('Re-stamping unsaved draft with current user');
        subject.userId = userId;
      }
      final trackProgress = state.trackParticipantProgress;
      final now = DateTime.now();
      final previousStartedAt = subject.startedAt;
      subject.startedAt = state.isPreview
          ? now.toUtc()
          : DateTime(now.year, now.month, now.day + 1).toUtc();
      final StudySubject updated;
      try {
        updated = trackProgress
            ? await _saveAndLoadSubject(subject, state.isPreview, fetchSubject)
            : subject;
        subject.startedAt = updated.startedAt;
      } catch (_) {
        // Keep the draft retryable until the server confirms the start date.
        subject.startedAt = previousStartedAt;
        rethrow;
      }
      if (!context.mounted) return false;
      state.activeSubject = updated;
      (initState ?? (s, c) => s.init(c))(state, context);
      if (trackProgress) {
        await Cache.storeSubject(state.activeSubject);
        await storeActiveSubjectId(updated.id);
      }
      await PendingDeepLinkService.clearStorage();
      state.clearPendingDeepLink();
      if (!context.mounted) return false;
      if (state.showParticipantRecovery) {
        await RecoveryPhraseStorage.markPending(updated.id);
        if (!context.mounted) return false;
        context.goNamed(
          RouteNames.recoveryPhrase,
          queryParameters: {'next': RouteNames.dashboard},
        );
      } else {
        context.goNamed(RouteNames.dashboard);
      }
      return true;
    } catch (e) {
      StudyULogger.fatal('Failed creating subject: $e');
      return false;
    }
  }

  static Future<StudySubject> _saveAndLoadSubject(
    StudySubject subject,
    bool isPreview,
    Future<StudySubject?> Function(String) fetchSubject,
  ) async {
    final StudySubject saved;
    if (isPreview) {
      saved = await subject.save();
    } else {
      // A retry can arrive after the first insert committed but its response was lost.
      final rows = await client
          .from(StudySubject.tableName)
          .upsert(subject.toJson(), onConflict: 'id', ignoreDuplicates: true)
          .select();
      if (rows.isEmpty) {
        final existing = await fetchSubject(subject.id);
        if (existing == null ||
            existing.id != subject.id ||
            existing.userId != subject.userId ||
            existing.studyId != subject.studyId ||
            existing.isDeleted ||
            existing.startedAt == null) {
          throw StateError('Could not confirm the existing enrollment');
        }
        return existing;
      }
      saved = StudySubject.fromJson(
        subject.toFullJson(partialJson: rows.single),
      );
    }

    final StudySubject? refetched;
    try {
      refetched = await fetchSubject(saved.id);
    } catch (e) {
      StudyULogger.warning('Re-fetch after save failed: $e');
      return saved;
    }
    if (refetched == null) {
      throw StateError('Enrollment no longer exists');
    }
    return refetched;
  }

  static Future<StudySubject?> _fetchRemoteSubject(String subjectId) async {
    StudyULogger.debug('Fetching subject with ID: $subjectId');
    final json = await client
        .from(StudySubject.tableName)
        .select(
          [
            '*',
            'study!study_subject_studyId_fkey(*, study_fitbit_credentials:study_fitbit_credentials_studyId_fkey(*))',
            'subject_progress(*)',
          ].join(','),
        )
        .eq('id', subjectId)
        .maybeSingle();
    return json == null ? null : StudySubject.fromJson(json);
  }
}
