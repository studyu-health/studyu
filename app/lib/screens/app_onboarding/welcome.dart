import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/app_onboarding/welcome_entry_hub.dart';
import 'package:studyu_app/screens/study/onboarding/study_selection.dart';
import 'package:studyu_app/services/invite_clipboard_hint.dart';
import 'package:studyu_app/services/pending_deep_link_service.dart';
import 'package:studyu_app/theme.dart';
import 'package:studyu_app/util/debug_screen.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

const inviteQuestionShownKey = 'invite_question_shown';

class const WelcomeScreen({
  super.key,
  @visibleForTesting
  final Future<ClipboardInviteHint> Function()? detectClipboardHint,
}) extends StatefulWidget {
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState() extends State<WelcomeScreen> {
  bool _inviteDialogShown = false;

  @override
  void initState() {
    super.initState();
    unawaited(_askIfInvited());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<AppState>();
    if (!_inviteDialogShown &&
        state.hasPendingDeepLink &&
        state.selectedStudy != null) {
      _inviteDialogShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showInviteDialog());
    }
  }

  Future<void> _showInviteDialog() async {
    if (!mounted) return;
    final state = context.read<AppState>();
    final l10n = AppLocalizations.of(context)!;

    while (state.hasPendingDeepLink && state.selectedStudy != null) {
      if (!mounted) return;
      final accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme
                .copyWith(primary: inviteActionColor, onPrimary: Colors.white),
          ),
          child: AlertDialog(
            title: Text(l10n.you_have_been_invited),
            content: Text(state.selectedStudy?.title ?? ''),
            actions: [
              TextButton(
                key: const ValueKey('invite_dialog_decline'),
                onPressed: () => context.pop(false),
                child: Text(l10n.decline),
              ),
              FilledButton(
                key: const ValueKey('invite_dialog_accept'),
                onPressed: () => context.pop(true),
                child: Text(l10n.accept),
              ),
            ],
          ),
        ),
      );

      if (!mounted) return;
      if (accepted == true) {
        await context.push('/${RouteNames.studyOverview}');
      } else {
        await PendingDeepLinkService.clear(state);
      }
    }

    _inviteDialogShown = false;
  }

  /// The App Store drops the invite, so a copied link is the only trace of it.
  Future<void> _askIfInvited() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    // Any copied link matches, so ask only once.
    if (await SecureStorage.readBool(inviteQuestionShownKey) ?? false) return;
    final detect = widget.detectClipboardHint ?? detectClipboardInviteHint;
    if (await detect() != ClipboardInviteHint.url) return;
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        context.read<AppState>().hasPendingDeepLink) {
      return;
    }
    await SecureStorage.write(inviteQuestionShownKey, 'true');
    if (!mounted) return;
    await showInviteCodeSheet(context, askIfInvited: true);
  }

  Future<void> _showInviteCodeDialog() => showInviteCodeSheet(context);

  @override
  Widget build(BuildContext context) {
    final appLanguage = context.watch<AppLanguage?>();

    return WelcomeEntryHub(
      onLogoDoubleTap: () => DebugScreen.showDebugScreen(context),
      onBrowsePublicStudies: () =>
          context.push('/${RouteNames.studySelection}'),
      onUseInviteCode: _showInviteCodeDialog,
      onRestoreAccount: () => context.pushNamed(RouteNames.restoreAccount),
      onAbout: () => context.push('/${RouteNames.about}'),
      onFaq: () => context.push('/${RouteNames.faq}'),
      onContact: () => context.push('/${RouteNames.contact}'),
      selectedLocale:
          appLanguage?.appLocal ??
          resolveSupportedLocale(
            Localizations.localeOf(context).toLanguageTag(),
            AppLocalizations.supportedLocales,
          ),
      onLocaleChanged: appLanguage?.changeLanguage,
    );
  }
}
