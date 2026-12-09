import 'package:reactive_forms/reactive_forms.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/domain/study.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/features/study/study_controller.dart';
import 'package:studyu_designer_v2/utils/performance.dart';

part 'study_settings_form_controller.g.dart';

class StudySettingsFormViewModel({
  required final Future<Study> Function(Study) saveSettings,
  required Study initialStudy,
}) extends FormViewModel<Study> {
  this : super(formData: initialStudy) {
    // defer registering listeners so that controls can be initialized properly
    runAsync(keepControlsSynced);
  }

  static const defaultPublishedToRegistry = true;
  static const defaultPublishedToRegistryResults = false;

  final FormControl<bool> isPublishedToRegistryControl = FormControl(
    value: defaultPublishedToRegistry,
  );
  final FormControl<bool> isPublishedToRegistryResultsControl = FormControl(
    value: defaultPublishedToRegistryResults,
  );

  @override
  late final FormGroup form = FormGroup({
    'isPublishedToRegistry': isPublishedToRegistryControl,
    'isPublishedToRegistryResults': isPublishedToRegistryResultsControl,
  });

  @override
  void setControlsFrom(Study data) {
    isPublishedToRegistryControl.value = data.publishedToRegistry;
    isPublishedToRegistryResultsControl.value = data.publishedToRegistryResults;
  }

  @override
  Study buildFormData() {
    final study = formData!.exactDuplicate();

    study.registryPublished = isPublishedToRegistryControl.value!;
    study.resultSharing = (isPublishedToRegistryResultsControl.value!)
        ? ResultSharing.public
        : ResultSharing.private;

    return study;
  }

  void keepControlsSynced() {
    // sync controls so that results cannot be published without publishing
    // the study design itself
    isPublishedToRegistryControl.valueChanges.listen((value) {
      if (value == false) {
        isPublishedToRegistryResultsControl.value = false;
      }
    });
    isPublishedToRegistryResultsControl.valueChanges.listen((value) {
      if (value == true) {
        isPublishedToRegistryControl.value = true;
      }
    });
  }

  @override
  Future<void> save() async {
    formData = await saveSettings(buildFormData());
  }

  @override
  Map<FormMode, String> get titles => throw UnimplementedError(); // unused
}

/// Provides the [FormViewModel] responsible for managing the study settings.
///
/// Note: This is not safe to use in widgets (or other providers) that are built
/// before the [StudyController]'s [Study] is available (see also: [AsyncValue])
@riverpod
StudySettingsFormViewModel studySettingsFormViewModel(Ref ref, String studyId) {
  final provider = studyControllerProvider(studyId);
  final formViewModel = StudySettingsFormViewModel(
    saveSettings: ref.read(provider.notifier).saveSettings,
    initialStudy: ref.read(provider).studyValueRequired,
  );
  ref.listen(provider, (previous, next) {
    final currentStudy = next.studyValue;
    final previousStudy = previous?.studyValue;
    if (currentStudy != null &&
        !formViewModel.isDirty &&
        (previousStudy?.registryPublished != currentStudy.registryPublished ||
            previousStudy?.resultSharing != currentStudy.resultSharing)) {
      formViewModel.formData = currentStudy;
    }
  });
  ref.onDispose(formViewModel.dispose);
  return formViewModel;
}
