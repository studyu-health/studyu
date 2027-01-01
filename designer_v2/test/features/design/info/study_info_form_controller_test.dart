import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/common_views/icon_picker.dart';
import 'package:studyu_designer_v2/features/design/info/study_info_form_controller.dart';
import 'package:studyu_designer_v2/features/design/info/study_info_form_data.dart';
import 'package:studyu_designer_v2/features/design/study_form_validation.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/localization/app_localizations_en.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

void main() {
  setUpAll(() {
    AppTranslation.setForTesting(AppLocalizationsEn());
  });

  test('empty study icon initializes as no selected icon', () async {
    final study = _studyWithIcon('');
    final formViewModel = StudyInfoFormViewModel(
      study: study,
      autosave: false,
      formData: StudyInfoFormData.fromStudy(study),
    );
    await Future<void>.delayed(Duration.zero);

    expect(formViewModel.iconControl.value, isNull);
    expect(formViewModel.buildFormData().iconName, '');
  });

  test(
    'publish requires an icon after removal and accepts reselection',
    () async {
      final study = _studyWithIcon('heartOutline');
      final formViewModel = StudyInfoFormViewModel(
        study: study,
        autosave: false,
        validationSet: StudyFormValidationSet.publish,
        formData: StudyInfoFormData.fromStudy(study),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        formViewModel.iconControl.hasError(ValidationMessage.required),
        isFalse,
      );
      formViewModel.iconControl.value = null;
      expect(formViewModel.buildFormData().iconName, '');
      expect(
        formViewModel.iconControl.hasError(ValidationMessage.required),
        isTrue,
      );

      formViewModel.iconControl.value = IconPack.resolveIconByName(
        'heartOutline',
      );
      expect(
        formViewModel.iconControl.hasError(ValidationMessage.required),
        isFalse,
      );
      expect(formViewModel.buildFormData().iconName, 'heartOutline');
    },
  );

  test('unknown saved study icon name remains persisted', () async {
    final study = _studyWithIcon('legacyIcon');
    final formViewModel = StudyInfoFormViewModel(
      study: study,
      autosave: false,
      formData: StudyInfoFormData.fromStudy(study),
    );
    await Future<void>.delayed(Duration.zero);

    expect(formViewModel.iconControl.value?.name, 'legacyIcon');
    expect(formViewModel.buildFormData().iconName, 'legacyIcon');
  });

  group('with invalid contact details', () {
    StudyInfoFormViewModel invalidFormViewModel(
      StudyFormValidationSet validationSet, {
      _FakeDelegate? delegate,
    }) {
      final study = _studyWithIcon('');
      return StudyInfoFormViewModel(
          study: study,
          autosave: false,
          delegate: delegate,
          validationSet: validationSet,
          formData: StudyInfoFormData.fromStudy(study),
        )
        ..emailControl.value = 'not-an-email'
        ..websiteControl.value = 'not a website'
        ..phoneControl.value = 'not a phone number'
        ..descriptionControl.value = 'New description';
    }

    test('a draft saves all fields and keeps the errors', () async {
      final delegate = _FakeDelegate();
      final formViewModel = invalidFormViewModel(
        StudyFormValidationSet.draft,
        delegate: delegate,
      );

      await formViewModel.save();

      final saved = delegate.saved.single;
      expect(saved.description, 'New description');
      expect(saved.contactInfoFormData.email, 'not-an-email');
      expect(saved.contactInfoFormData.phone, 'not a phone number');
      expect(formViewModel.emailControl.hasErrors, isTrue);
      expect(formViewModel.websiteControl.hasErrors, isTrue);
      expect(formViewModel.phoneControl.hasErrors, isTrue);
      // Fields show their errors only when they are touched
      expect(formViewModel.emailControl.touched, isTrue);
      expect(formViewModel.websiteControl.touched, isTrue);
      expect(formViewModel.phoneControl.touched, isTrue);
    });

    test('a draft without a title is not saved', () async {
      final delegate = _FakeDelegate();
      final formViewModel = invalidFormViewModel(
        StudyFormValidationSet.draft,
        delegate: delegate,
      )..titleControl.value = '';

      await expectLater(
        formViewModel.save(),
        throwsA(isA<FormInvalidException>()),
      );
      expect(delegate.saved, isEmpty);
    });

    test('a study cannot be launched', () {
      final formViewModel = invalidFormViewModel(
        StudyFormValidationSet.publish,
      );

      expect(formViewModel.isValid, isFalse);
      expect(formViewModel.emailControl.hasError('email'), isTrue);
      expect(formViewModel.websiteControl.hasError('pattern'), isTrue);
      expect(formViewModel.phoneControl.hasError('pattern'), isTrue);
    });
  });

  test('an empty or valid phone number has no format error in a draft', () {
    final study = _studyWithIcon('');
    final formViewModel = StudyInfoFormViewModel(
      study: study,
      autosave: false,
      validationSet: StudyFormValidationSet.draft,
      formData: StudyInfoFormData.fromStudy(study),
    )..phoneControl.value = '1';
    expect(formViewModel.phoneControl.hasErrors, isTrue);

    formViewModel.phoneControl.value = '';
    expect(formViewModel.phoneControl.hasErrors, isFalse);

    formViewModel.phoneControl.value = 'not a phone number';
    expect(formViewModel.phoneControl.hasErrors, isTrue);

    formViewModel.phoneControl.value = '+49 (0)331 5509-0';
    expect(formViewModel.phoneControl.hasErrors, isFalse);
    expect(formViewModel.isValid, isTrue);
  });
}

class _FakeDelegate()
    implements IFormViewModelDelegate<StudyInfoFormViewModel> {
  final saved = <StudyInfoFormData>[];

  @override
  Future<void> onSave(
    StudyInfoFormViewModel formViewModel,
    FormMode prevFormMode,
  ) async => saved.add(formViewModel.formData!);

  @override
  void onCancel(StudyInfoFormViewModel formViewModel, FormMode prevFormMode) {}
}

Study _studyWithIcon(String iconName) {
  return Study.withId('test-user')
    ..title = 'Study'
    ..iconName = iconName;
}
