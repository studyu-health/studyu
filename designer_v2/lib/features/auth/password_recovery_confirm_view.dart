import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/common_views/primary_button.dart';
import 'package:studyu_designer_v2/features/auth/auth_form_controller.dart';
import 'package:studyu_designer_v2/features/auth/auth_inline_prompt_action.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';
import 'package:studyu_designer_v2/routing/router.dart';
import 'package:studyu_designer_v2/routing/router_intent.dart';

class const PasswordRecoveryConfirmForm({
  required final String tokenHash,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const formKey = AuthFormKey.passwordRecovery;
    final state = ref.watch(authFormControllerProvider(formKey));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr.password_recover_confirm_description),
        const SizedBox(height: 24.0),
        SizedBox(
          width: double.infinity,
          child: PrimaryButton(
            icon: null,
            text: tr.dialog_continue,
            isLoading: state.isLoading,
            onPressedFuture: () => ref
                .read(authFormControllerProvider(formKey).notifier)
                .confirmPasswordRecovery(tokenHash),
            innerPadding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 10.0,
            ),
          ),
        ),
        const SizedBox(height: 24.0),
        const Divider(height: 1),
        const SizedBox(height: 12.0),
        AuthInlinePromptAction(
          promptText: tr.link_login_description2,
          actionText: tr.link_login,
          onPressed: () =>
              ref.read(routerProvider).dispatch(RoutingIntents.login),
        ),
      ],
    );
  }
}
