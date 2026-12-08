import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/features/email/email_status.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';

class const ChangeEmailDialog({super.key}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<ChangeEmailDialog> createState() => _ChangeEmailDialogState();
}

class _ChangeEmailDialogState() extends ConsumerState<ChangeEmailDialog> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final strings = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(designerEmailRepositoryProvider).request(
        'change_request',
        {'email': _email.text.trim(), 'password': _password.text},
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = emailErrorText(strings, error));
    } finally {
      if (mounted) {
        _password.clear();
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(strings.designer_email_change),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.designer_email_change_help),
            TextFormField(
              controller: _email,
              enabled: !_busy,
              autofocus: true,
              decoration: InputDecoration(
                labelText: strings.designer_email_new,
              ),
              keyboardType: TextInputType.emailAddress,
              validator: (value) => isInvitationEmail(value?.trim() ?? '')
                  ? null
                  : strings.designer_email_invalid,
            ),
            TextFormField(
              controller: _password,
              enabled: !_busy,
              obscureText: true,
              decoration: InputDecoration(
                labelText: strings.form_field_password_current,
              ),
              validator: (value) => value == null || value.isEmpty
                  ? strings.form_field_password_current_hint
                  : null,
              onFieldSubmitted: (_) => _submit(),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error case final error?)
              Semantics(liveRegion: true, child: Text(error)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(strings.dialog_cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(strings.designer_email_send_link),
        ),
      ],
    );
  }
}

Future<void> showChangeEmailDialog(BuildContext context) async {
  final requested = await showDialog<bool>(
    context: context,
    builder: (_) => const ChangeEmailDialog(),
  );
  if (requested == true && context.mounted) {
    showEmailStatus(
      context,
      AppLocalizations.of(context)!.designer_email_change_sent,
    );
  }
}
