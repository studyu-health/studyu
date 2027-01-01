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
import 'package:studyu_app/services/invite_clipboard_hint.dart';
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

const _inviteSheetDesktopBreakpoint = 600.0;

Future<void> showInviteCodeSheet(
  BuildContext context, {
  bool askIfInvited = false,
  @visibleForTesting
  Future<(StudyInvite?, Study?)> Function(String)? lookupInvite,
  @visibleForTesting
  Future<ClipboardInviteHint> Function()? detectClipboardHint,
}) {
  if (MediaQuery.sizeOf(context).width < _inviteSheetDesktopBreakpoint) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 260),
        reverseDuration: Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
      builder: (_) => InviteCodeDialog(
        isBottomSheet: true,
        askIfInvited: askIfInvited,
        lookupInvite: lookupInvite,
        detectClipboardHint: detectClipboardHint,
      ),
    );
  }
  return showDialog<void>(
    context: context,
    animationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 220),
      reverseDuration: Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (_) => InviteCodeDialog(
      askIfInvited: askIfInvited,
      lookupInvite: lookupInvite,
      detectClipboardHint: detectClipboardHint,
    ),
  );
}

class const InviteCodeDialog({
  super.key,
  final bool isBottomSheet = false,
  final bool askIfInvited = false,
  @visibleForTesting
  final Future<(StudyInvite?, Study?)> Function(String)? lookupInvite,
  @visibleForTesting
  final Future<ClipboardInviteHint> Function()? detectClipboardHint,
}) extends StatefulWidget {
  @override
  State<InviteCodeDialog> createState() => _InviteCodeDialogState();
}

class _InviteCodeDialogState()
    extends State<InviteCodeDialog>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _fieldKey = GlobalKey();
  ClipboardInviteHint _clipboardHint = ClipboardInviteHint.unknown;
  int _hintRequestId = 0;
  String? _errorMessage;
  bool _pastingInvite = false;
  bool _submitting = false;
  bool _hasText = false;
  String _lastText = '';
  // Paste already parsed this code; parsing it again could reject a code like `//abc`.
  String? _pastedCode;
  String? _otherPastedCode;

  bool get _canUseHelpers => !_hasText && !_submitting;
  // iOS names this action differently from Android in some languages.
  String get _pasteLabel => defaultTargetPlatform == TargetPlatform.iOS
      ? MaterialLocalizations.of(context).pasteButtonLabel
      : AppLocalizations.of(context)!.invite_paste;
  bool get _canSubmit => !_submitting && _controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
    unawaited(_refreshClipboardHint());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshClipboardHint());
    }
  }

  @override
  void didChangeMetrics() {
    if (_focusNode.hasFocus) {
      _scrollFieldIntoView();
    }
  }

  Future<void> _refreshClipboardHint() async {
    final requestId = ++_hintRequestId;
    final detect = widget.detectClipboardHint ?? detectClipboardInviteHint;
    final hint = await detect();
    if (mounted && requestId == _hintRequestId && hint != _clipboardHint) {
      setState(() => _clipboardHint = hint);
    }
  }

  void _onTextChanged() {
    // The controller also reports cursor moves.
    if (_controller.text == _lastText) return;
    _lastText = _controller.text;
    final hasText = _controller.text.isNotEmpty;
    final pastedCleared =
        _pastedCode != null && _controller.text != _pastedCode;
    if (pastedCleared) _pastedCode = null;
    setState(() {
      _hasText = hasText;
      _errorMessage = null;
    });
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) return;
    _scrollFieldIntoView();
  }

  void _scrollFieldIntoView() {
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
      setState(() => _errorMessage = l10n.invite_paste_empty(_pasteLabel));
      return;
    }
    final code = inviteCodeFromPaste(raw);
    if (code == null) {
      setState(() => _errorMessage = l10n.invite_paste_invalid);
      return;
    }
    _pastedCode = code;
    _otherPastedCode = otherInviteCode(raw, code);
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
    WidgetsBinding.instance.removeObserver(this);
    _controller
      ..removeListener(_onTextChanged)
      ..dispose();
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  Future<(StudyInvite?, Study?)> _lookupInvite(String text) async {
    final isPasted = text == _pastedCode;
    // Typed and scanned text: extract StudyU links, look up anything else as a code.
    final code = isPasted ? text : inviteCodeFromScan(text);
    if (code == null) return (null, null);
    final lookup = widget.lookupInvite ?? Study.fetchByInviteCode;
    final result = await lookup(code);
    final otherCode = isPasted ? _otherPastedCode : otherInviteCode(text, code);
    if (result.$2 != null || otherCode == null) return result;
    return await lookup(otherCode);
  }

  Future<void> _submitInviteCode() async {
    if (!_canSubmit) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final (invite, study) = await _lookupInvite(_controller.text);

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

  OutlineInputBorder _inputBorder({required Color color, double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dialogColorScheme = theme.colorScheme.copyWith(
      primary: inviteActionColor,
      onPrimary: Colors.white,
      primaryContainer: Colors.blue.shade50,
      onPrimaryContainer: Colors.blue.shade900,
      secondaryContainer: Colors.blue.shade100,
      onSecondaryContainer: Colors.blue.shade900,
      surface: Colors.white,
      surfaceContainerHigh: Colors.white,
      surfaceContainerHighest: const Color(0xFFF1F5F9),
      outlineVariant: const Color(0xFFE2E8F0),
    );
    final themedData = theme.copyWith(colorScheme: dialogColorScheme);

    // Apply the keyboard inset directly so scrolling the field stays aligned.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        // Above 2x the keyboard hides the field; 2x still meets WCAG text resize.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 2,
          child: Theme(
            data: themedData,
            child: Builder(
              builder: (context) {
                final content = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              widget.askIfInvited
                                  ? l10n.invite_question_title
                                  : l10n.private_study_invite_code,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          key: const ValueKey('invite_code_cancel'),
                          tooltip: l10n.cancel,
                          onPressed: _submitting
                              ? null
                              : () => Navigator.of(context).pop(),
                          style: IconButton.styleFrom(
                            backgroundColor: dialogColorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.65),
                            fixedSize: const Size(40, 40),
                          ),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.askIfInvited
                          ? l10n.invite_question_description
                          : l10n.private_study_invite_code_description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: dialogColorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    KeyedSubtree(
                      key: _fieldKey,
                      child: TextFormField(
                        key: const ValueKey('invite_code_input'),
                        controller: _controller,
                        focusNode: _focusNode,
                        enabled: !_submitting,
                        autocorrect: false,
                        enableSuggestions: false,
                        validator: (_) => _errorMessage,
                        autovalidateMode: AutovalidateMode.always,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) {
                          if (_canSubmit) unawaited(_submitInviteCode());
                        },
                        style: _hasText
                            ? theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.6,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              )
                            : null,
                        decoration: InputDecoration(
                          labelText: l10n.invite_code,
                          hintText: l10n.invite_code_example_hint,
                          filled: true,
                          fillColor: _hasText
                              ? Colors.white
                              : const Color(0xFFF8FAFC),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 16,
                          ),
                          border: _inputBorder(
                            color: const Color(0xFFCBD5E1),
                            width: 1.2,
                          ),
                          enabledBorder: _inputBorder(
                            color: _hasText
                                ? inviteActionColor.withValues(alpha: 0.55)
                                : const Color(0xFFCBD5E1),
                            width: _hasText ? 1.5 : 1.2,
                          ),
                          focusedBorder: _inputBorder(
                            color: inviteActionColor,
                            width: 2,
                          ),
                          errorBorder: _inputBorder(
                            color: dialogColorScheme.error,
                          ),
                          focusedErrorBorder: _inputBorder(
                            color: dialogColorScheme.error,
                            width: 2,
                          ),
                          disabledBorder: _inputBorder(
                            color: Colors.grey.shade200,
                          ),
                          errorMaxLines: 6,
                          suffixIcon: _hasText
                              ? IconButton(
                                  key: const ValueKey('invite_code_clear'),
                                  tooltip: l10n.invite_clear,
                                  onPressed: _submitting ? null : _clearInput,
                                  icon: const Icon(Icons.close_rounded),
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topLeft,
                      child:
                          !_hasText && _clipboardHint == ClipboardInviteHint.url
                          ? Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Container(
                                  key: const ValueKey(
                                    'invite_clipboard_link_chip',
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    border: Border.all(
                                      color: Colors.blue.shade200,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.link_rounded,
                                        size: 15,
                                        color: inviteActionColor,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          l10n.invite_clipboard_link_ready,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                color: Colors.blue.shade900,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    Builder(
                      builder: (context) {
                        final stackHelperButtons =
                            MediaQuery.sizeOf(context).width < 360 ||
                            MediaQuery.textScalerOf(context).scale(1) > 1.25;
                        final helperButtonStyle = FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                        );
                        // iOS refuses a direct clipboard read, so it gets the system paste button.
                        final Widget pasteButton =
                            !kIsWeb &&
                                defaultTargetPlatform == TargetPlatform.iOS &&
                                _canUseHelpers
                            ? InvitePasteControl(
                                key: const ValueKey('invite_code_paste'),
                                label: _pasteLabel,
                                expand: true,
                                onPaste: _applyPastedInvite,
                              )
                            : FilledButton.tonalIcon(
                                key: const ValueKey('invite_code_paste'),
                                style: helperButtonStyle,
                                onPressed: _canUseHelpers && !_pastingInvite
                                    ? _pasteInvite
                                    : null,
                                icon: const Icon(
                                  Icons.content_paste_rounded,
                                  size: 18,
                                ),
                                label: Text(_pasteLabel),
                              );
                        final scanButton = FilledButton.tonalIcon(
                          key: const ValueKey('invite_code_scan'),
                          style: helperButtonStyle,
                          onPressed: _canUseHelpers ? _scanInviteCode : null,
                          icon: const Icon(Icons.qr_code_scanner, size: 18),
                          label: Text(l10n.scan_invite_code),
                        );
                        if (stackHelperButtons) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              pasteButton,
                              const SizedBox(height: 10),
                              scanButton,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: pasteButton),
                            const SizedBox(width: 10),
                            Expanded(child: scanButton),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const ValueKey('invite_code_continue'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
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
                );

                if (widget.isBottomSheet) {
                  return Material(
                    key: const ValueKey('invite_code_sheet'),
                    color: dialogColorScheme.surface,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    elevation: 6,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExcludeSemantics(
                            child: Container(
                              width: 40,
                              height: 4,
                              margin: const EdgeInsets.only(top: 12, bottom: 4),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade300,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                          Flexible(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                              child: content,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Dialog(
                  key: const ValueKey('invite_code_dialog'),
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  clipBehavior: Clip.antiAlias,
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                      child: content,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
