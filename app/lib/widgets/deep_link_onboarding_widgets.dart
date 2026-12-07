import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/services/invite_store_links.dart';
import 'package:studyu_app/theme.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:universal_html/html.dart' as html;
import 'package:url_launcher/link.dart';
import 'package:url_launcher/url_launcher.dart';

@visibleForTesting
String buildAppLaunchLink({String? inviteCode, String? studyId}) {
  assert(inviteCode != null || studyId != null);
  if (inviteCode != null) {
    return generateAppSchemeLink('invite/${Uri.encodeComponent(inviteCode)}');
  }
  return generateAppDeepLink('study/$studyId');
}

/// A screen shown to web users who open a deep link (invite or study).
///
/// Mobile browsers open the app or store after a tap.
class const DeepLinkWebLandingPage({
  super.key,
  final String? inviteCode,
  final String? studyId,
  @visibleForTesting
  final Future<(StudyInvite?, Study?)> Function(String)? lookupInvite,
  @visibleForTesting final void Function(Uri)? navigate,
}) extends StatefulWidget {
  this : assert(inviteCode != null || studyId != null);

  @override
  State<DeepLinkWebLandingPage> createState() => _DeepLinkWebLandingPageState();
}

class _DeepLinkWebLandingPageState() extends State<DeepLinkWebLandingPage> {
  Future<(StudyInvite?, Study?)>? _inviteFuture;
  Timer? _copyFeedbackTimer;
  final _troubleshootController = ExpansibleController();
  final _troubleshootKey = GlobalKey();
  bool _handoffAttempted = false;
  bool _inviteCodeCopied = false;
  String? _handoffError;

  bool get _isMobile =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (!_isMobile && widget.inviteCode != null) {
      final lookup =
          widget.lookupInvite ??
          (code) => Study.fetchByInviteCode(code, previewOnly: true);
      _inviteFuture = lookup(widget.inviteCode!);
    }
  }

  @override
  void dispose() {
    _copyFeedbackTimer?.cancel();
    _troubleshootController.dispose();
    super.dispose();
  }

  Uri? _playStoreUrl() {
    final packageName = androidPackageName;
    if (packageName == null || packageName.isEmpty) return null;

    return buildPlayStoreLink(
      packageName: packageName,
      inviteCode: widget.inviteCode,
      studyId: widget.studyId,
    );
  }

  Uri? _appStoreUrl() {
    final storeId = iosAppStoreId;
    if (storeId == null || storeId.isEmpty) return null;
    return Uri.parse('https://apps.apple.com/app/id$storeId');
  }

  Future<void> _launchStore(Uri? url) async {
    if (url != null && await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _copyInviteCode() async {
    final inviteCode = widget.inviteCode;
    if (inviteCode == null) return;

    await Clipboard.setData(ClipboardData(text: inviteCode));
    if (!mounted) return;

    _copyFeedbackTimer?.cancel();
    setState(() => _inviteCodeCopied = true);
    _copyFeedbackTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _inviteCodeCopied = false);
    });
  }

  void _openOrDownloadApp() {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _handoffError = null;
      _handoffAttempted = true;
    });
    if (widget.inviteCode != null) {
      // Start the copy during the tap. Do not delay navigation for its result.
      unawaited(_copyInviteForHandoff());
    }
    final path = widget.inviteCode != null
        ? 'invite/${Uri.encodeComponent(widget.inviteCode!)}'
        : 'study/${Uri.encodeComponent(widget.studyId!)}';
    final appLink = Uri.parse(generateAppSchemeLink(path));
    final playStoreUrl = _playStoreUrl();
    final packageName = androidPackageName;
    // Chrome opens the store by itself when the app is missing.
    final target =
        defaultTargetPlatform == TargetPlatform.android &&
            playStoreUrl != null &&
            packageName != null
        ? buildAndroidAppIntent(
            appLink: appLink,
            packageName: packageName,
            storeLink: playStoreUrl,
          )
        : appLink;
    try {
      (widget.navigate ?? (uri) => html.window.location.assign(uri.toString()))(
        target,
      );
    } catch (_) {
      setState(() => _handoffError = l10n.invite_landing_open_error);
    }
    // A web page cannot see whether the app opened, so show the store link and manual steps.
    _troubleshootController.expand();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tile = _troubleshootKey.currentContext;
      if (tile != null && tile.mounted) {
        Scrollable.ensureVisible(tile, alignment: 0.5);
      }
    });
  }

  Future<void> _copyInviteForHandoff() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await Clipboard.setData(
        ClipboardData(
          text: generateAppDeepLink(
            'invite/${Uri.encodeComponent(widget.inviteCode!)}',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _handoffError = l10n.invite_landing_copy_error);
      }
    }
  }

  Widget _buildDesktopSurface(
    BuildContext context, {
    Study? study,
    String? error,
    bool loading = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final inviteCode = widget.inviteCode;
    final inviteLink = inviteCode == null
        ? null
        : generateAppDeepLink('invite/${Uri.encodeComponent(inviteCode)}');
    final playStoreUrl = _playStoreUrl();
    final appStoreUrl = _appStoreUrl();
    final compact = MediaQuery.sizeOf(context).width < 600;
    final studyIcon = study == null
        ? null
        : MdiIconsHelper.fromString(study.iconName);
    final hasStudyTitle = study?.title?.trim().isNotEmpty ?? false;
    final hasStudyDescription = study?.description?.trim().isNotEmpty ?? false;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(compact ? 16 : 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: EdgeInsets.all(compact ? 20 : 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        key: const Key('invite-study-summary'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (studyIcon != null) ...[
                            Icon(
                              studyIcon,
                              size: 40,
                              color: theme.colorScheme.onSurface,
                            ),
                            const SizedBox(width: 16),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  header: true,
                                  child: hasStudyTitle
                                      ? Text.rich(
                                          TextSpan(
                                            children: [
                                              TextSpan(
                                                text:
                                                    '${l10n.invite_landing_invited_title} “',
                                              ),
                                              TextSpan(
                                                text: study!.title!.trim(),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const TextSpan(text: '”'),
                                            ],
                                          ),
                                          style: theme.textTheme.headlineMedium,
                                        )
                                      : Text(
                                          widget.inviteCode != null
                                              ? l10n.you_have_been_invited
                                              : l10n.invite_landing_instruction_title,
                                          style: theme.textTheme.headlineMedium,
                                        ),
                                ),
                                if (hasStudyDescription) ...[
                                  const SizedBox(height: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 640,
                                    ),
                                    child: Text(
                                      study!.description!.trim(),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (loading) ...[
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Text(l10n.invite_landing_loading)),
                          ],
                        ),
                      ],
                      if (error != null) ...[
                        const SizedBox(height: 24),
                        Text(
                          error,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                      if (study != null &&
                          inviteCode != null &&
                          inviteLink != null) ...[
                        const SizedBox(height: 32),
                        Column(
                          key: const Key('invite-static-steps'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                l10n.invite_landing_instruction_title,
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            const SizedBox(height: 20),
                            _InviteStep(
                              key: const ValueKey('invite-step-1'),
                              number: 1,
                              title: l10n.invite_landing_step_download,
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  if (playStoreUrl != null)
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                      ),
                                      onPressed: () =>
                                          _launchStore(playStoreUrl),
                                      icon: const Icon(Icons.android),
                                      label: Text(
                                        l10n.invite_landing_google_play,
                                      ),
                                    ),
                                  if (appStoreUrl != null)
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                      ),
                                      onPressed: () =>
                                          _launchStore(appStoreUrl),
                                      icon: const Icon(Icons.apple),
                                      label: Text(
                                        l10n.invite_landing_app_store,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            _InviteStep(
                              key: const ValueKey('invite-step-2'),
                              number: 2,
                              title: l10n.invite_landing_step_join,
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final stacked = constraints.maxWidth < 700;

                                  Widget optionHeader(
                                    String title,
                                    String description,
                                  ) => Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        description,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  );

                                  final inviteCodeField = Align(
                                    alignment: Alignment.centerLeft,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 360,
                                      ),
                                      child: Semantics(
                                        key: const Key(
                                          'invite-code-copy-semantics',
                                        ),
                                        container: true,
                                        button: true,
                                        excludeSemantics: true,
                                        liveRegion: _inviteCodeCopied,
                                        label: _inviteCodeCopied
                                            ? l10n.invite_landing_copied
                                            : l10n.invite_landing_copy_code,
                                        onTap: _copyInviteCode,
                                        child: Tooltip(
                                          message: _inviteCodeCopied
                                              ? l10n.invite_landing_copied
                                              : l10n.invite_landing_copy_code,
                                          excludeFromSemantics: true,
                                          child: Material(
                                            key: const Key('invite-code-field'),
                                            color: theme.colorScheme.surface,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              side: BorderSide(
                                                color: theme
                                                    .colorScheme
                                                    .outlineVariant,
                                              ),
                                            ),
                                            child: InkWell(
                                              key: const Key(
                                                'invite-code-copy-button',
                                              ),
                                              onTap: _copyInviteCode,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              hoverColor: theme
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                              focusColor: theme
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                              highlightColor: theme
                                                  .colorScheme
                                                  .surfaceContainerHigh,
                                              child: SizedBox(
                                                height: 76,
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                        vertical: 8,
                                                      ),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: Column(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(
                                                              l10n.invite_landing_invite_code,
                                                              style: theme
                                                                  .textTheme
                                                                  .labelMedium
                                                                  ?.copyWith(
                                                                    color: theme
                                                                        .colorScheme
                                                                        .onSurfaceVariant,
                                                                  ),
                                                            ),
                                                            const SizedBox(
                                                              height: 2,
                                                            ),
                                                            Text(
                                                              inviteCode,
                                                              key: const Key(
                                                                'invite-code',
                                                              ),
                                                              maxLines: 1,
                                                              style: theme
                                                                  .textTheme
                                                                  .headlineSmall
                                                                  ?.copyWith(
                                                                    fontFamily: 'monospace',
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    letterSpacing:
                                                                        1.4,
                                                                  ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      const SizedBox(width: 12),
                                                      Icon(
                                                        _inviteCodeCopied
                                                            ? Icons
                                                                  .check_rounded
                                                            : Icons
                                                                  .copy_rounded,
                                                        size: 20,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                  final inviteCodeHeader = optionHeader(
                                    l10n.invite_landing_enter_code_title,
                                    l10n.invite_landing_phone_instruction,
                                  );
                                  final qrCodeHeader = optionHeader(
                                    l10n.invite_landing_scan_qr_title,
                                    l10n.invite_landing_other_device_instruction,
                                  );
                                  final qrCode = QrCode.fromData(
                                    data: inviteLink,
                                    errorCorrectLevel: QrErrorCorrectLevel.H,
                                  );
                                  final qrCard = Align(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 210,
                                      ),
                                      child: Semantics(
                                        key: const Key('invite-qr'),
                                        image: true,
                                        label: l10n.invite_landing_qr_label,
                                        child: Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: theme
                                                  .colorScheme
                                                  .outlineVariant,
                                            ),
                                          ),
                                          child: AspectRatio(
                                            aspectRatio: 1,
                                            child: PrettyQrView(
                                              qrImage: QrImage(qrCode),
                                              decoration:
                                                  const PrettyQrDecoration(
                                                    background: Colors.white,
                                                    image:
                                                        PrettyQrDecorationImage(
                                                          image: AssetImage(
                                                            'assets/icon/icon.png',
                                                          ),
                                                        ),
                                                    // ignore: experimental_member_use
                                                    shape: PrettyQrShape.custom(
                                                      PrettyQrSquaresSymbol(),
                                                      finderPattern:
                                                          PrettyQrSmoothSymbol(),
                                                      alignmentPatterns:
                                                          PrettyQrDotsSymbol(),
                                                    ),
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );

                                  if (stacked) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        inviteCodeHeader,
                                        const SizedBox(height: 12),
                                        inviteCodeField,
                                        const SizedBox(height: 24),
                                        qrCodeHeader,
                                        const SizedBox(height: 12),
                                        qrCard,
                                      ],
                                    );
                                  }

                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            inviteCodeHeader,
                                            const SizedBox(height: 12),
                                            inviteCodeField,
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 32),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            qrCodeHeader,
                                            const SizedBox(height: 12),
                                            qrCard,
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ] else if (!loading && error == null) ...[
                        const SizedBox(height: 24),
                        Text(
                          l10n.invite_landing_step_join_description,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isMobile) {
      if (_inviteFuture == null) return _buildDesktopSurface(context);
      return FutureBuilder<(StudyInvite?, Study?)>(
        future: _inviteFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _buildDesktopSurface(context, loading: true);
          }
          if (snapshot.hasError) {
            return _buildDesktopSurface(
              context,
              error: AppLocalizations.of(context)!.invite_landing_load_error,
            );
          }
          final study = snapshot.data?.$2;
          if (study == null) {
            return _buildDesktopSurface(
              context,
              error: AppLocalizations.of(context)!.invite_landing_invalid,
            );
          }
          return _buildDesktopSurface(context, study: study);
        },
      );
    }

    final l10n = AppLocalizations.of(context)!;
    final baseTheme = Theme.of(context);
    final theme = baseTheme.copyWith(
      colorScheme: baseTheme.colorScheme.copyWith(primary: inviteActionColor),
    );
    final storeLink = switch (defaultTargetPlatform) {
      TargetPlatform.android => _playStoreUrl(),
      TargetPlatform.iOS => _appStoreUrl(),
      _ => null,
    };
    final storeLabel = defaultTargetPlatform == TargetPlatform.android
        ? l10n.invite_landing_google_play
        : l10n.invite_landing_app_store;
    return Theme(
      data: theme,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.inviteCode != null
                          ? l10n.you_have_been_invited
                          : l10n.invite_landing_instruction_title,
                      style: theme.textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                      ),
                      key: const ValueKey('invite-open-or-download'),
                      onPressed: _openOrDownloadApp,
                      icon: const Icon(Icons.open_in_new),
                      label: Text(
                        l10n.invite_landing_open_or_download,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (widget.inviteCode != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        l10n.invite_landing_paste_after_install,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (_handoffError != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _handoffError!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    if (widget.inviteCode != null || storeLink != null) ...[
                      const SizedBox(height: 16),
                      // Highlighted after a tap, so it is what the person sees after
                      // dismissing the browser alert or returning from the store.
                      ExpansionTile(
                        key: _troubleshootKey,
                        controller: _troubleshootController,
                        backgroundColor: _handoffAttempted
                            ? Colors.blue.shade50
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textColor: theme.colorScheme.primary,
                        title: Text(l10n.invite_landing_troubleshoot),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (storeLink != null)
                                  Link(
                                    key: const ValueKey('invite-store-link'),
                                    uri: storeLink,
                                    target: LinkTarget.self,
                                    builder: (context, followLink) =>
                                        _handoffAttempted
                                        ? FilledButton.tonalIcon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  Colors.blue.shade100,
                                              foregroundColor:
                                                  Colors.blue.shade900,
                                            ),
                                            onPressed: followLink,
                                            icon: const Icon(Icons.download),
                                            label: Text(storeLabel),
                                          )
                                        : TextButton.icon(
                                            onPressed: followLink,
                                            icon: const Icon(Icons.download),
                                            label: Text(storeLabel),
                                          ),
                                  ),
                                if (widget.inviteCode != null) ...[
                                  const SizedBox(height: 12),
                                  Text(l10n.invite_landing_manual_steps),
                                  const SizedBox(height: 12),
                                  SelectableText(
                                    widget.inviteCode!,
                                    key: const ValueKey('invite-manual-code'),
                                    style: theme.textTheme.titleLarge,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class const _InviteStep({
  required final int number,
  required final String title,
  required final Widget child,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
