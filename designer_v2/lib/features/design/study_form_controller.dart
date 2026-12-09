import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/design/enrollment/consent_item_form_data.dart';
import 'package:studyu_designer_v2/features/design/enrollment/enrollment_form_controller.dart';
import 'package:studyu_designer_v2/features/design/enrollment/enrollment_form_data.dart';
import 'package:studyu_designer_v2/features/design/fitbit/fitbit_credentials_form_controller.dart';
import 'package:studyu_designer_v2/features/design/info/study_info_form_controller.dart';
import 'package:studyu_designer_v2/features/design/info/study_info_form_data.dart';
import 'package:studyu_designer_v2/features/design/interventions/interventions_form_controller.dart';
import 'package:studyu_designer_v2/features/design/interventions/interventions_form_data.dart';
import 'package:studyu_designer_v2/features/design/measurements/measurements_form_controller.dart';
import 'package:studyu_designer_v2/features/design/measurements/measurements_form_data.dart';
import 'package:studyu_designer_v2/features/design/reports/reports_form_controller.dart';
import 'package:studyu_designer_v2/features/design/reports/reports_form_data.dart';
import 'package:studyu_designer_v2/features/design/shared/questionnaire/questionnaire_form_data.dart';
import 'package:studyu_designer_v2/features/design/study_form_data.dart';
import 'package:studyu_designer_v2/features/design/study_form_validation.dart';
import 'package:studyu_designer_v2/features/forms/form_validation.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/repositories/auth_repository.dart';
import 'package:studyu_designer_v2/repositories/fitbit_credentials_repository.dart';
import 'package:studyu_designer_v2/repositories/study_repository.dart';
import 'package:studyu_designer_v2/routing/router.dart';

part 'study_form_controller.g.dart';

typedef SaveStudyDraft = Future<Study> Function({
  required Study base,
  required Study edited,
  Object? source,
});

class StudyFormViewModel({
  required final GoRouter router,
  required final IStudyRepository studyRepository,
  required final IAuthRepository authRepository,
  required final IFitbitCredentialsRepository fitbitCredentialsRepository,
  final SaveStudyDraft? saveDraftDesign,
  final void Function(Object source)? discardDraftDesignFailure,
  required super.formData, // Study
  super.validationSet = StudyFormValidationSet.draft,
}) extends FormViewModel<Study>
    implements IFormViewModelDelegate<FormViewModel> {
  this {
    if (isStudyReadonly) {
      read();
    }
  }

  /// On-write copy of the [Study] object managed by the view model
  Study? studyDirtyCopy;

  final _formBases = <FormViewModel, Study>{};
  final _pending = <FormViewModel, int>{};
  final _failed = <FormViewModel>{};
  Future<void> _pendingSaves = Future.value();
  Study? _screenerBase;
  bool _screenerFailed = false;
  bool _disposed = false;

  bool get hasPendingDesignEdits =>
      saveDraftDesign != null &&
      (_pending.isNotEmpty ||
          hasFailedDesignEdits ||
          _topLevelForms.any(_isSubformDirty) ||
          enrollmentFormViewModel.isScreenerDraftDirty ||
          enrollmentFormViewModel.isScreenerDraftSaving ||
          measurementsFormViewModel.hasPendingDraftEdits);

  bool get hasFailedDesignEdits =>
      _failed.isNotEmpty ||
      _screenerFailed ||
      measurementsFormViewModel.hasFailedDraftEdits;

  List<FormViewModel> get _topLevelForms => [
    studyInfoFormViewModel,
    enrollmentFormViewModel,
    interventionsFormViewModel,
    reportsFormViewModel,
  ];

  bool _hasPendingChild(FormViewModel child) =>
      child.formMode == FormMode.create || child.isDirty;

  bool _isSubformDirty(FormViewModel subform) {
    if (subform == enrollmentFormViewModel && saveDraftDesign != null) {
      return enrollmentFormViewModel.isEnrollmentMetadataDirty ||
          enrollmentFormViewModel
              .consentItemFormViewModels
              .retrievableViewModels
              .any(_hasPendingChild);
    }
    if (subform == interventionsFormViewModel) {
      return subform.isDirty ||
          interventionsFormViewModel
              .interventionsCollection
              .retrievableViewModels
              .any(
                (intervention) =>
                    _hasPendingChild(intervention) ||
                    intervention.tasksCollection.retrievableViewModels.any(
                      _hasPendingChild,
                    ),
              );
    }
    if (subform == reportsFormViewModel) {
      return subform.isDirty ||
          reportsFormViewModel.reportItemFormViewModels.retrievableViewModels
              .any(_hasPendingChild);
    }
    return subform.isDirty;
  }

  bool get isStudyReadonly =>
      formData?.isReadonly(authRepository.currentUser!) ?? false;

  late final StudyInfoFormViewModel studyInfoFormViewModel =
      StudyInfoFormViewModel(
        formData: StudyInfoFormData.fromStudy(formData!),
        delegate: this,
        study: formData!,
        validationSet: validationSet,
      );

  late final EnrollmentFormViewModel enrollmentFormViewModel =
      EnrollmentFormViewModel(
        formData: EnrollmentFormData.fromStudy(formData!),
        delegate: this,
        study: formData!,
        router: router,
        saveScreenerDraft: saveDraftDesign == null ? null : _saveScreenerDraft,
        validationSet: validationSet,
      );

  late final MeasurementsFormViewModel measurementsFormViewModel =
      MeasurementsFormViewModel(
        formData: MeasurementsFormData.fromStudy(formData!),
        delegate: this,
        study: formData!,
        router: router,
        saveDraftDesign: saveDraftDesign,
        validationSet: validationSet,
      );

  late final ReportsFormViewModel reportsFormViewModel = ReportsFormViewModel(
    formData: ReportsFormData.fromStudy(formData!),
    delegate: this,
    study: formData!,
    router: router,
    validationSet: validationSet,
  );

  late final InterventionsFormViewModel interventionsFormViewModel =
      InterventionsFormViewModel(
        formData: InterventionsFormData.fromStudy(formData!),
        delegate: this,
        study: formData!,
        router: router,
        validationSet: validationSet,
      );

  late final FitbitCredentialsFormViewModel fitbitCredentialsFormViewModel =
      FitbitCredentialsFormViewModel(
        study: formData!,
        validationSet: validationSet,
        fitbitCredentialsRepository: fitbitCredentialsRepository,
      );

  @override
  FormValidationConfigSet get sharedValidationConfig => {
    StudyFormValidationSet.draft: [], // defined in subforms
    StudyFormValidationSet.publish: [], // defined in subforms
    StudyFormValidationSet.test: [], // defined in subforms
  };

  @override
  late final FormGroup form = FormGroup({
    'info': studyInfoFormViewModel.form,
    'enrollment': enrollmentFormViewModel.form,
    'measurements': measurementsFormViewModel.form,
    'interventions': interventionsFormViewModel.form,
    'reports': reportsFormViewModel.form,
    'fitbit': fitbitCredentialsFormViewModel.form,
  });

  @override
  void read([Study? formData]) {
    // Put all subforms into readonly mode
    studyInfoFormViewModel.read();
    enrollmentFormViewModel.read();
    measurementsFormViewModel.read();
    interventionsFormViewModel.read();
    reportsFormViewModel.read();
    fitbitCredentialsFormViewModel.read();
    super.read(formData);
  }

  @override
  void setControlsFrom(Study data) {
    return; // subforms manage their own controls
  }

  @override
  Study buildFormData() {
    final studyCopy = (formData!).exactDuplicate();
    studyInfoFormViewModel.buildFormData().apply(studyCopy);
    enrollmentFormViewModel.buildFormData().apply(studyCopy);
    measurementsFormViewModel.buildFormData().apply(studyCopy);
    interventionsFormViewModel.buildFormData().apply(studyCopy);
    reportsFormViewModel.buildFormData().apply(studyCopy);
    return studyCopy;
  }

  @override
  Map<FormMode, String> get titles => throw UnimplementedError(); // unused

  @override
  void dispose() {
    _disposed = true;
    studyInfoFormViewModel.dispose();
    enrollmentFormViewModel.dispose();
    interventionsFormViewModel.dispose();
    measurementsFormViewModel.dispose();
    reportsFormViewModel.dispose();
    super.dispose();
  }

  @override
  void onCancel(FormViewModel formViewModel, FormMode prevFormMode) {
    return; // nothing to do
  }

  @override
  Future onSave(FormViewModel formViewModel, FormMode prevFormMode) async {
    assert(prevFormMode == FormMode.edit);
    if (saveDraftDesign != null) {
      await _saveSubformDraft(formViewModel);
      return;
    }
    await _applyAndSaveSubform(formViewModel.formData! as IStudyFormData);
  }

  Future<void> flushAutosave() async {
    if (saveDraftDesign == null ||
        _disposed ||
        authRepository.currentUser == null ||
        isStudyReadonly) {
      return;
    }
    for (final form in _topLevelForms) {
      if (form.autosave && form.isDirty && form.isValid) {
        await form.save();
      }
    }
    await _pendingSaves;
    await enrollmentFormViewModel.flushScreenerDraft();
  }

  Future<void> _saveSubformDraft(FormViewModel subform) {
    final data = subform.formData! as IStudyFormData;
    _formBases.putIfAbsent(subform, () => formData!);
    _pending.update(subform, (count) => count + 1, ifAbsent: () => 1);
    final save = _pendingSaves
        .then((_) async {
          if (_disposed) return;
          try {
            final base = _formBases[subform]!;
            final edited = base.exactDuplicate();
            if (data is EnrollmentFormData) {
              edited.participation = data.enrollmentType;
              edited.consent = [
                for (final item
                    in data.consentItemsFormData ??
                        const <ConsentItemFormData>[])
                  item.toConsentItem(),
              ];
            } else {
              data.apply(edited);
            }
            if (const DeepCollectionEquality().equals(
              base.toJson(),
              edited.toJson(),
            )) {
              _failed.remove(subform);
              discardDraftDesignFailure?.call(subform);
              return;
            }
            await saveDraftDesign!(base: base, edited: edited, source: subform);
            _formBases[subform] = edited;
            _failed.remove(subform);
          } on Object {
            _failed.add(subform);
            // The study controller shows the failure. Keep the form and its base.
          }
        })
        .whenComplete(() {
          final pending = _pending[subform]! - 1;
          if (pending == 0) {
            _pending.remove(subform);
            if (!_disposed) applyRemoteStudy(formData!);
          } else {
            _pending[subform] = pending;
          }
        });
    _pendingSaves = save;
    return save;
  }

  Future<void> _saveScreenerDraft({required QuestionnaireFormData data}) async {
    final base = _screenerBase ?? formData!;
    final edited = base.exactDuplicate();
    data.applyScreenerTo(edited);
    try {
      await saveDraftDesign!(
        base: base,
        edited: edited,
        source: enrollmentFormViewModel.screenerDraftSource,
      );
      _screenerFailed = false;
    } on Object {
      _screenerFailed = true;
      rethrow;
    }
    if (_disposed) return;
    _screenerBase = edited;
    Timer.run(() {
      if (!_disposed) applyRemoteStudy(formData!);
    });
  }

  Future<void> retryFailedDesignEdits({Object? source}) async {
    for (final form in _failed.toList()) {
      if (source == null || identical(source, form)) {
        await _saveSubformDraft(form);
      }
    }
    final enrollment = enrollmentFormViewModel;
    if (_screenerFailed &&
        (source == null || identical(source, enrollment.screenerDraftSource))) {
      await enrollment.flushScreenerDraft();
    }
    await measurementsFormViewModel.retryFailedDraftEdits(source);
  }

  void discardFailedDesignEdits({Object? source}) {
    final latest = formData!;
    final enrollment = enrollmentFormViewModel;
    final enrollmentData = EnrollmentFormData.fromStudy(latest);
    for (final form in _failed.toList()) {
      if (_pending.containsKey(form) ||
          (source != null && !identical(source, form))) {
        continue;
      }
      if (form == studyInfoFormViewModel) {
        studyInfoFormViewModel.formData = StudyInfoFormData.fromStudy(latest);
      } else if (form == enrollment) {
        enrollment.applyRemoteEnrollmentMetadata(enrollmentData);
      } else if (form == interventionsFormViewModel) {
        interventionsFormViewModel.formData = InterventionsFormData.fromStudy(
          latest,
        );
      } else if (form == reportsFormViewModel) {
        reportsFormViewModel.formData = ReportsFormData.fromStudy(latest);
      }
      _formBases[form] = latest;
      _failed.remove(form);
      discardDraftDesignFailure?.call(form);
    }
    if (_screenerFailed &&
        !enrollment.isScreenerDraftSaving &&
        (source == null || identical(source, enrollment.screenerDraftSource))) {
      enrollment.discardScreenerDraft(enrollmentData.questionnaireFormData);
      _screenerBase = latest;
      _screenerFailed = false;
      discardDraftDesignFailure?.call(enrollment.screenerDraftSource);
    }
    for (final discarded in measurementsFormViewModel.discardFailedDraftEdits(
      source,
    )) {
      discardDraftDesignFailure?.call(discarded);
    }
  }

  void applyRemoteStudy(Study updated) {
    if (_disposed) return;
    final previous = formData!;
    formData = updated;

    void refresh<T>(
      FormViewModel<T> child,
      T data,
      List<String> fields, {
      void Function(T)? apply,
    }) {
      final base = _formBases.putIfAbsent(child, () => previous);
      if (_isSubformDirty(child) ||
          _failed.contains(child) ||
          _pending.containsKey(child)) {
        return;
      }
      final before = base.toJson();
      final after = updated.toJson();
      if (fields.any(
        (key) =>
            !const DeepCollectionEquality().equals(before[key], after[key]),
      )) {
        if (apply == null) {
          child.formData = data;
        } else {
          apply(data);
        }
      }
      _formBases[child] = updated;
    }

    refresh(studyInfoFormViewModel, StudyInfoFormData.fromStudy(updated), [
      'title',
      'description',
      'contact',
      'icon_name',
    ]);
    final enrollment = EnrollmentFormData.fromStudy(updated);
    final enrollmentForm = enrollmentFormViewModel;
    if (saveDraftDesign == null) {
      refresh(enrollmentForm, enrollment, [
        'participation',
        'questionnaire',
        'eligibility_criteria',
        'consent',
      ]);
    } else {
      refresh(enrollmentForm, enrollment, [
        'participation',
        'consent',
      ], apply: enrollmentForm.applyRemoteEnrollmentMetadata);
      _screenerBase ??= previous;
      if (!enrollmentForm.isScreenerDraftDirty &&
          !enrollmentForm.isScreenerDraftSaving) {
        enrollmentForm.applyRemoteScreener(enrollment.questionnaireFormData);
        _screenerBase = updated;
      }
    }
    refresh(
      interventionsFormViewModel,
      InterventionsFormData.fromStudy(updated),
      ['interventions', 'schedule'],
    );
    refresh(reportsFormViewModel, ReportsFormData.fromStudy(updated), [
      'report_specification',
    ]);
    measurementsFormViewModel.applyRemoteStudy(updated);
  }

  Future _applyAndSaveSubform(IStudyFormData subformData) {
    studyDirtyCopy ??= formData!.exactDuplicate();
    subformData.apply(studyDirtyCopy!);
    // Flush the on-write study copy to the repository and clear it
    return studyRepository
        .save(studyDirtyCopy!)
        .then((study) => studyDirtyCopy = null);
  }
}

/// Provides the [FormViewModel] that is responsible for displaying and
/// editing the study design form.
///
/// Note: This is not safe to use in widgets (or other providers) that are built
/// before the [StudyController]'s [Study] is available (see also: [AsyncValue])
@riverpod
StudyFormViewModel studyFormViewModel(Ref ref, StudyID studyId) {
  final provider = studyControllerProvider(studyId);
  final canEdit = ref.watch(
    provider.select(
      (state) => state.studyValue?.canEditDraft(state.currentUser) ?? false,
    ),
  );
  final state = ref.read(provider);
  final viewModel = StudyFormViewModel(
    router: ref.watch(routerProvider),
    studyRepository: ref.watch(studyRepositoryProvider),
    authRepository: ref.watch(authRepositoryProvider),
    fitbitCredentialsRepository: ref.watch(
      fitbitCredentialsRepositoryProvider(studyId),
    ),
    formData: state.studyValueRequired,
    saveDraftDesign: canEdit
        ? ({required base, required edited, source}) => ref
              .read(provider.notifier)
              .saveDraftDesign(base: base, edited: edited, source: source)
        : null,
    discardDraftDesignFailure: (source) =>
        ref.read(provider.notifier).discardDraftDesignFailure(source),
  );
  ref.listen(provider.select((state) => state.studyValue), (previous, next) {
    if (next != null && !identical(previous, next)) {
      viewModel.applyRemoteStudy(next);
    }
  });
  ref.onDispose(viewModel.dispose);
  return viewModel;
}
