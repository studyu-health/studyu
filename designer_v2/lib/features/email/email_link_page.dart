import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/features/email/email_status.dart';
import 'package:studyu_designer_v2/features/email/study_invitations.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/routing/router_intent.dart';

enum DesignerEmailLink() {
  invite,
  verify,
  change,
}

class const DesignerEmailLinkPage({
  required final DesignerEmailLink kind,
  required final String? token,
  super.key,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<DesignerEmailLinkPage> createState() =>
      _DesignerEmailLinkPageState();
}

class _DesignerEmailLinkPageState()
    extends ConsumerState<DesignerEmailLinkPage> {
  Future<Map<String, dynamic>>? _preview;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final token = widget.token;
    if (widget.kind == DesignerEmailLink.invite && token != null) {
      _preview = ref.read(designerEmailRepositoryProvider).request(
        'invite_preview',
        {'token': token},
      );
    }
  }

  Future<void> _submit({bool decline = false}) async {
    final token = widget.token;
    if (token == null || _busy) return;
    final strings = AppLocalizations.of(context)!;
    final repository = ref.read(designerEmailRepositoryProvider);
    final operation = switch (widget.kind) {
      DesignerEmailLink.invite => decline ? 'invite_decline' : 'invite_accept',
      DesignerEmailLink.verify => 'verification_confirm',
      DesignerEmailLink.change => 'change_confirm',
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await repository.request(operation, {'token': token});
      if (widget.kind == DesignerEmailLink.change) {
        try {
          await repository.refreshEmail();
        } on Exception {
          // An expired session can sign in with the confirmed address.
        }
      }
      if (!mounted) return;
      final account = ref.read(designerEmailAccountProvider);
      if (account != null) ref.invalidate(designerInboxProvider(account));
      final studyId = data['study_id'] as String?;
      final intent = switch (widget.kind) {
        DesignerEmailLink.invite =>
          studyId == null
              ? RoutingIntents.studiesShared
              : RoutingIntents.study(studyId),
        _ => RoutingIntents.studies,
      };
      if (widget.kind != DesignerEmailLink.invite) {
        showEmailStatus(
          context,
          widget.kind == DesignerEmailLink.verify
              ? strings.designer_email_verified
              : strings.designer_email_changed,
        );
      }
      ref.read(routerProvider).dispatch(intent);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = emailErrorText(strings, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final label = switch (widget.kind) {
      DesignerEmailLink.invite => strings.designer_invitation_review,
      DesignerEmailLink.verify => strings.designer_email_verify,
      DesignerEmailLink.change => strings.designer_email_change_confirm,
    };
    return Scaffold(
      appBar: AppBar(title: Text(label)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: FutureBuilder(
              future: _preview,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const CircularProgressIndicator();
                }
                final data = snapshot.data;
                final preview = data != null && !data.containsKey('study_id')
                    ? DesignerStudyInvitation.fromJson(data)
                    : null;
                final available = widget.token != null && !snapshot.hasError;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (preview != null) ...[
                      Text(
                        preview.title,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      InvitationPermissions(invitation: preview),
                    ],
                    if (!available)
                      Text(
                        snapshot.hasError
                            ? emailErrorText(strings, snapshot.error!)
                            : strings.designer_email_link_unavailable,
                      ),
                    if (_busy) const LinearProgressIndicator(),
                    if (_error case final error?)
                      Semantics(liveRegion: true, child: Text(error)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => ref
                                    .read(routerProvider)
                                    .dispatch(RoutingIntents.studies),
                          child: Text(strings.dialog_close),
                        ),
                        if (!available || _error != null)
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => ref
                                      .read(authRepositoryProvider)
                                      .signOut(),
                            child: Text(strings.navlink_logout),
                          ),
                        if (preview != null)
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _submit(decline: true),
                            child: Text(strings.designer_invitation_decline),
                          ),
                        if (available)
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: Text(switch (widget.kind) {
                              DesignerEmailLink.invite =>
                                preview != null
                                    ? strings.designer_invitation_accept
                                    : strings.designer_invitation_open,
                              _ => label,
                            }),
                          ),
                      ],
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
