import 'dart:async';
import 'dart:convert';

import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/constants.dart';
import 'package:studyu_designer_v2/domain/schedule.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_controller.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/question/question_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/questionnaire_draft_autosave.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/questionnaire_form_controller_mixin.dart';
import 'package:studyu_designer_v2/features/design/shared/schedule/schedule_form_controller_mixin.dart';
import 'package:studyu_designer_v2/features/design/study_form_validation.dart';
import 'package:studyu_designer_v2/features/forms/form_validation.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model_collection.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model_collection_actions.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/routing/router_config.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';
import 'package:studyu_designer_v2/utils/riverpod.dart';
import 'package:uuid/uuid.dart';

class MeasurementSurveyFormViewModel({
  required final Study study,
  super.delegate,
  super.formData,
  super.validationSet = StudyFormValidationSet.draft,
  final Future<void> Function(MeasurementSurveyFormViewModel)? onDraftChanged,
}) extends ManagedFormViewModel<MeasurementSurveyFormData>
    with WithQuestionnaireControls, WithScheduleControls
    implements
        IFormViewModelDelegate<QuestionFormViewModel>,
        IListActionProvider<QuestionFormViewModel>,
        IProviderArgsResolver<QuestionFormViewModel, QuestionFormRouteArgs> {
  this {
    if (isDraftAutosaveEnabled) {
      _savedDraftData = formData;
      _draft = QuestionnaireDraftAutosave(
        changes: form.valueChanges,
        initialSnapshot: formData == null ? null : buildDraftFormData(),
        snapshot: buildDraftFormData,
        fingerprint: _draftJson,
        save: (_) => onDraftChanged!(this),
        canSave: () =>
            !isReadonly &&
            questionModels.every((question) => question.canSaveDraft),
        prepare: _prepareDraft,
        onSaved: (data) {
          _savedDraftData = data;
          _sourceSchedule = data.toSchedule();
          if (formMode == FormMode.create) formMode = FormMode.edit;
        },
      );
    }
  }

  QuestionnaireDraftAutosave<MeasurementSurveyFormData>? _draft;
  MeasurementSurveyFormData? _savedDraftData;
  Schedule? _sourceSchedule;
  @override
  bool get useScopedConditionQuestions => isDraftAutosaveEnabled;

  bool get isDraftAutosaveEnabled => onDraftChanged != null;

  bool get isDraftDirty =>
      isDraftAutosaveEnabled && (_draft!.isDirty || hasPendingConditionChanges);

  bool get isDraftSaving => _draft?.isSaving ?? false;

  @override
  bool get isDirty => isDraftAutosaveEnabled ? isDraftDirty : super.isDirty;

  @override
  MeasurementSurveyFormData? get formData => _savedDraftData ?? super.formData;

  Future<void> flushDraft() => _draft?.flush() ?? Future.value();

  void _prepareDraft() {
    if (isDraftDirty) prepareQuestionnaireDraft();
  }

  String _draftJson(MeasurementSurveyFormData data) =>
      jsonEncode(data.toQuestionnaireTask());

  void applyRemoteDraft(MeasurementSurveyFormData data) {
    if (!isDraftAutosaveEnabled || isDraftDirty || isDraftSaving) return;
    final incomingJson = _draftJson(data);
    if (_draft!.matchesSaved(data) ||
        (_savedDraftData != null &&
            incomingJson == _draftJson(_savedDraftData!))) {
      return;
    }
    _loadDraft(data);
  }

  void discardDraft(MeasurementSurveyFormData? latest) {
    if (!isDraftAutosaveEnabled || isDraftSaving) return;
    if (latest case final data?) {
      _loadDraft(data, resetQuestionControls: true);
    } else {
      _draft!.markSaved(buildDraftFormData());
    }
  }

  void _loadDraft(
    MeasurementSurveyFormData data, {
    bool resetQuestionControls = false,
  }) {
    _savedDraftData = data;
    _setSurveyControlsFrom(data);
    setQuestionnaireControlsFrom(
      data.questionnaireFormData,
      reuseQuestions: true,
      resetQuestionControls: resetQuestionControls,
    );
    if (isReadonly) questionFormViewModels.read();
    _draft!.markSaved(buildDraftFormData());
    finalizeInitializationBaseline();
  }

  @override
  Future<void> cancel() async {
    if (isDraftAutosaveEnabled) {
      await flushDraft();
    } else {
      await super.cancel();
    }
  }

  @override
  Future<void> save() async {
    if (isDraftAutosaveEnabled) {
      await flushDraft();
    } else {
      await super.save();
    }
  }

  @override
  void dispose() {
    _draft?.dispose();
    if (isDraftAutosaveEnabled) {
      for (final question in questionModels) {
        question.dispose();
      }
    }
    super.dispose();
  }

  // - Form fields

  final FormControl<MeasurementID> measurementIdControl = FormControl(
    value: const Uuid().v4(),
  ); // hidden
  final FormControl<MeasurementID> instanceIdControl = FormControl(
    value: const Uuid().v4(),
  ); // hidden
  final FormControl<String> surveyTitleControl = FormControl(
    value: MeasurementSurveyFormData.kDefaultTitle,
  );
  final FormControl<String> surveyIntroTextControl = FormControl(value: '');
  final FormControl<String> surveyOutroTextControl = FormControl(value: '');

  MeasurementID get measurementId => measurementIdControl.value!;
  MeasurementID get instanceId => instanceIdControl.value!;

  @override
  FormValidationConfigSet get sharedValidationConfig => {
    StudyFormValidationSet.draft: [titleRequired, atLeastOneQuestion],
    StudyFormValidationSet.publish: [titleRequired, atLeastOneQuestion],
    StudyFormValidationSet.test: [titleRequired, atLeastOneQuestion],
  };

  FormControlValidation get titleRequired => FormControlValidation(
    control: surveyTitleControl,
    validators: [Validators.required],
    validationMessages: {
      ValidationMessage.required: (error) =>
          tr.form_field_measurement_survey_title_required,
    },
  );

  FormControlValidation get atLeastOneQuestion => FormControlValidation(
    control: questionsArray,
    validators: [Validators.minLength(1)],
    validationMessages: {
      ValidationMessage.minLength: (error) =>
          tr.form_array_measurement_survey_questions_minlength(
            (error as Map)['requiredLength'] as num,
          ),
    },
  );

  @override
  late final FormGroup form = FormGroup({
    'measurementId': measurementIdControl, // hidden
    'surveyTitle': surveyTitleControl,
    'surveyIntroText': surveyIntroTextControl,
    'surveyOutroText': surveyOutroTextControl,
    ...questionnaireControls,
    ...scheduleFormControls,
  });

  @override
  void setControlsFrom(MeasurementSurveyFormData data) {
    _setSurveyControlsFrom(data);
    setQuestionnaireControlsFrom(data.questionnaireFormData);
  }

  void _setSurveyControlsFrom(MeasurementSurveyFormData data) {
    _sourceSchedule = data.sourceSchedule;
    instanceIdControl.value = data.instanceId;
    measurementIdControl.value = data.measurementId;
    surveyTitleControl.value = data.title;
    surveyIntroTextControl.value = data.introText;
    surveyOutroTextControl.value = data.outroText;

    setScheduleControlsFrom(data);
  }

  @override
  MeasurementSurveyFormData buildFormData() {
    final data = MeasurementSurveyFormData(
      measurementId: measurementId, // required hidden
      instanceId: instanceId,
      title: surveyTitleControl.value,
      introText: surveyIntroTextControl.value,
      outroText: surveyOutroTextControl.value,
      questionnaireFormData: buildQuestionnaireFormData(),
      isTimeLocked: isTimeRestrictedControl.value!, // required
      timeLockStart: restrictedTimeStartControl.value?.toStudyUTimeOfDay(),
      timeLockEnd: restrictedTimeEndControl.value?.toStudyUTimeOfDay(),
      hasReminder: hasReminderControl.value!, // required
      reminderTime: reminderTimeControl.value?.toStudyUTimeOfDay(),
      sourceSchedule: _sourceSchedule,
    );
    return data;
  }

  MeasurementSurveyFormData buildDraftFormData() => buildFormData();

  @override
  QuestionFormViewModel provideQuestionFormViewModel(
    QuestionFormData? formData,
  ) {
    if (!isDraftAutosaveEnabled) {
      return super.provideQuestionFormViewModel(formData);
    }
    late final QuestionFormViewModel question;
    return question = QuestionFormViewModel(
      formData: formData,
      delegate: this,
      validationSet: validationSet,
      availableConditionQuestions: () =>
          availableConditionQuestionsFor(formData?.id ?? question.questionId),
      onDiscreteDraftChange: () => unawaited(flushDraft()),
    );
  }

  QuestionFormViewModel addDraftQuestion() {
    assert(isDraftAutosaveEnabled && !isReadonly);
    final question = provideQuestionFormViewModel(null);
    questionFormViewModels.add(question);
    unawaited(flushDraft());
    return question;
  }

  void reorderQuestion(int oldIndex, int newIndex) {
    if (isReadonly || oldIndex == newIndex) return;
    moveQuestion(oldIndex, newIndex);
    if (isDraftAutosaveEnabled) unawaited(flushDraft());
  }

  String get breadcrumbsTitle {
    final components = [
      study.title,
      formData?.title ?? MeasurementSurveyFormData.kDefaultTitle,
    ];
    return components.join(kPathSeparator);
  }

  @override
  Map<FormMode, String> get titles => {
    FormMode.create: breadcrumbsTitle,
    FormMode.readonly: breadcrumbsTitle,
    FormMode.edit: breadcrumbsTitle,
  };

  // - IListActionProvider

  @override
  List<ModelAction> availableActions(QuestionFormViewModel model) {
    final actions = questionFormViewModels.availableActions(
      model,
      onEdit: onSelectItem,
      onDuplicate: isDraftAutosaveEnabled ? _duplicateDraftQuestion : null,
      onDelete: isDraftAutosaveEnabled ? _deleteDraftQuestion : null,
      confirmationSubject: tr.dialog_subject_question,
      isReadOnly: isReadonly,
    );
    return withIcons(actions, modelActionIcons);
  }

  List<ModelAction> availablePopupActions(QuestionFormViewModel model) {
    return availableActions(model)
        .where((action) => action.type != ModelActionType.edit)
        .toList();
  }

  void _duplicateDraftQuestion(QuestionFormViewModel model) {
    final duplicate = provideQuestionFormViewModel(
      model.buildFormData().copy(),
    );
    questionFormViewModels.add(duplicate);
    unawaited(flushDraft());
  }

  void _deleteDraftQuestion(QuestionFormViewModel model) {
    questionFormViewModels.remove(model);
    model.dispose();
    unawaited(flushDraft());
  }

  List<ModelAction> availableInlineActions(QuestionFormViewModel model) {
    final actions = questionFormViewModels.availableInlineActions(
      model,
      confirmationSubject: tr.dialog_subject_question,
      isReadOnly: isReadonly,
    );
    return withIcons(actions, modelActionIcons);
  }

  @override
  void onSelectItem(QuestionFormViewModel item) {
    // TODO: open sidesheet programmatically
    print("select item");
  }

  @override
  void onNewItem() {
    // TODO: open sidesheet programmatically
    print("new item");
  }

  // TODO: get rid of this after refactoring sidesheet to route (inject from router)

  SurveyQuestionFormRouteArgs buildNewFormRouteArgs() {
    return SurveyQuestionFormRouteArgs(
      studyId: study.id,
      measurementId: measurementId,
      questionId: Config.newModelId,
    );
  }

  SurveyQuestionFormRouteArgs buildFormRouteArgs(QuestionFormViewModel model) {
    final args = SurveyQuestionFormRouteArgs(
      studyId: study.id,
      measurementId: measurementId,
      questionId: model.questionId,
    );
    return args;
  }

  // ManagedFormViewModel

  @override
  MeasurementSurveyFormViewModel createDuplicate() {
    return MeasurementSurveyFormViewModel(
      study: study,
      delegate: delegate,
      formData: formData?.copy(),
      validationSet: validationSet,
    );
  }
}
