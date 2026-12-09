import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/study/realtime_study_design.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';

class _Transport() implements StudyDesignTransport {
  final notices = StreamController<StudyDesignNotice>.broadcast();
  final writes = <(Map<String, dynamic>, Map<String, dynamic>)>[];
  StudyDesignSnapshot? latest;
  Future<StudyDesignWrite> Function()? onSave;
  int fetchCount = 0;

  @override
  Future<StudyDesignSnapshot?> fetch() async {
    fetchCount++;
    return latest;
  }

  @override
  Future<StudyDesignWrite> save(
    Map<String, dynamic> base,
    Map<String, dynamic> edited,
  ) async {
    writes.add((base, edited));
    final save = onSave;
    if (save != null) return await save();
    return StudyDesignWrite(latest!, conflict: false);
  }

  @override
  Stream<StudyDesignNotice> watch() => notices.stream;
}

StudyDesignSnapshot _snapshot(Study study, int revision) {
  final json = study.toJson();
  return StudyDesignSnapshot.fromJson({
    'revision': revision,
    'design': {
      for (final name in [
        'title',
        'description',
        'contact',
        'icon_name',
        'questionnaire',
        'eligibility_criteria',
        'consent',
        'interventions',
        'observations',
        'schedule',
        'report_specification',
      ])
        name: json[name],
    },
  });
}

void main() {
  late Study base;
  late _Transport transport;
  late RealtimeStudyDesign session;
  late List<StudyDesignSnapshot> snapshots;
  late List<Object> refreshErrors;
  late int unavailableCount;
  late bool revoked;

  setUp(() {
    base = Study('study', 'owner')
      ..title = 'Title'
      ..description = 'Description';
    transport = _Transport()..latest = _snapshot(base, 0);
    snapshots = [];
    refreshErrors = [];
    unavailableCount = 0;
    revoked = false;
    session = RealtimeStudyDesign(
      transport: transport,
      onSnapshot: snapshots.add,
      reloadStudy: () async {
        unavailableCount++;
        if (revoked) session.dispose();
      },
      onRefreshError: (error, _) => refreshErrors.add(error),
    );
  });

  tearDown(() async {
    session.dispose();
    await transport.notices.close();
  });

  test('holds its study snapshot when the repository updates its model', () {
    final wrapped = WrappedModel(base)..markAsFetched();
    final snapshot = wrapped.snapshot();
    wrapped.model = base.exactDuplicate()..title = 'Later title';
    expect(snapshot.model, same(base));
    expect(snapshot.asyncValue.value?.title, 'Title');
    expect(snapshot.isLocalOnly, isFalse);
    expect(wrapped.model.title, 'Later title');
  });

  test('reads authoritative revisions on updates and reconnects', () async {
    session.start();
    await pumpEventQueue();
    expect(snapshots.single.revision, 0);

    transport.latest = _snapshot(base, 2);
    transport.notices.add(const StudyDesignNotice(revision: 2));
    transport.notices.add(const StudyDesignNotice(revision: 2));
    transport.notices.add(const StudyDesignNotice(revision: 1));
    await pumpEventQueue();
    expect(transport.fetchCount, 2);
    expect(snapshots.map((snapshot) => snapshot.revision), [0, 2]);

    transport.latest = _snapshot(base, 4);
    transport.notices.add(const StudyDesignNotice(refreshAccess: true));
    await pumpEventQueue();
    expect(transport.fetchCount, 3);
    expect(snapshots.last.revision, 4);
    expect(unavailableCount, 1);
    expect(refreshErrors, isEmpty);
  });

  test(
    'stops design reads when an access refresh disposes the session',
    () async {
      session.start();
      await pumpEventQueue();
      expect(transport.fetchCount, 1);
      revoked = true;
      transport.notices.add(const StudyDesignNotice(refreshAccess: true));
      await pumpEventQueue();
      expect(unavailableCount, 1);
      expect(transport.fetchCount, 1);
      expect(refreshErrors, isEmpty);
    },
  );

  test('refreshes permissions without claiming realtime reconnected', () async {
    session.start();
    await pumpEventQueue();
    final error = StateError('Channel rejected');
    transport.notices.addError(error);
    transport.notices.add(
      const StudyDesignNotice(refreshAccess: true, fetchDesign: false),
    );
    await pumpEventQueue();
    expect(unavailableCount, 1);
    expect(transport.fetchCount, 1);
    expect(refreshErrors, [error]);
  });

  test('reloads metadata when the draft becomes unavailable', () async {
    session.start();
    await pumpEventQueue();
    transport.latest = null;
    transport.notices.add(const StudyDesignNotice(revision: 1));
    await pumpEventQueue();
    expect(unavailableCount, 1);
    expect(snapshots.single.revision, 0);
  });

  test('serializes saves and sends the baseline of each request', () async {
    final ack = Completer<StudyDesignWrite>();
    transport.onSave = () => ack.future;
    final firstEdit = base.exactDuplicate()..title = 'New title';
    final secondEdit = base.exactDuplicate()..description = 'New description';

    final first = session.save(base: base, edited: firstEdit);
    final second = session.save(base: base, edited: secondEdit);
    secondEdit.description = 'Later input';
    await pumpEventQueue();
    expect(transport.writes, hasLength(1));
    expect(transport.writes.single.$2['title'], 'New title');

    transport.onSave = null;
    final merged = firstEdit.exactDuplicate()..description = 'New description';
    transport.latest = _snapshot(merged, 2);
    ack.complete(StudyDesignWrite(_snapshot(firstEdit, 1), conflict: false));

    expect((await first).revision, 1);
    expect((await second).revision, 2);
    expect(transport.writes.last.$1['title'], 'Title');
    expect(transport.writes.last.$2['title'], 'Title');
    expect(transport.writes.last.$2['description'], 'New description');
    expect(snapshots.last.design['title'], 'New title');
  });

  test('surfaces a conflict and leaves the next queued save usable', () async {
    final remote = base.exactDuplicate()..title = 'Remote title';
    final local = base.exactDuplicate()..title = 'Local title';
    final latest = _snapshot(remote, 3);
    transport.onSave = () async => StudyDesignWrite(latest, conflict: true);

    await expectLater(
      session.save(base: base, edited: local),
      throwsA(isA<StudyDesignConflict>()),
    );
    expect(local.title, 'Local title');
    expect(snapshots.single.design['title'], 'Remote title');

    transport.onSave = null;
    transport.latest = _snapshot(remote, 4);
    expect((await session.save(base: remote, edited: remote)).revision, 4);
  });

  test('keeps raw legacy fields and excludes metadata from saves', () async {
    final raw = _snapshot(base, 0).design;
    raw['contact'] = {...raw['contact'] as Map, 'legacy': 'preserve'};
    studyWithRawDesign(base, raw);
    final edited = base.exactDuplicate()
      ..title = 'New title'
      ..resultSharing = ResultSharing.public;
    await session.save(base: base, edited: edited);
    final (sentBase, sentEdit) = transport.writes.single;
    expect(sentBase['contact'], raw['contact']);
    expect(sentEdit['contact'], raw['contact']);
    expect(sentEdit['title'], 'New title');
    expect(sentEdit.keys, unorderedEquals(raw.keys));
  });

  test('preserves stored fields across successive local baselines', () async {
    final raw = _snapshot(base, 0).design;
    raw['contact'] = {...raw['contact'] as Map, 'legacy': 'preserve'};
    studyWithRawDesign(base, raw);
    final titleEdit = base.exactDuplicate()..title = 'New title';
    final remote = titleEdit.exactDuplicate()
      ..description = 'Remote description';
    transport.latest = _snapshot(remote, 1);
    await session.save(base: base, edited: titleEdit);

    final nextEdit = titleEdit.exactDuplicate()..title = 'Later title';
    await session.save(base: titleEdit, edited: nextEdit);
    final (sentBase, sentEdit) = transport.writes.last;
    expect(sentBase['contact'], raw['contact']);
    expect(sentEdit['contact'], raw['contact']);
    expect(sentBase['description'], 'Description');
    expect(sentEdit['description'], 'Description');
    expect(sentEdit['title'], 'Later title');
  });

  test('can refresh before discarding a rejected edit', () async {
    transport.latest = null;
    await expectLater(
      session.refresh(),
      throwsA(isA<StudyDesignUnavailable>()),
    );
    expect(unavailableCount, 1);

    final remote = base.exactDuplicate()..title = 'Remote title';
    transport.latest = _snapshot(remote, 7);
    await session.refresh();
    expect(snapshots.single.design['title'], 'Remote title');
  });

  test('preserves metadata when applying a design snapshot', () {
    base
      ..resultSharing = ResultSharing.public
      ..registryPublished = true
      ..participantCount = 7
      ..membership = const StudyMembership(
        role: StudyMembershipRole.viewer,
        manageInvites: true,
        monitorProgress: false,
      );
    final updated = _snapshot(
      base.exactDuplicate()..title = 'Remote',
      1,
    ).applyTo(base);
    expect(updated.title, 'Remote');
    expect(updated.resultSharing, ResultSharing.public);
    expect(updated.registryPublished, isTrue);
    expect(updated.participantCount, 7);
    expect(updated.membership, same(base.membership));
  });

  test('does not publish a draft that changed since review', () async {
    final publishedRevisions = <int>[];
    Future<void> publish(int revision) async =>
        publishedRevisions.add(revision);
    final changed = base.exactDuplicate()..title = 'Remote title';
    transport.latest = _snapshot(changed, 7);
    await expectLater(
      session.publish(base, publish),
      throwsA(isA<StudyDesignConflict>()),
    );
    expect(publishedRevisions, isEmpty);
    expect(snapshots.single.revision, 7);

    await session.publish(changed, publish);
    expect(publishedRevisions, [7]);
  });

  test(
    'ignores a pending result after the study session is disposed',
    () async {
      final ack = Completer<StudyDesignWrite>();
      transport.onSave = () => ack.future;
      final saving = session.save(base: base, edited: base);
      final assertion = expectLater(
        saving,
        throwsA(isA<StudyDesignUnavailable>()),
      );
      await pumpEventQueue();
      session.dispose();
      ack.complete(StudyDesignWrite(_snapshot(base, 1), conflict: false));
      await assertion;
      expect(snapshots, isEmpty);
    },
  );
}
