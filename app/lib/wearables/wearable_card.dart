import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/util/fitbit_handler.dart';
import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_app/wearables/provider.dart';
import 'package:studyu_app/wearables/scheduler.dart';
import 'package:studyu_app/wearables/sync.dart';
import 'package:studyu_core/core.dart';

String metricNames(AppLocalizations tr, Iterable<FitbitQuestionType> metrics) =>
    metrics
        .map(
          (m) => switch (m) {
            FitbitQuestionType.steps => tr.wearableSteps,
            FitbitQuestionType.heartrate => tr.wearableHeart,
            FitbitQuestionType.sleep => tr.wearableSleep,
          },
        )
        .join(' · ');

class const WearableCard({
  super.key,
  required final StudySubject subject,
  final FitbitQuestion? question,
  final String? taskId,
  final VoidCallback? onImported,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (question == null && subject.study.metrics.isEmpty) {
      return const SizedBox.shrink();
    }
    final tr = AppLocalizations.of(context)!;
    if (context.read<AppState>().isPreview) return Text(tr.wearableNotice);
    return _Connection(key: ValueKey((subject.id, question?.id)), card: this);
  }
}

class const _Connection({super.key, required final WearableCard card})
    extends StatefulWidget {
  @override
  State<_Connection> createState() => _ConnectionState();
}

class _ConnectionState()
    extends State<_Connection>
    with WidgetsBindingObserver {
  WearableLink? link;
  bool busy = false;
  FitbitFailure? error;
  bool empty = false;
  bool deferred = false;
  StreamSubscription<List<ConnectivityResult>>? subscription;
  Timer? timer;
  WearableCard get card => widget.card;
  WearableConfig get policy => card.subject.study.wearablePolicy;
  AppLocalizations get tr => AppLocalizations.of(context)!;
  bool get dashboard => card.question == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run();
    });
    if (!dashboard) return;
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(days: 1), (_) => _run());
    var offline = false;
    subscription = Connectivity().onConnectivityChanged.listen((event) {
      final disconnected = event.contains(ConnectivityResult.none);
      if (offline && !disconnected && mounted) _run();
      offline = disconnected;
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    subscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _run();
  }

  String label(WearableIntegration method) =>
      method == WearableIntegration.googleHealth
      ? 'Google Health API'
      : defaultTargetPlatform == TargetPlatform.iOS
      ? 'Apple Health'
      : 'Health Connect';

  Future<String?> choose(List<String> names) async {
    if (!mounted) return null;
    return await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr.wearableChoose),
        children: [
          for (final name in names)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, name),
              child: Text(name),
            ),
        ],
      ),
    );
  }

  Future<void> _run({
    bool manual = false,
    bool connect = false,
    bool change = false,
  }) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = null;
      empty = false;
    });
    try {
      link = await WearableLink.load(card.subject.id);
      if (!mounted || !manual && (!dashboard || link == null)) return;
      WearableIntegration? method;
      if (connect || kIsWeb && manual) {
        final methods = [
          if (policy.offers(WearableIntegration.googleHealth) &&
              FitbitHandler.configured)
            WearableIntegration.googleHealth,
          if (policy.offers(WearableIntegration.local) &&
              LocalWearableProvider.available)
            WearableIntegration.local,
        ];
        if (methods.isEmpty) throw FitbitFailure.configuration;
        if (!change && link != null) {
          method = link!.method;
        } else if (methods.length == 1) {
          method = methods.single;
        } else {
          final selected = await choose(methods.map(label).toList());
          if (selected == null || !mounted) return;
          method = methods.firstWhere((m) => label(m) == selected);
        }
      }
      final sync = WearableSync(card.subject);
      final updated = await sync.run(
        connect: method,
        change: change,
        choose: manual ? choose : null,
        full: manual,
        question: card.question,
        taskId: card.taskId,
      );
      if (!mounted || updated == null) return;
      link = updated;
      if (connect || !manual) unawaited(scheduleWearableSync());
      empty =
          updated.last != null &&
          (!sync.received ||
              updated.latest == null ||
              DateTime.now().difference(updated.latest!).inDays >= 2);
      if (manual && sync.received) card.onImported?.call();
    } on GoogleSignInException {
      error = FitbitFailure.authorization;
    } on FitbitFailure catch (e) {
      error = e;
    } catch (_) {
      error = FitbitFailure.request;
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  String format(DateTime date) {
    final local = date.toLocal();
    return '${MaterialLocalizations.of(context).formatShortDate(local)} ${TimeOfDay.fromDateTime(local).format(context)}';
  }

  @override
  Widget build(BuildContext context) {
    final current = link;
    final metrics = card.question?.types ?? card.subject.study.metrics;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr.wearableTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(metricNames(tr, metrics)),
            const SizedBox(height: 8),
            if (current == null) ...[
              Text(tr.wearableDisconnected),
              if (!deferred) Text(tr.wearableNotice),
            ] else ...[
              Text('${tr.wearableConnected} · ${label(current.method)}'),
              if (current.source != null) Text(current.source!),
              if (current.last != null)
                Text('${tr.wearableLast} · ${format(current.last!)}'),
              if (current.latest != null)
                Text('${tr.wearableLatest} · ${format(current.latest!)}'),
              if (current.excluded) Text(tr.wearableFiltered),
            ],
            if (busy) ...[
              const LinearProgressIndicator(),
              Text(current?.last == null ? tr.wearableImport : tr.wearableBusy),
            ] else ...[
              if (error != null)
                Text(switch (error) {
                  FitbitFailure.configuration => tr.wearableUnavailable,
                  FitbitFailure.authorization => tr.wearableDenied,
                  _ => tr.wearableFailed,
                }, style: TextStyle(color: Theme.of(context).colorScheme.error))
              else if (empty)
                Text(tr.wearableEmpty),
              Wrap(
                spacing: 8,
                children: [
                  if (current == null) ...[
                    FilledButton(
                      onPressed: () => _run(manual: true, connect: true),
                      child: Text(tr.wearableConnect),
                    ),
                    if (!deferred && dashboard)
                      TextButton(
                        onPressed: () => setState(() {
                          deferred = true;
                        }),
                        child: Text(tr.wearableLater),
                      ),
                  ] else ...[
                    FilledButton(
                      onPressed: () => _run(manual: true),
                      child: Text(tr.wearableSync),
                    ),
                    TextButton(
                      onPressed: () => _run(manual: true, connect: true),
                      child: Text(tr.wearableReconnect),
                    ),
                    if (!policy.lockSource)
                      TextButton(
                        onPressed: () =>
                            _run(manual: true, connect: true, change: true),
                        child: Text(tr.wearableChange),
                      ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
