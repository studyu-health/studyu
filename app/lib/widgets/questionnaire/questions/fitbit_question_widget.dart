import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/util/date_time_preferences.dart';
import 'package:studyu_app/util/fitbit_handler.dart';
import 'package:studyu_app/util/google_health.dart';
import 'package:studyu_app/util/string_extensions.dart';
import 'package:studyu_app/widgets/questionnaire/questions/question_widget.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/studyu_flutter_common.dart';

class const FitbitQuestionWidget({
  super.key,
  required final FitbitQuestion question,
  required final String taskId,
  required final Function(Answer) onDone,
}) extends QuestionWidget {
  @override
  State<FitbitQuestionWidget> createState() => _FitbitQuestionWidgetState();
}

class _FitbitQuestionWidgetState() extends State<FitbitQuestionWidget> {
  bool _isLoading = false;

  Future<void> _syncFitbitData() async {
    final state = context.read<AppState>();
    final subject = state.activeSubject;
    if (subject == null || _isLoading) return;
    final question = widget.question;
    final taskId = widget.taskId;
    bool stillActive() =>
        state.activeSubject?.id == subject.id &&
        widget.question.id == question.id &&
        widget.taskId == taskId;
    setState(() => _isLoading = true);
    try {
      final data = await FitbitHandler.syncFitbitData(
        question,
        taskId,
        subject,
      );
      if (!mounted || !stillActive()) return;
      if (data.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.fitbit_data_not_synced),
          ),
        );
        return;
      }
      _showSyncSuccessSnackbar(data);
      widget.onDone(question.constructAnswer(data));
    } catch (error) {
      if (!mounted || !stillActive()) return;
      final strings = AppLocalizations.of(context)!;
      final message = switch (error) {
        FitbitFailure.configuration => strings.fitbit_configuration_error,
        FitbitFailure.authorization => strings.fitbit_authorization_error,
        _ => strings.error_syncing_fitbit_data,
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      StudyULogger.error('Fitbit sync failed (${error.runtimeType}).');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Map<String, Map<String, DateTime>> _calculateSyncDates(
    List<FitbitData> data,
  ) {
    final Map<String, DateTime> earliestDates = {};
    final Map<String, DateTime> latestDates = {};

    for (final d in data) {
      final timestamp = fitbitTimestamp(d).toLocal();
      if (!earliestDates.containsKey(d.type) ||
          timestamp.isBefore(earliestDates[d.type]!)) {
        earliestDates[d.type] = timestamp;
      }
      if (!latestDates.containsKey(d.type) ||
          timestamp.isAfter(latestDates[d.type]!)) {
        latestDates[d.type] = timestamp;
      }
    }
    return {'earliest': earliestDates, 'latest': latestDates};
  }

  void _showSyncDetailsDialog(Map<String, Map<String, DateTime>> syncDates) {
    final dateTimePreferences = context.read<DateTimePreferences?>();
    final earliestDates = syncDates['earliest']!;
    final latestDates = syncDates['latest']!;
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            AppLocalizations.of(context)!.fitbit_data_synced_dialog_title,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppLocalizations.of(context)!.fitbit_data_synced_info),
              for (final type in earliestDates.keys)
                Padding(
                  padding: const EdgeInsets.only(top: 5.0, left: 10.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        type.toPascalCase(),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        AppLocalizations.of(context)!.fitbit_data_earliest_date(
                          //textual representation of the date
                          dateTimePreferences?.formatDateTime(
                                context,
                                earliestDates[type]!,
                              ) ??
                              DateTimeFormat.formatDateTime(
                                context,
                                earliestDates[type]!,
                              ),
                        ),
                      ),
                      Text(
                        AppLocalizations.of(context)!.fitbit_data_latest_date(
                          dateTimePreferences?.formatDateTime(
                                context,
                                latestDates[type]!,
                              ) ??
                              DateTimeFormat.formatDateTime(
                                context,
                                latestDates[type]!,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => context.pop(),
              child: Text(AppLocalizations.of(context)!.fitbit_data_close_btn),
            ),
          ],
        );
      },
    );
  }

  void _showSyncSuccessSnackbar(List<FitbitData> data) {
    final syncDates = _calculateSyncDates(data);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).colorScheme.secondary,
        content: Row(
          children: [
            Icon(
              Icons.check_circle,
              color: Theme.of(context).colorScheme.onSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.fitbit_data_synced,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSecondary,
                ),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: AppLocalizations.of(context)!.fitbit_data_details_btn,
          textColor: Theme.of(context).colorScheme.onSecondary,
          onPressed: () {
            if (mounted) _showSyncDetailsDialog(syncDates);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ElevatedButton(
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.all<Color>(
              Theme.of(context).colorScheme.secondary,
            ),
          ),
          onPressed: _isLoading ? null : _syncFitbitData,
          child: _isLoading
              ? Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: CircularProgressIndicator(
                    color: Theme.of(context).colorScheme.onSecondary,
                  ),
                )
              : Text(AppLocalizations.of(context)!.sync_fitbit_data),
        ),
      ],
    );
  }
}
