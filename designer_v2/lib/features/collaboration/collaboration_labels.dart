import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/collaboration_repository.dart';

extension CollaborationEventLabel on CollaborationEventKind {
  String get label => switch (this) {
    CollaborationEventKind.accessGranted => tr.collaboration_access_granted,
    CollaborationEventKind.accessChanged => tr.collaboration_access_changed,
    CollaborationEventKind.accessRevoked => tr.collaboration_access_revoked,
    CollaborationEventKind.inviteCreated => tr.collaboration_invite_created,
    CollaborationEventKind.inviteRevoked => tr.collaboration_invite_revoked,
    CollaborationEventKind.inviteRestored => tr.collaboration_invite_restored,
    CollaborationEventKind.invitePreselectionChanged =>
      tr.collaboration_invite_preselection_changed,
  };
}

String collaborationDate(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(Localizations.localeOf(context).toString())
        .add_jm()
        .format(date.toLocal());
