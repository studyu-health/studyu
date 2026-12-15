import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:studyu_app/util/fitbit_handler.dart';
import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_app/wearables/provider.dart';
import 'package:studyu_core/core.dart';

class GoogleWearableProvider(
  final WearableConfig config,
  final String? accountId,
  @override var String? source,
  final ChooseSource? choose, {
  @override required var bool interactive,
}) implements WearableProvider {
  String? linkedAccount;
  GoogleSignInAuthorizationClient? _auth;
  @override
  Future<WearableBatch> read(
    Set<FitbitQuestionType> metrics,
    DateTime from,
    DateTime until,
  ) async {
    final scopes = googleHealthScopes(metrics);
    if (!FitbitHandler.configured || scopes.isEmpty) {
      throw FitbitFailure.configuration;
    }
    await FitbitHandler.initialize();
    final signIn = GoogleSignIn.instance;
    final auth = _auth ??= await _authorizeAccount(signIn, scopes);
    final grant =
        await auth.authorizationForScopes(scopes) ??
        (interactive ? await auth.authorizeScopes(scopes) : null);
    if (grant == null) throw FitbitFailure.authorization;
    final client = http.Client();
    try {
      final api = GoogleHealth(client, grant.accessToken);
      if (kIsWeb) {
        final id = await api.identity();
        if (accountId != null && accountId != id) {
          throw FitbitFailure.authorization;
        }
        linkedAccount = id;
      }
      final batch = WearableBatch()..source = source;
      if (!from.isBefore(until)) return batch;
      if (config.devices.isEmpty) {
        batch.source = 'google-wearables';
        for (final metric in metrics) {
          for (final item in await api.read(metric, from, until)) {
            batch.readings.add(
              item
                ..origin = {
                  'provider': 'googleHealth',
                  'source': 'google-wearables',
                },
            );
          }
        }
        return batch;
      }
      final sources = <String, List<FitbitData>>{};
      for (final metric in metrics) {
        for (final item in await api.readDeviceRecords(metric, from, until)) {
          final model = item.origin!['source']!;
          if (!config.accepts(
            WearableIntegration.googleHealth,
            classifyDevice(model),
          )) {
            batch.excluded = true;
            continue;
          }
          (sources[model] ??= []).add(item);
        }
      }
      if (sources.isEmpty) return batch;
      batch.source ??= sources.length == 1
          ? sources.keys.single
          : await choose?.call(sources.keys.toList()..sort());
      if (batch.source == null) throw FitbitFailure.authorization;
      if (!sources.containsKey(batch.source)) return batch..excluded = true;
      final pulse = <DateTime, List<FitbitHeartData>>{};
      for (final item in sources[batch.source]!) {
        if (item is FitbitHeartData) {
          final minute = item.dateTime.toUtc().copyWith(
            second: 0,
            millisecond: 0,
            microsecond: 0,
          );
          (pulse[minute] ??= []).add(item);
        } else {
          batch.readings.add(item);
        }
      }
      for (final e in pulse.entries) {
        batch.readings.add(
          FitbitHeartData(
              e.value.fold<double>(0, (n, p) => n + p.value) / e.value.length,
              e.key,
            )
            ..origin = e.value.first.origin
            ..endTime = e.key.add(const Duration(minutes: 1)),
        );
      }
      return batch;
    } on FitbitFailure catch (e) {
      if (e == FitbitFailure.authorization) {
        await auth.clearAuthorizationToken(accessToken: grant.accessToken);
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<GoogleSignInAuthorizationClient> _authorizeAccount(
    GoogleSignIn google,
    List<String> scopes,
  ) async {
    if (kIsWeb) {
      if (!interactive && accountId == null) throw FitbitFailure.authorization;
      return google.authorizationClient;
    }
    final account = interactive
        ? await google.authenticate(scopeHint: scopes)
        : await google.attemptLightweightAuthentication();
    if (account == null || accountId != null && account.id != accountId) {
      throw FitbitFailure.authorization;
    }
    linkedAccount = account.id;
    return account.authorizationClient;
  }
}
