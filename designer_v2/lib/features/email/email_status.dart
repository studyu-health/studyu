import 'package:flutter/material.dart';
import 'package:studyu_designer_v2/localization/app_localizations.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';

String emailErrorText(AppLocalizations strings, Object error) =>
    switch (error) {
      DesignerEmailException(code: 'invalid_link') =>
        strings.designer_email_link_unavailable,
      DesignerEmailException(code: 'password') =>
        strings.designer_email_incorrect_password,
      DesignerEmailException(code: 'rate_limit') =>
        strings.designer_email_rate_limit,
      DesignerEmailException(code: 'delivery_failed') =>
        strings.designer_email_delivery_failed,
      DesignerEmailException(code: 'email_change_failed') =>
        strings.designer_email_change_failed,
      DesignerEmailException(code: 'invalid_request') =>
        strings.designer_email_invalid_request,
      _ => strings.sync_failed,
    };

void showEmailStatus(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class const InvitationBadge({
  required final int count,
  final bool dot = false,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: AppLocalizations.of(context)!.designer_invitation_count(count),
      child: ExcludeSemantics(
        child: Badge(
          backgroundColor: colors.error,
          textColor: colors.onError,
          label: dot ? null : Text('$count'),
        ),
      ),
    );
  }
}
