import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:studyu_app/models/app_state.dart';
import 'package:studyu_app/wearables/wearable_card.dart';
import 'package:studyu_app/widgets/questionnaire/questions/question_widget.dart';
import 'package:studyu_core/core.dart';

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
  @override
  Widget build(BuildContext context) {
    final subject = context.watch<AppState>().activeSubject;
    if (subject == null) return const SizedBox.shrink();
    return WearableCard(
      subject: subject,
      question: widget.question,
      taskId: widget.taskId,
      // The import owns the readings. Do not copy them into the scheduled answer.
      onImported: () {
        if (mounted &&
            context.read<AppState>().activeSubject?.id == subject.id) {
          widget.onDone(widget.question.constructAnswer([]));
        }
      },
    );
  }
}
