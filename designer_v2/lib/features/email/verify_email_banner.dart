import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/features/email/change_email_dialog.dart';
import 'package:studyu_designer_v2/features/email/email_status.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';

class const VerifyEmailBanner({super.key}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<VerifyEmailBanner> createState() => _VerifyEmailBannerState();
}

class _VerifyEmailBannerState() extends ConsumerState<VerifyEmailBanner> {
  bool _sending = false;

  Future<void> _resend() async {
    final strings = AppLocalizations.of(context)!;
    setState(() => _sending = true);
    try {
      await ref
          .read(designerEmailRepositoryProvider)
          .request('verification_resend');
      if (mounted) {
        showEmailStatus(context, strings.designer_email_verification_sent);
      }
    } on Exception catch (error) {
      if (mounted) showEmailStatus(context, emailErrorText(strings, error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    return MaterialBanner(
      padding: const EdgeInsets.all(8),
      content: Text(strings.designer_email_verify),
      leading: const Icon(Icons.mark_email_unread_outlined),
      actions: [
        TextButton(
          onPressed: _sending ? null : _resend,
          child: Text(strings.designer_email_resend),
        ),
        TextButton(
          onPressed: () => showChangeEmailDialog(context),
          child: Text(strings.designer_email_change),
        ),
      ],
    );
  }
}
