import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:studyu_app/util/debug_mode.dart';
import 'package:studyu_app/util/temporary_storage_handler.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

class Cache() {
  static bool isSynchronizing = false;

  static Future<void> storeSubject(StudySubject? subject) async {
    // debugPrint("Store subject in cache");
    if (subject == null) return;
    await SecureStorage.write(
      cacheSubjectKey,
      jsonEncode(subject.toFullJson()),
    );
    assert(subject == (await loadSubject()));
  }

  static Future<StudySubject> loadSubject({StudySubject? backupSubject}) async {
    // debugPrint("Load subject from cache");
    if (await SecureStorage.containsKey(cacheSubjectKey)) {
      final cachedSubjectStr = await SecureStorage.read(cacheSubjectKey);
      final Map<String, dynamic> cachedSubject;
      try {
        cachedSubject = jsonDecode(cachedSubjectStr!) as Map<String, dynamic>;
      } catch (_) {
        // Never log the input or the decoder error. No progress can be recovered.
        StudyULogger.warning("Failed to parse cached subject");
        if (backupSubject != null) return backupSubject;
        throw Exception("Cached subject is not a JSON object");
      }
      if (backupSubject != null &&
          (cachedSubject['id'] != backupSubject.id ||
              (cachedSubject['study_id'] != null &&
                  cachedSubject['study_id'] != backupSubject.studyId) ||
              (cachedSubject['user_id'] != null &&
                  cachedSubject['user_id'] != backupSubject.userId))) {
        return backupSubject;
      }
      // Parse answers separately so one damaged row cannot hide the others.
      final entries = cachedSubject.remove('subject_progress');
      StudySubject? subject;
      try {
        if (cachedSubject['study'] != null) {
          subject = StudySubject.fromJson(cachedSubject);
        }
      } catch (_) {
        // Never log the input or decoder error.
      }
      if (subject == null) {
        StudyULogger.warning("Failed to parse cached subject");
        if (backupSubject == null) {
          throw Exception("No backup subject provided");
        }
      }

      final progress = <SubjectProgress>[];
      if (entries is List) {
        for (final entry in entries.whereType<Map<String, dynamic>>()) {
          if (entry['subject_id'] != cachedSubject['id']) continue;
          try {
            final answer = SubjectProgress.fromJson(entry);
            if (answer.completedAt != null) progress.add(answer);
          } catch (_) {
            // Skip this answer without logging participant data or parser errors.
          }
        }
      }
      if (backupSubject == null) return subject!..progress = progress;
      if (subject != null &&
          subject.startedAt != null &&
          (entries == null ||
              (entries is List && entries.length == progress.length))) {
        return subject..progress = progress;
      }
      if (progress.isEmpty) return backupSubject;
      final seen = <DateTime>{};
      // Preserve the cached start for the stale check even if the study is damaged.
      final startedAt = cachedSubject['started_at'];
      return StudySubject.fromJson(backupSubject.toJson())
        ..startedAt =
            (startedAt is String ? DateTime.tryParse(startedAt) : null) ??
            backupSubject.startedAt
        ..study = backupSubject.study
        ..progress = progress
            .where((p) => seen.add(p.completedAt!.toUtc()))
            .toList();
    } else {
      throw Exception("No cached subject found");
    }
  }

  static Future<void> storeAnalytics(StudyUAnalytics analytics) async {
    SecureStorage.write(
      StudyUAnalytics.keyStudyUAnalytics,
      jsonEncode(analytics.toJson()),
    );
  }

  static Future<StudyUAnalytics?> loadAnalytics() async {
    try {
      if (await SecureStorage.containsKey(StudyUAnalytics.keyStudyUAnalytics)) {
        final analyticsData = await SecureStorage.read(
          StudyUAnalytics.keyStudyUAnalytics,
        );
        if (analyticsData != null) {
          return StudyUAnalytics.fromJson(
            jsonDecode(analyticsData) as Map<String, dynamic>,
          );
        }
      }
    } catch (e) {
      StudyULogger.warning("Failed to load analytics from cache: $e");
    }
    return null;
  }

  static Future<void> delete() {
    StudyULogger.warning("Delete cache");
    return SecureStorage.delete(cacheSubjectKey);
  }

  static Future<void> uploadBlobFiles() async {
    final blobStorageHandler = BlobStorageHandler();
    final futureBlobFiles = await TemporaryStorageHandler.getFutureBlobFiles();
    for (final futureBlobFile in futureBlobFiles) {
      await blobStorageHandler.uploadObservation(
        futureBlobFile.futureBlobId,
        File(futureBlobFile.localFilePath),
      );
      await File(futureBlobFile.localFilePath).delete();
    }
  }

  static Future<StudySubject> synchronize(StudySubject remoteSubject) async {
    if (isSynchronizing) return remoteSubject;
    isSynchronizing = true;
    try {
      if (!(await SecureStorage.containsKey(cacheSubjectKey))) {
        return remoteSubject;
      }
      final localSubject = await loadSubject(backupSubject: remoteSubject);
      final inviteChanged = localSubject.inviteCode != remoteSubject.inviteCode;
      localSubject.inviteCode = remoteSubject.inviteCode;
      if (localSubject == remoteSubject) {
        if (inviteChanged) await storeSubject(remoteSubject);
        return remoteSubject;
      }
      if (!isDebugMode &&
          remoteSubject.startedAt != null &&
          localSubject.startedAt != null &&
          remoteSubject.startedAt!.isAfter(localSubject.startedAt!)) {
        return remoteSubject;
      }

      debugPrint("Synchronize subject with cache");
      final completed = remoteSubject.progress
          .map((p) => p.completedAt?.toUtc())
          .toSet();
      final pending = localSubject.progress
          .where((p) => completed.add(p.completedAt!.toUtc()))
          .toList();
      if (pending.isNotEmpty) {
        // Keep pending answers in the next cache write even if an upload fails.
        remoteSubject.progress = [...remoteSubject.progress, ...pending];
      }

      if (!kIsWeb) await uploadBlobFiles();
      if (pending.isNotEmpty) {
        StudyULogger.info("Cache synchronization: Merging progress");
        for (final answer in pending) {
          await answer.save();
        }
        await remoteSubject.save(onlyUpdate: true);
      } else if (!isDebugMode &&
          localSubject.startedAt == remoteSubject.startedAt &&
          localSubject.progress.length == remoteSubject.progress.length) {
        StudyULogger.fatal(
          "Cache synchronization found local changes that cannot be merged",
        );
      }
      if (pending.isNotEmpty || inviteChanged) {
        await storeSubject(remoteSubject);
      }
    } catch (_) {
      StudyULogger.warning("Failed to synchronize cached subject");
    } finally {
      isSynchronizing = false;
    }
    return remoteSubject;
  }

  static Future<String> getCachedUserData() async {
    final debugInfo = StringBuffer();
    debugInfo.writeln('=== Cached User Data Debug Info ===');

    try {
      // Check selected subject ID
      if (await SecureStorage.containsKey(selectedSubjectIdKey)) {
        final selectedSubjectId = await SecureStorage.read(
          selectedSubjectIdKey,
        );
        debugInfo.writeln('Selected Subject ID: $selectedSubjectId');
      } else {
        debugInfo.writeln('Selected Subject ID: NOT FOUND');
      }

      // Check user email
      if (await SecureStorage.containsKey('user_email')) {
        debugInfo.writeln('User Email: EXISTS');
      } else {
        debugInfo.writeln('User Email: NOT FOUND');
      }

      // Check cached subject
      if (await SecureStorage.containsKey('cache_subject')) {
        debugInfo.writeln('Cache Subject: EXISTS (data present)');
        try {
          final cachedSubject = await loadSubject();
          debugInfo.writeln('  - Subject ID: ${cachedSubject.id}');
          debugInfo.writeln('  - Study ID: ${cachedSubject.studyId}');
          debugInfo.writeln('  - Started At: ${cachedSubject.startedAt}');
          debugInfo.writeln(
            '  - Progress Count: ${cachedSubject.progress.length}',
          );
        } catch (_) {
          debugInfo.writeln('  - Could not load cached subject');
        }
      } else {
        debugInfo.writeln('Cache Subject: NOT FOUND');
      }

      // Check user password (without revealing the actual password)
      if (await SecureStorage.containsKey('user_password')) {
        debugInfo.writeln('User Password: EXISTS (hidden for security)');
      } else {
        debugInfo.writeln('User Password: NOT FOUND');
      }
    } catch (_) {
      debugInfo.writeln('Could not read cached data');
    }

    return debugInfo.toString();
  }
}
