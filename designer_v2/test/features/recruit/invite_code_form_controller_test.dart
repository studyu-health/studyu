import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/features/forms/form_view_model.dart';
import 'package:studyu_designer_v2/features/recruit/invite_code_form_controller.dart';
import 'package:studyu_designer_v2/features/recruit/invite_code_form_repository.dart';
import 'package:studyu_designer_v2/repositories/model_repository.dart';

class _FakeInviteCodeRepository({Set<String>? usedCodes})
    implements InviteCodeFormRepository {
  final Set<String> _usedCodes = usedCodes ?? <String>{};
  final List<String> lookedUpCodes = <String>[];
  final List<bool> editModes = <bool>[];
  final List<StudyInvite> savedInvites = <StudyInvite>[];
  final List<String> deletedCodes = <String>[];

  @override
  Future<bool> isCodeAlreadyUsed(String code) async {
    lookedUpCodes.add(code);
    return _usedCodes.contains(code);
  }

  @override
  Future<WrappedModel<StudyInvite>?> save(
    StudyInvite invite, {
    bool runOptimistically = true,
    bool editExisting = false,
  }) async {
    editModes.add(editExisting);
    savedInvites.add(invite);
    return WrappedModel(invite);
  }

  @override
  Future<void> delete(
    String inviteCode, {
    bool runOptimistically = true,
  }) async {
    deletedCodes.add(inviteCode);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('InviteCodeFormViewModel', () {
    late Study study;
    late _FakeInviteCodeRepository inviteCodeRepository;

    setUp(() {
      study = Study('study-id', 'owner-id');
      inviteCodeRepository = _FakeInviteCodeRepository();
    });

    Future<void> validateCodeControl(InviteCodeFormViewModel controller) async {
      controller.codeControl.markAsTouched();
      controller.codeControl.updateValueAndValidity();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    test(
      'keeps the existing invite code valid when opening an invite',
      () async {
        final existingInvite = StudyInvite('existing-code', study.id);

        final controller = InviteCodeFormViewModel(
          study: study,
          inviteCodeRepository: inviteCodeRepository,
          formData: existingInvite,
        )..read(existingInvite);

        await validateCodeControl(controller);

        expect(
          controller.codeControl.hasError(ValidationMessage.required),
          isFalse,
        );
        expect(
          controller.codeControl.hasError('inviteCodeAlreadyUsed'),
          isFalse,
        );
        expect(inviteCodeRepository.lookedUpCodes, isEmpty);
      },
    );

    test('still rejects a different existing invite code', () async {
      final existingInvite = StudyInvite('existing-code', study.id);
      inviteCodeRepository = _FakeInviteCodeRepository(
        usedCodes: {'another-code'},
      );

      final controller = InviteCodeFormViewModel(
        study: study,
        inviteCodeRepository: inviteCodeRepository,
        formData: existingInvite,
      )..read(existingInvite);

      controller.codeControl.value = 'another-code';
      await validateCodeControl(controller);

      expect(controller.codeControl.hasError('inviteCodeAlreadyUsed'), isTrue);
      expect(inviteCodeRepository.lookedUpCodes, contains('another-code'));
    });

    test('disables invite code editing for existing invites', () {
      final existingInvite = StudyInvite('existing-code', study.id);

      final controller = InviteCodeFormViewModel(
        study: study,
        inviteCodeRepository: inviteCodeRepository,
        formData: existingInvite,
      );

      controller.formData = existingInvite;
      controller.formMode = FormMode.edit;
      controller.syncCodeControlEnabledState();

      expect(controller.codeControl.enabled, isFalse);
    });

    test('saves intervention order with a new invite', () async {
      final controller = InviteCodeFormViewModel(
        study: study,
        inviteCodeRepository: inviteCodeRepository,
      );
      controller.codeControl.value = 'custom-code';
      controller.isPreconfiguredScheduleControl.value = true;
      controller.interventionAControl.value = 'A';
      controller.interventionBControl.value = 'B';

      final saved = await controller.save();

      expect(saved.preselectedInterventionIds, ['A', 'B']);
      expect(inviteCodeRepository.editModes, [false]);
    });

    test('preserves existing code when saving an edited invite', () async {
      final existingInvite = StudyInvite('existing-code', study.id);

      final controller = InviteCodeFormViewModel(
        study: study,
        inviteCodeRepository: inviteCodeRepository,
        formData: existingInvite,
      );

      controller.formData = existingInvite;
      controller.formMode = FormMode.edit;
      controller.syncCodeControlEnabledState();
      controller.codeControl.value = 'renamed-code';

      final savedInvite = await controller.save();

      expect(savedInvite.code, existingInvite.code);
      expect(inviteCodeRepository.editModes, [true]);
      expect(
        inviteCodeRepository.savedInvites.single.code,
        existingInvite.code,
      );
      expect(inviteCodeRepository.deletedCodes, isEmpty);
    });
  });
}
