import 'dart:async';

Uri buildPlayStoreLink({
  required String packageName,
  String? inviteCode,
  String? studyId,
}) {
  assert(inviteCode != null || studyId != null);
  final referrer = Uri(
    queryParameters: inviteCode != null
        ? {'invite': inviteCode}
        : {'study': studyId},
  ).query;
  return Uri.https('play.google.com', '/store/apps/details', {
    'id': packageName,
    'referrer': referrer,
  });
}

Uri buildAndroidAppIntent({
  required Uri appLink,
  required String packageName,
  required Uri storeLink,
}) => Uri.parse(
  'intent://${appLink.authority}${appLink.path}'
  '#Intent;scheme=${appLink.scheme};package=$packageName;'
  'S.browser_fallback_url=${Uri.encodeComponent(storeLink.toString())};end',
);

/// Opens the app during a tap and cancels the store fallback when the page hides.
class MobileAppHandoff({
  required final void Function(Uri) navigate,
  required final bool Function() isPageVisible,
  required Stream<bool> visibilityChanges,
}) {
  this {
    _visibilitySubscription = visibilityChanges.listen((visible) {
      if (!visible) _finish();
    });
  }

  late final StreamSubscription<bool> _visibilitySubscription;
  Timer? _fallbackTimer;
  bool _opening = false;
  bool _disposed = false;

  bool get isOpening => _opening;

  void open({
    required Uri appLink,
    required Uri storeLink,
    String? androidPackageName,
    void Function()? onFallbackError,
  }) {
    if (_disposed || _opening) return;
    _opening = true;
    _fallbackTimer = Timer(const Duration(milliseconds: 1800), () {
      _opening = false;
      if (isPageVisible()) {
        try {
          navigate(storeLink);
        } catch (_) {
          onFallbackError?.call();
        }
      }
    });
    try {
      navigate(
        androidPackageName == null
            ? appLink
            : buildAndroidAppIntent(
                appLink: appLink,
                packageName: androidPackageName,
                storeLink: storeLink,
              ),
      );
    } catch (_) {
      _finish();
      rethrow;
    }
  }

  void _finish() {
    _fallbackTimer?.cancel();
    _opening = false;
  }

  void dispose() {
    _disposed = true;
    _finish();
    unawaited(_visibilitySubscription.cancel());
  }
}
