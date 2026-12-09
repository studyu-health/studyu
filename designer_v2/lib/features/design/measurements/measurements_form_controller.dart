import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/constants.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/design/measurements/measurements_form_data.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_controller.dart';
import 'package:studyu_designer_v2/features/design/measurements/survey/survey_form_data.dart';
import 'package:studyu_designer_v2/features/design/study_form_validation.dart';
import 'package:studyu_designer_v2/features/forms/form_validation.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model_collection.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model_collection_actions.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/repositories/api_client.dart';
import 'package:studyu_designer_v2/routing/router_config.dart';
import 'package:studyu_designer_v2/routing/router_intent.dart';
import 'package:studyu_designer_v2/utils/extensions.dart';
import 'package:studyu_designer_v2/utils/model_action.dart';
import 'package:studyu_designer_v2/utils/riverpod.dart';

class MeasurementsFormViewModel({
  required final Study study,
  required final GoRouter router,
  final Future<Study> Function({
    required Study base,
    required Study edited,
    Object? source,
  })?
  saveDraftDesign,
  super.delegate,
  super.formData,
  super.autosave = true,
  super.validationSet = StudyFormValidationSet.draft,
}) extends FormViewModel<MeasurementsFormData>
    implements
        IFormViewModelDelegate<MeasurementSurveyFormViewModel>,
        IListActionProvider<MeasurementSurveyFormViewModel>,
        IProviderArgsResolver<
          MeasurementSurveyFormViewModel,
          MeasurementFormRouteArgs
        > {
  // - Form fields

  final FormArray measurementsArray = FormArray([]);
  late final surveyMeasurementFormViewModels =
      FormViewModelCollection<
        MeasurementSurveyFormViewModel,
        MeasurementSurveyFormData
      >([], measurementsArray);

  List<MeasurementSurveyFormViewModel> get measurementViewModels =>
      surveyMeasurementFormViewModels.formViewModels;

  Study _serverStudy = study;
  final _surveyBases = <String, Study>{};
  final failedSurveys = <MeasurementSurveyFormViewModel>{};
  final _failedListEdits = <Object, ({Study base, Study edited})>{};
  final _savingListEdits = <Object>{};
  bool _disposed = false;

  bool get hasPendingDraftEdits =>
      _savingListEdits.isNotEmpty ||
      _failedListEdits.isNotEmpty ||
      measurementViewModels.any(
        (survey) => survey.isDraftSaving || survey.isDraftDirty,
      );

  bool get hasFailedDraftEdits =>
      failedSurveys.isNotEmpty || _failedListEdits.isNotEmpty;

  MeasurementSurveyFormViewModel _survey([MeasurementSurveyFormData? data]) =>
      MeasurementSurveyFormViewModel(
        study: _serverStudy,
        formData: data,
        delegate: this,
        validationSet: validationSet,
        onDraftChanged: saveDraftDesign == null ? null : _saveSurveyDraft,
      );

  @override
  FormValidationConfigSet get sharedValidationConfig => {
    StudyFormValidationSet.draft: [],
    StudyFormValidationSet.publish: [measurementRequired],
    StudyFormValidationSet.test: [],
  };

  FormControlValidation get measurementRequired => FormControlValidation(
    control: measurementsArray,
    validators: [Validators.minLength(1)],
    validationMessages: {
      ValidationMessage.minLength: (error) =>
          tr.form_array_measurements_minlength(
            (error as Map)['requiredLength'] as num,
          ),
    },
  );

  @override
  late final FormGroup form = FormGroup({
    'surveyMeasurements': measurementsArray,
  });

  @override
  void read([MeasurementsFormData? formData]) {
    surveyMeasurementFormViewModels.read();
    super.read(formData);
  }

  @override
  void setControlsFrom(MeasurementsFormData data) {
    surveyMeasurementFormViewModels.reset(
      data.surveyMeasurements.map(_survey).toList(),
    );
  }

  void applyRemoteStudy(Study updated) {
    if (_disposed) return;
    _serverStudy = updated;
    final incoming = MeasurementsFormData.fromStudy(updated);
    if (saveDraftDesign == null) {
      if (!isDirty) formData = incoming;
      return;
    }

    final previous = {
      for (final survey in measurementViewModels) survey.measurementId: survey,
    };
    final next = <MeasurementSurveyFormViewModel>[];
    for (final data in incoming.surveyMeasurements) {
      final survey = previous.remove(data.id) ?? _survey(data);
      if (!survey.isDraftDirty && !survey.isDraftSaving) {
        survey.applyRemoteDraft(data);
        _surveyBases[data.id] = updated;
      }
      next.add(survey);
    }
    for (final survey in previous.values) {
      if (survey.isDraftDirty ||
          survey.isDraftSaving ||
          survey.formMode == FormMode.create) {
        next.add(survey);
      } else {
        _surveyBases.remove(survey.measurementId);
        survey.dispose();
      }
    }
    if (next.length != measurementViewModels.length ||
        Iterable<int>.generate(next.length).any(
          (index) => !identical(next[index], measurementViewModels[index]),
        )) {
      surveyMeasurementFormViewModels.reset(next);
    }
  }

  Future<void> _saveSurveyDraft(MeasurementSurveyFormViewModel survey) async {
    final task = survey.buildDraftFormData().toQuestionnaireTask();
    final base = _surveyBases[survey.measurementId] ?? _serverStudy;
    final edited = base.exactDuplicate();
    final index = edited.observations.indexWhere((item) => item.id == task.id);
    if (index < 0) {
      edited.observations.add(task);
    } else {
      edited.observations[index] = task;
    }
    try {
      await saveDraftDesign!(base: base, edited: edited, source: survey);
      failedSurveys.remove(survey);
    } on Object {
      failedSurveys.add(survey);
      rethrow;
    }
    if (_disposed) return;
    // The form still holds its own values until the current save completes.
    _surveyBases[survey.measurementId] = edited;
    Timer.run(() => applyRemoteStudy(_serverStudy));
  }

  Future<void> _changeSurveyList(
    void Function(List<Observation>) change,
  ) async {
    final base = _serverStudy;
    final edited = base.exactDuplicate();
    change(edited.observations);
    await _saveSurveyList(Object(), (base: base, edited: edited));
  }

  Future<void> _saveSurveyList(
    Object source,
    ({Study base, Study edited}) edit,
  ) async {
    if (!_savingListEdits.add(source)) return;
    try {
      await saveDraftDesign!(
        base: edit.base,
        edited: edit.edited,
        source: source,
      );
      _failedListEdits.remove(source);
    } on Object {
      _failedListEdits[source] = edit;
    } finally {
      _savingListEdits.remove(source);
    }
  }

  Future<void> retryFailedDraftEdits(Object? source) async {
    for (final entry in _failedListEdits.entries.toList()) {
      if (source == null || identical(source, entry.key)) {
        await _saveSurveyList(entry.key, entry.value);
      }
    }
    for (final survey in failedSurveys.toList()) {
      if (source == null || identical(source, survey)) {
        await survey.flushDraft();
      }
    }
  }

  Iterable<Object> discardFailedDraftEdits(Object? source) sync* {
    for (final key in _failedListEdits.keys.toList()) {
      if (!_savingListEdits.contains(key) &&
          (source == null || identical(source, key))) {
        _failedListEdits.remove(key);
        yield key;
      }
    }
    final current = {
      for (final data in MeasurementsFormData.fromStudy(
        _serverStudy,
      ).surveyMeasurements)
        data.id: data,
    };
    for (final survey in failedSurveys.toList()) {
      if (survey.isDraftSaving ||
          (source != null && !identical(source, survey))) {
        continue;
      }
      final latest = current[survey.measurementId];
      survey.discardDraft(latest);
      if (latest == null) {
        surveyMeasurementFormViewModels.remove(survey);
        _surveyBases.remove(survey.measurementId);
        final path =
            router.routerDelegate.currentConfiguration.uri.pathSegments;
        if (router.canPop() && path.lastOrNull == survey.measurementId) {
          router.pop();
        }
        survey.dispose();
      } else {
        _surveyBases[survey.measurementId] = _serverStudy;
      }
      failedSurveys.remove(survey);
      yield survey;
    }
  }

  void _duplicateSurvey(MeasurementSurveyFormViewModel survey) {
    final copy = survey.buildDraftFormData().copy().toQuestionnaireTask();
    unawaited(_changeSurveyList((surveys) => surveys.add(copy)));
  }

  void _removeSurvey(MeasurementSurveyFormViewModel survey) {
    unawaited(
      _changeSurveyList(
        (surveys) =>
            surveys.removeWhere((item) => item.id == survey.measurementId),
      ),
    );
  }

  void reorderSurvey(int from, int to) {
    final index = to > from ? to - 1 : to;
    if (saveDraftDesign != null) {
      final sourceId = measurementViewModels[from].measurementId;
      final targetId = measurementViewModels[index].measurementId;
      if (sourceId == targetId) return;
      unawaited(
        _changeSurveyList((surveys) {
          final source = surveys.indexWhere((item) => item.id == sourceId);
          final target = surveys.indexWhere((item) => item.id == targetId);
          if (source >= 0 && target >= 0) {
            surveys.insert(target, surveys.removeAt(source));
          }
        }),
      );
      return;
    }
    final survey = measurementViewModels.removeAt(from);
    measurementViewModels.insert(index, survey);
    final control = measurementsArray.removeAt(from);
    measurementsArray.insert(index, control);
    unawaited(save());
  }

  @override
  void dispose() {
    _disposed = true;
    for (final survey in measurementViewModels) {
      survey.dispose();
    }
    super.dispose();
  }

  @override
  MeasurementsFormData buildFormData() {
    return MeasurementsFormData(
      surveyMeasurements: surveyMeasurementFormViewModels.formData,
    );
  }

  @override
  // TODO: implement titles
  Map<FormMode, String> get titles => throw UnimplementedError();

  // - IListActionProvider

  @override
  List<ModelAction> availableActions(MeasurementSurveyFormViewModel model) {
    final actions = surveyMeasurementFormViewModels.availableActions(
      model,
      onEdit: onSelectItem,
      confirmationSubject: tr.dialog_subject_survey,
      isReadOnly: isReadonly,
    );
    return withIcons(actions, modelActionIcons);
  }

  List<ModelAction> availablePopupActions(
    MeasurementSurveyFormViewModel model,
  ) {
    if (saveDraftDesign != null) {
      return withIcons(
        surveyMeasurementFormViewModels
            .availableActions(
              model,
              onDuplicate: _duplicateSurvey,
              onDelete: _removeSurvey,
              confirmationSubject: tr.dialog_subject_survey,
              isReadOnly: isReadonly,
            )
            .where((action) => action.type != ModelActionType.edit)
            .toList(),
        modelActionIcons,
      );
    }
    final actions = surveyMeasurementFormViewModels.availablePopupActions(
      model,
      confirmationSubject: tr.dialog_subject_survey,
      isReadOnly: isReadonly,
    );
    return withIcons(actions, modelActionIcons);
  }

  List<ModelAction> availableInlineActions(
    MeasurementSurveyFormViewModel model,
  ) {
    final actions = surveyMeasurementFormViewModels.availableInlineActions(
      model,
      confirmationSubject: tr.dialog_subject_survey,
      isReadOnly: isReadonly,
    );
    return withIcons(actions, modelActionIcons);
  }

  @override
  void onSelectItem(MeasurementSurveyFormViewModel item) {
    final studyId = study.id;
    final measurementId = item.measurementId;
    router.dispatch(
      RoutingIntents.studyEditMeasurement(studyId, measurementId),
    );
  }

  @override
  void onNewItem() {
    final viewModel = provide(
      MeasurementFormRouteArgs(
        studyId: study.id,
        measurementId: Config.newModelId,
      ),
    );
    router.dispatch(
      RoutingIntents.studyEditMeasurement(study.id, viewModel.measurementId),
    );
  }

  // - IProviderArgsResolver

  @override
  MeasurementSurveyFormViewModel provide(MeasurementFormRouteArgs args) {
    if (args.measurementId.isNewId) {
      final existingDraft = surveyMeasurementFormViewModels.findWhere(
        (viewModel) => viewModel.formMode == FormMode.create,
      );
      if (existingDraft != null) return existingDraft;

      final viewModel = _survey();
      surveyMeasurementFormViewModels.add(viewModel);
      if (saveDraftDesign != null) {
        _surveyBases[viewModel.measurementId] = _serverStudy;
        unawaited(viewModel.flushDraft());
      }
      return viewModel;
    }

    final viewModel = surveyMeasurementFormViewModels.findWhere(
      (vm) => vm.measurementId == args.measurementId,
    );
    if (viewModel == null) {
      throw MeasurementNotFoundException(); // TODO handle 404 not found
    }
    return viewModel;
  }

  // - IFormViewModelDelegate

  @override
  void onCancel(
    MeasurementSurveyFormViewModel formViewModel,
    FormMode formMode,
  ) {
    if (formMode == FormMode.create) {
      surveyMeasurementFormViewModels.remove(formViewModel);
    }
  }

  @override
  Future onSave(
    MeasurementSurveyFormViewModel formViewModel,
    FormMode prevFormMode,
  ) async {
    final isNewMeasurement = prevFormMode == FormMode.create;

    if (prevFormMode == FormMode.create) {
      // Commit the managed viewmodel that was eagerly added in [provide]
      surveyMeasurementFormViewModels.commit(formViewModel);
    } else if (prevFormMode == FormMode.edit) {
      // nothing to do here
    }
    await super.save();

    if (isNewMeasurement) {
      router.dispatch(
        RoutingIntents.studyEditMeasurement(
          study.id,
          formViewModel.measurementId,
        ),
      );
    }
  }
}
