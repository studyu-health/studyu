import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/services/invite_store_links.dart';
import 'package:studyu_app/theme.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase/supabase.dart' show PostgrestException;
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
  @visibleForTesting final Future<Study?> Function(String)? lookupStudy,
  @visibleForTesting final void Function(Uri)? navigate,
  @visibleForTesting final void Function(String)? replaceBrowserUrl,
  @visibleForTesting final VoidCallback? onOpenAppFallback,
}) extends StatefulWidget {
  this : assert(inviteCode != null || studyId != null);

  @override
  State<DeepLinkWebLandingPage> createState() => _DeepLinkWebLandingPageState();
}

class _DeepLinkWebLandingPageState() extends State<DeepLinkWebLandingPage> {
  Future<(StudyInvite?, Study?)>? _inviteFuture;
  Future<Study?>? _studyFuture;
  Timer? _copyFeedbackTimer;
  final _troubleshootController = ExpansibleController();
  final _troubleshootKey = GlobalKey();
  bool _handoffAttempted = false;
  bool _inviteCodeCopied = false;
  Object? _iosDownloadRequest;
  bool _iosCopyFailed = false;
  String? _handoffError;

  bool get _isMobile =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _loadLink();
  }

  @override
  void didUpdateWidget(DeepLinkWebLandingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.inviteCode == oldWidget.inviteCode &&
        widget.studyId == oldWidget.studyId) {
      return;
    }
    _copyFeedbackTimer?.cancel();
    _handoffAttempted = false;
    _inviteCodeCopied = false;
    _iosDownloadRequest = null;
    _iosCopyFailed = false;
    _handoffError = null;
    _inviteFuture = null;
    _studyFuture = null;
    _loadLink();
  }

  void _loadLink() {
    final inviteCode = widget.inviteCode;
    if (inviteCode != null && (kIsWeb || widget.replaceBrowserUrl != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Defer past Router._reportRouteInformation so GoRouter does not overwrite the encoded path.
        Timer.run(() {
          if (!mounted || widget.inviteCode != inviteCode) return;
          final encodedPath = '/invite/${Uri.encodeComponent(inviteCode)}';
          if (widget.replaceBrowserUrl != null) {
            widget.replaceBrowserUrl!(encodedPath);
          } else if (kIsWeb) {
            final search = html.window.location.search ?? '';
            html.window.history.replaceState(null, '', '$encodedPath$search');
          }
        });
      });
    }
    if (!_isMobile && inviteCode != null) {
      final lookup =
          widget.lookupInvite ??
          (code) => Study.fetchByInviteCode(code, previewOnly: true);
      _inviteFuture = lookup(inviteCode);
    } else if (!_isMobile && widget.studyId != null) {
      _studyFuture = _lookupPublicStudy(widget.studyId!);
    }
  }

  Future<Study?> _lookupPublicStudy(String studyId) async {
    final lookup = widget.lookupStudy ?? Study.fetchById;
    try {
      final study = await lookup(studyId);
      if (study == null || study.participation == Participation.invite) {
        return null;
      }
      return study;
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST116') return null;
      rethrow;
    }
  }

  @override
  void dispose() {
    _copyFeedbackTimer?.cancel();
    _troubleshootController.dispose();
    super.dispose();
  }

  ThemeData _landingTheme(BuildContext context) {
    final baseTheme = Theme.of(context);
    return baseTheme.copyWith(
      colorScheme: baseTheme.colorScheme.copyWith(
        primary: inviteActionColor,
        onPrimary: Colors.white,
        primaryContainer: Colors.blue.shade50,
        onPrimaryContainer: Colors.blue.shade900,
        secondaryContainer: Colors.blue.shade100,
        onSecondaryContainer: Colors.blue.shade900,
      ),
    );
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

  void _navigateTo(Uri target) {
    final l10n = AppLocalizations.of(context)!;
    try {
      (widget.navigate ?? (uri) => html.window.location.assign(uri.toString()))(
        target,
      );
    } catch (_) {
      setState(() => _handoffError = l10n.invite_landing_open_error);
    }
  }

  void _expandTroubleshoot() {
    _troubleshootController.expand();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tile = _troubleshootKey.currentContext;
      if (tile != null && tile.mounted) {
        Scrollable.ensureVisible(tile, alignment: 0.5);
      }
    });
  }

  Uri _buildAppSchemeUri() {
    final path = widget.inviteCode != null
        ? 'invite/${Uri.encodeComponent(widget.inviteCode!)}'
        : 'study/${Uri.encodeComponent(widget.studyId!)}';
    return Uri.parse(generateAppSchemeLink(path));
  }

  Future<void> _copyInviteCode() async {
    final inviteCode = widget.inviteCode;
    if (inviteCode == null) return;
    final l10n = AppLocalizations.of(context)!;

    try {
      await Clipboard.setData(ClipboardData(text: inviteCode));
    } catch (_) {
      if (mounted) {
        setState(() => _handoffError = l10n.invite_landing_copy_error);
      }
      return;
    }
    if (!mounted) return;

    _copyFeedbackTimer?.cancel();
    setState(() {
      _handoffError = null;
      _inviteCodeCopied = true;
    });
    _copyFeedbackTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _inviteCodeCopied = false);
    });
  }

  Future<void> _downloadAppOnIos() async {
    if (_iosDownloadRequest != null) return;
    final request = Object();
    final inviteCode = widget.inviteCode;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _iosDownloadRequest = request;
      _iosCopyFailed = false;
      _handoffError = null;
    });
    if (inviteCode != null) {
      try {
        // Start the write during the tap, before any asynchronous work.
        await Clipboard.setData(
          ClipboardData(
            text: generateAppDeepLink(
              'invite/${Uri.encodeComponent(inviteCode)}',
            ),
          ),
        );
      } catch (_) {
        if (!mounted || _iosDownloadRequest != request) return;
        setState(() {
          _iosDownloadRequest = null;
          _iosCopyFailed = true;
          _handoffAttempted = true;
          _handoffError = l10n.invite_landing_copy_error;
        });
        _expandTroubleshoot();
        return;
      }
    }
    if (!mounted || _iosDownloadRequest != request) return;
    setState(() => _iosDownloadRequest = null);
    final appStoreUrl = _appStoreUrl();
    if (appStoreUrl != null) {
      // Same-tab HTTPS navigation avoids a popup after the clipboard wait.
      _navigateTo(appStoreUrl);
    } else {
      setState(() => _handoffAttempted = true);
      _expandTroubleshoot();
    }
  }

  void _openInstalledApp() {
    setState(() {
      _handoffError = null;
      _handoffAttempted = true;
    });
    _navigateTo(_buildAppSchemeUri());
    // A web page cannot see whether the app opened, so show the store link and manual steps.
    _expandTroubleshoot();
  }

  void _openOrDownloadOnAndroid() {
    setState(() {
      _handoffError = null;
      _handoffAttempted = true;
    });
    final appLink = _buildAppSchemeUri();
    final playStoreUrl = _playStoreUrl();
    final packageName = androidPackageName;
    // Chrome opens the store by itself when the app is missing.
    final target = playStoreUrl != null && packageName != null
        ? buildAndroidAppIntent(
            appLink: appLink,
            packageName: packageName,
            storeLink: playStoreUrl,
          )
        : appLink;
    _navigateTo(target);
    _expandTroubleshoot();
  }

  Widget _buildOptionHeader(
    ThemeData theme,
    String title,
    String description,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        description,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );

  Widget _buildQrCard(ThemeData theme, AppLocalizations l10n, String qrData) {
    final qrCode = QrCode.fromData(
      data: qrData,
      errorCorrectLevel: QrErrorCorrectLevel.H,
    );
    return Align(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 210),
        child: Semantics(
          key: const Key('invite-qr'),
          image: true,
          label: l10n.invite_landing_qr_label,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: AspectRatio(
              aspectRatio: 1,
              child: PrettyQrView(
                qrImage: QrImage(qrCode),
                decoration: const PrettyQrDecoration(
                  background: Colors.white,
                  image: PrettyQrDecorationImage(
                    image: AssetImage('assets/icon/icon.png'),
                  ),
                  // ignore: experimental_member_use
                  shape: PrettyQrShape.custom(
                    PrettyQrSquaresSymbol(),
                    finderPattern: PrettyQrSmoothSymbol(),
                    alignmentPatterns: PrettyQrDotsSymbol(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInviteCodeCard(
    ThemeData theme,
    AppLocalizations l10n,
    String inviteCode,
  ) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Semantics(
          key: const Key('invite-code-copy-semantics'),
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
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: InkWell(
                key: const Key('invite-code-copy-button'),
                onTap: _copyInviteCode,
                borderRadius: BorderRadius.circular(12),
                hoverColor: theme.colorScheme.surfaceContainerHighest,
                focusColor: theme.colorScheme.surfaceContainerHighest,
                highlightColor: theme.colorScheme.surfaceContainerHigh,
                child: SizedBox(
                  height: 76,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.invite_landing_invite_code,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                inviteCode,
                                key: const Key('invite-code'),
                                maxLines: 1,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          _inviteCodeCopied
                              ? Icons.check_rounded
                              : Icons.copy_rounded,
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
    final studyId = widget.studyId;
    final qrData = inviteCode != null
        ? generateAppDeepLink('invite/${Uri.encodeComponent(inviteCode)}')
        : studyId != null
        ? buildAppLaunchLink(studyId: studyId)
        : null;
    final playStoreUrl = _playStoreUrl();
    final appStoreUrl = _appStoreUrl();
    final compact = MediaQuery.sizeOf(context).width < 600;
    final studyIcon = study == null
        ? null
        : MdiIconsHelper.fromString(study.iconName);
    final hasStudyTitle = study?.title?.trim().isNotEmpty ?? false;
    final hasStudyDescription = study?.description?.trim().isNotEmpty ?? false;

    final heading = error != null
        ? Text(
            inviteCode != null
                ? l10n.invite_landing_unavailable_title
                : l10n.study_landing_unavailable_title,
            style: theme.textTheme.headlineMedium,
          )
        : hasStudyTitle
        ? Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: inviteCode != null
                      ? '${l10n.invite_landing_invited_title} “'
                      : '“',
                ),
                TextSpan(
                  text: study!.title!.trim(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: '”'),
              ],
            ),
            style: theme.textTheme.headlineMedium,
          )
        : Text(
            inviteCode != null
                ? l10n.you_have_been_invited
                : l10n.invite_landing_instruction_title,
            style: theme.textTheme.headlineMedium,
          );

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
                                Semantics(header: true, child: heading),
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
                        const SizedBox(height: 20),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            key: const ValueKey('invite-landing-open-app'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed:
                                widget.onOpenAppFallback ??
                                () =>
                                    GoRouter.maybeOf(context)
                                        ?.go('/${RouteNames.welcome}'),
                            icon: const Icon(Icons.open_in_browser),
                            label: Text(l10n.invite_landing_open_studyu),
                          ),
                        ),
                      ],
                      if (study != null && qrData != null) ...[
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
                                      key: const ValueKey('invite-play-store'),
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
                                      key: const ValueKey('invite-app-store'),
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
                                  final leftHeader = inviteCode != null
                                      ? _buildOptionHeader(
                                          theme,
                                          l10n.invite_landing_enter_code_title,
                                          l10n.invite_landing_phone_instruction,
                                        )
                                      : _buildOptionHeader(
                                          theme,
                                          l10n.invite_landing_public_open_title,
                                          l10n.invite_landing_public_step_join_description,
                                        );
                                  final qrHeader = _buildOptionHeader(
                                    theme,
                                    l10n.invite_landing_scan_qr_title,
                                    l10n.invite_landing_other_device_instruction,
                                  );
                                  final qrCard = _buildQrCard(
                                    theme,
                                    l10n,
                                    qrData,
                                  );
                                  final codeCard = inviteCode != null
                                      ? Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            if (_handoffError != null) ...[
                                              Text(
                                                _handoffError!,
                                                style: TextStyle(
                                                  color:
                                                      theme.colorScheme.error,
                                                ),
                                              ),
                                              const SizedBox(height: 12),
                                            ],
                                            _buildInviteCodeCard(
                                              theme,
                                              l10n,
                                              inviteCode,
                                            ),
                                          ],
                                        )
                                      : null;

                                  if (stacked) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        leftHeader,
                                        if (codeCard != null) ...[
                                          const SizedBox(height: 12),
                                          codeCard,
                                        ],
                                        const SizedBox(height: 24),
                                        qrHeader,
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
                                            leftHeader,
                                            if (codeCard != null) ...[
                                              const SizedBox(height: 12),
                                              codeCard,
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 32),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            qrHeader,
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
                          l10n.invite_landing_public_step_join_description,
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

  Widget _buildDesktopLanding(BuildContext context) {
    if (_inviteFuture != null) {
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

    if (_studyFuture != null) {
      return FutureBuilder<Study?>(
        future: _studyFuture,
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
          final study = snapshot.data;
          if (study == null) {
            return _buildDesktopSurface(
              context,
              error: AppLocalizations.of(context)!.study_landing_invalid,
            );
          }
          return _buildDesktopSurface(context, study: study);
        },
      );
    }

    return _buildDesktopSurface(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = _landingTheme(context);

    if (!_isMobile) {
      return Theme(
        data: theme,
        child: Builder(builder: _buildDesktopLanding),
      );
    }

    final l10n = AppLocalizations.of(context)!;
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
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
                    if (isIos) ...[
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                        key: const ValueKey('invite-download-app'),
                        onPressed: _iosDownloadRequest != null
                            ? null
                            : _downloadAppOnIos,
                        icon: const Icon(Icons.download),
                        label: Text(
                          l10n.invite_landing_download_app,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (widget.inviteCode != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          l10n.invite_landing_paste_after_install,
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                        key: const ValueKey('invite-open-existing-app'),
                        onPressed: _iosDownloadRequest != null
                            ? null
                            : _openInstalledApp,
                        child: Text(
                          l10n.invite_landing_already_installed_open,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                        key: const ValueKey('invite-open-or-download'),
                        onPressed: _openOrDownloadOnAndroid,
                        icon: const Icon(Icons.open_in_new),
                        label: Text(
                          l10n.invite_landing_open_or_download,
                          textAlign: TextAlign.center,
                        ),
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
                            ? theme.colorScheme.primaryContainer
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
                                              minimumSize: const Size(0, 48),
                                            ),
                                            onPressed:
                                                _iosDownloadRequest != null
                                                ? null
                                                : isIos && !_iosCopyFailed
                                                ? _downloadAppOnIos
                                                : followLink,
                                            icon: const Icon(Icons.download),
                                            label: Text(storeLabel),
                                          )
                                        : TextButton.icon(
                                            style: TextButton.styleFrom(
                                              minimumSize: const Size(0, 48),
                                            ),
                                            onPressed:
                                                _iosDownloadRequest != null
                                                ? null
                                                : isIos && !_iosCopyFailed
                                                ? _downloadAppOnIos
                                                : followLink,
                                            icon: const Icon(Icons.download),
                                            label: Text(storeLabel),
                                          ),
                                  ),
                                if (widget.inviteCode != null) ...[
                                  const SizedBox(height: 12),
                                  Text(l10n.invite_landing_manual_steps),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: SelectableText(
                                          widget.inviteCode!,
                                          key: const ValueKey(
                                            'invite-manual-code',
                                          ),
                                          style: theme.textTheme.titleLarge,
                                        ),
                                      ),
                                      IconButton(
                                        key: const ValueKey(
                                          'invite-manual-copy',
                                        ),
                                        tooltip: _inviteCodeCopied
                                            ? l10n.invite_landing_copied
                                            : l10n.invite_landing_copy_code,
                                        onPressed: _iosDownloadRequest != null
                                            ? null
                                            : _copyInviteCode,
                                        icon: Icon(
                                          _inviteCodeCopied
                                              ? Icons.check_rounded
                                              : Icons.copy_rounded,
                                        ),
                                      ),
                                    ],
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
