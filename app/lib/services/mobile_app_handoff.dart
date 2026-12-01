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
