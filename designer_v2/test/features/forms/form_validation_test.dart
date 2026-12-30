import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_designer_v2/features/forms/form_validation.dart';

void main() {
  test('errors of array items are listed without their index', () {
    final survey = _requiredArray('Add a question');
    final interventions = _requiredArray('Add an intervention');
    final form = FormGroup({
      'interventions': interventions,
      'surveys': FormArray<Map<String, Object?>>([
        FormGroup({'title': FormControl<String>(value: 'Valid')}),
        FormGroup({'questions': survey}),
      ]),
    });

    expect(
      form.validationErrorSummary,
      '- Add an intervention\n- Add a question',
    );
  });

  test('an array lists its own error together with the item errors', () {
    final item = FormControl<String>(validators: [Validators.required])
      ..validationMessages = {ValidationMessage.required: (_) => 'Fill in'};
    final form = FormGroup({
      'options':
          FormArray<String>([item], validators: [Validators.minLength(2)])
            ..validationMessages = {
              ValidationMessage.minLength: (_) => 'Add two options',
            },
    });

    expect(form.validationErrorSummary, '- Add two options\n- Fill in');
  });

  test('an error without a registered message still shows its key', () {
    final form = FormGroup({
      'options': FormArray<String>([], validators: [Validators.minLength(1)]),
    });

    expect(form.validationErrorSummary, '- [minLength]');
  });
}

FormArray<String> _requiredArray(String message) =>
    FormArray<String>([], validators: [Validators.minLength(1)])
      ..validationMessages = {ValidationMessage.minLength: (_) => message};
