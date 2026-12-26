import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_material_design_icons/flutter_material_design_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/app_router.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/screens/study/onboarding/invite_qr_scanner.dart';
import 'package:studyu_app/services/invite_code_parser.dart';
import 'package:studyu_app/theme.dart';
import 'package:studyu_app/widgets/invite_paste_control.dart';
import 'package:studyu_app/widgets/study_onboarding_description.dart';
import 'package:studyu_app/widgets/study_tile.dart';
import 'package:studyu_app/widgets/why_dialog.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> navigateToStudyOverview(
  BuildContext context,
  Study study, {
  String? inviteCode,
  List<String>? preselectedIds,
}) async {
  final state = context.read<AppState>()
    ..preselectedInterventionIds = preselectedIds
    ..inviteCode = inviteCode
    ..selectedStudy = study
    // Reset any state left over from an abandoned enrollment.
    ..onboardingPhase = null;
  // Selecting a different study abandons a draft (un-started) subject;
  // a started subject can never reach this flow.
  if (!state.isPreview && state.activeSubject?.startedAt == null) {
    state.activeSubject = null;
  }
  context.push('/${RouteNames.studyOverview}');
}

Future<void> showAppOutdatedDialog(BuildContext context) async {
  await showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        AppLocalizations.of(context)!.study_selection_unsupported_title,
      ),
      content: Text(AppLocalizations.of(context)!.study_selection_unsupported),
      actions: [
        TextButton(
          key: const ValueKey('dialog_ok'),
          onPressed: () => context.pop(),
          child: Text(AppLocalizations.of(context)!.ok),
        ),
      ],
    ),
  );
}

Future<void> showStudyClosedDialog(BuildContext context) async {
  await showDialog(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('study_closed_dialog'),
      title: Text(AppLocalizations.of(context)!.study_selection_closed_title),
      content: Text(AppLocalizations.of(context)!.study_selection_closed),
      actions: [
        TextButton(
          key: const ValueKey('dialog_ok'),
          onPressed: () => context.pop(),
          child: Text(AppLocalizations.of(context)!.ok),
        ),
      ],
    ),
  );
}

class const StudySelectionScreen({
  super.key,
  final Future<ExtractionResult<Study>>? publicStudies,
}) extends StatefulWidget {
  @override
  State<StudySelectionScreen> createState() => _StudySelectionScreenState();
}

class _StudySelectionScreenState() extends State<StudySelectionScreen> {
  bool _hiddenStudies = false;

  Future<ExtractionResult<Study>> get publishedStudies =>
      widget.publicStudies ?? Study.publishedPublicStudies();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.goNamed(RouteNames.welcome);
            }
          },
        ),
        title: Text(AppLocalizations.of(context)!.browse_public_studies),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: RetryFutureBuilder<ExtractionResult<Study>>(
              tryFunction: () => publishedStudies,
              successBuilder:
                  (
                    BuildContext context,
                    ExtractionResult<Study>? extractionResult,
                  ) {
                    final studies = extractionResult!.extracted;
                    if (extractionResult is ExtractionFailedException<Study>) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_hiddenStudies) return;
                        debugPrint(
                          '${extractionResult.notExtracted.length} studies could not be extracted.',
                        );
                        setState(() {
                          _hiddenStudies = true;
                        });
                      });
                    }

                    return CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          sliver: SliverToBoxAdapter(
                            child: StudyOnboardingDescription(
                              text: AppLocalizations.of(context)!
                                  .study_selection_single,
                              actionLabel: AppLocalizations.of(context)!
                                  .study_selection_single_why,
                              onAction: () => showDialog(
                                context: context,
                                builder: (context) => WhyDialog(
                                  content: AppLocalizations.of(context)!
                                      .study_selection_single_reason,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 24)),
                        if (_hiddenStudies) ...[
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            sliver: SliverToBoxAdapter(
                              child: MaterialBanner(
                                padding: const EdgeInsets.all(8),
                                leading: const Icon(
                                  MdiIcons.exclamationThick,
                                  color: Colors.orange,
                                  size: 32,
                                ),
                                content: Text(
                                  AppLocalizations.of(context)!
                                      .study_selection_hidden_studies,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                actions: const [SizedBox.shrink()],
                                backgroundColor: Colors.yellow[100],
                              ),
                            ),
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: 16)),
                        ],
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                          sliver: studies.isEmpty
                              ? const SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: NoPublicStudiesWidget(),
                                )
                              : SliverList.builder(
                                  itemCount: studies.length,
                                  itemBuilder: (context, index) {
                                    final study = studies[index];
                                    return Material(
                                      child: InkWell(
                                        onTap: () {
                                          unawaited(
                                            navigateToStudyOverview(
                                              context,
                                              study,
                                            ),
                                          );
                                        },
                                        child: Hero(
                                          tag: 'study_tile_${study.id}',
                                          child: Material(
                                            type: MaterialType.transparency,
                                            child: StudyTile.fromStudy(
                                              study: study,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  },
            ),
          ),
        ),
      ),
    );
  }
}

class const NoPublicStudiesWidget({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              l10n.study_selection_no_public_studies,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}

class const InviteCodeDialog({
  super.key,
  @visibleForTesting
  final Future<(StudyInvite?, Study?)> Function(String)? lookupInvite,
}) extends StatefulWidget {
  @override
  State<InviteCodeDialog> createState() => _InviteCodeDialogState();
}

class _InviteCodeDialogState() extends State<InviteCodeDialog> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _fieldKey = GlobalKey();
  String? _errorMessage;
  bool _pastingInvite = false;
  bool _submitting = false;
  bool _hasText = false;
  // Paste already parsed this code; parsing it again could reject a code like `//abc`.
  String? _pastedCode;

  bool get _canUseHelpers => !_hasText && !_submitting;
  bool get _canSubmit => !_submitting && _controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
  }

  void _onTextChanged() {
    final hasText = _controller.text.isNotEmpty;
    final pastedCleared =
        _pastedCode != null && _controller.text != _pastedCode;
    if (pastedCleared) _pastedCode = null;
    if (hasText != _hasText || _errorMessage != null) {
      setState(() {
        _hasText = hasText;
        _errorMessage = null;
      });
    }
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fieldContext = _fieldKey.currentContext;
      if (fieldContext != null && fieldContext.mounted) {
        Scrollable.ensureVisible(fieldContext, alignment: 0.2);
      }
    });
  }

  Future<void> _pasteInvite() async {
    if (_pastingInvite || !_canUseHelpers) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _pastingInvite = true);
    try {
      final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
      if (mounted) _applyPastedInvite(clipboard?.text);
    } catch (_) {
      if (mounted) setState(() => _errorMessage = l10n.invite_paste_error);
    } finally {
      if (mounted) setState(() => _pastingInvite = false);
    }
  }

  void _applyPastedInvite(String? text) {
    if (!mounted || !_canUseHelpers) return;
    final l10n = AppLocalizations.of(context)!;
    final raw = text ?? '';
    if (raw.trim().isEmpty) {
      setState(() => _errorMessage = l10n.invite_paste_empty);
      return;
    }
    final code = inviteCodeFromPaste(raw);
    if (code == null) {
      setState(() => _errorMessage = l10n.invite_paste_invalid);
      return;
    }
    _pastedCode = code;
    _controller
      ..text = code
      ..selection = TextSelection.collapsed(offset: code.length);
    setState(() {
      _hasText = true;
      _errorMessage = null;
    });
  }

  void _clearInput() {
    _pastedCode = null;
    _controller.clear();
    setState(() {
      _hasText = false;
      _errorMessage = null;
    });
  }

  Future<void> _scanInviteCode() async {
    if (!_canUseHelpers) return;
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const InviteQrScannerScreen()),
    );
    if (!mounted || code == null) return;

    _pastedCode = null;
    _controller
      ..text = code
      ..selection = TextSelection.collapsed(offset: code.length);
    setState(() {
      _hasText = code.isNotEmpty;
      _errorMessage = null;
    });
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTextChanged)
      ..dispose();
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  Future<void> _submitInviteCode() async {
    if (!_canSubmit) return;
    final text = _controller.text;
    // Typed and scanned text: extract StudyU links, look up anything else as a code.
    final code = text == _pastedCode ? text : inviteCodeFromScan(text);
    if (code == null) {
      setState(
        () => _errorMessage = AppLocalizations.of(context)!.invalid_invite_code,
      );
      return;
    }
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final lookup = widget.lookupInvite ?? Study.fetchByInviteCode;
      final (invite, study) = await lookup(code);

      if (!mounted) return;

      if (invite == null || study == null) {
        setState(() {
          _errorMessage = AppLocalizations.of(context)!.invalid_invite_code;
        });
        return;
      }

      setState(() {
        _errorMessage = null;
      });

      if (study.isClosed) {
        if (!context.mounted) return;
        context.pop();
        await showStudyClosedDialog(context);
        return;
      }

      if (!context.mounted) return;
      context.pop();

      await navigateToStudyOverview(
        context,
        study,
        inviteCode: invite.code,
        preselectedIds: invite.preselectedInterventionIds,
      );
    } catch (e) {
      if (!mounted) return;
      if (e is ArgumentError) {
        // A newer study schema requires an app update.
        setState(() => _errorMessage = null);
        context.pop();
        await showAppOutdatedDialog(context);
      } else if (e is PostgrestException) {
        setState(
          () =>
              _errorMessage = AppLocalizations.of(context)!
                  .error_occurred_with_message(e.message),
        );
      } else {
        setState(
          () =>
              _errorMessage = AppLocalizations.of(context)!.invalid_invite_code,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final dialogColorScheme = Theme.of(context).colorScheme.copyWith(
      primary: inviteActionColor,
      onPrimary: Colors.white,
      primaryContainer: Colors.blue.shade50,
      onPrimaryContainer: Colors.blue.shade900,
      secondaryContainer: Colors.blue.shade100,
      onSecondaryContainer: Colors.blue.shade900,
    );
    // Dialog animates its keyboard inset, which clips the field after Flutter
    // scrolls it into view. Apply the inset directly instead.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        // Above 2x the keyboard hides the field; 2x still meets WCAG text resize.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 2,
          child: Theme(
            data: Theme.of(context).copyWith(colorScheme: dialogColorScheme),
            child: AlertDialog(
              scrollable: true,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              title: Text(l10n.private_study_invite_code),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.private_study_invite_code_description),
                  const SizedBox(height: 16),
                  KeyedSubtree(
                    key: _fieldKey,
                    child: TextFormField(
                      key: const ValueKey('invite_code_input'),
                      controller: _controller,
                      focusNode: _focusNode,
                      enabled: !_submitting,
                      validator: (_) => _errorMessage,
                      autovalidateMode: AutovalidateMode.always,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) {
                        if (_canSubmit) unawaited(_submitInviteCode());
                      },
                      decoration: InputDecoration(
                        labelText: l10n.invite_code,
                        errorMaxLines: 6,
                        suffixIcon: _hasText
                            ? IconButton(
                                key: const ValueKey('invite_code_clear'),
                                tooltip: l10n.invite_clear,
                                onPressed: _submitting ? null : _clearInput,
                                icon: const Icon(Icons.clear),
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // iOS refuses a direct clipboard read, so it gets the system paste button.
                      if (!kIsWeb &&
                          defaultTargetPlatform == TargetPlatform.iOS)
                        InvitePasteControl(
                          key: const ValueKey('invite_code_paste'),
                          label: l10n.invite_paste,
                          enabled: _canUseHelpers,
                          onPaste: _applyPastedInvite,
                        )
                      else
                        FilledButton.tonalIcon(
                          key: const ValueKey('invite_code_paste'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: _canUseHelpers && !_pastingInvite
                              ? _pasteInvite
                              : null,
                          icon: const Icon(Icons.content_paste),
                          label: Text(l10n.invite_paste),
                        ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('invite_code_scan'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _canUseHelpers ? _scanInviteCode : null,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: Text(l10n.scan_invite_code),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  key: const ValueKey('invite_code_cancel'),
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  key: const ValueKey('invite_code_continue'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _canSubmit ? _submitInviteCode : null,
                  child: _submitting
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(l10n.continue_label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
