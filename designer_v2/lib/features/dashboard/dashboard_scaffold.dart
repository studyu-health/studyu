import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studyu_designer_v2/assets.dart';
import 'package:studyu_designer_v2/common_views/layout_two_column.dart';
import 'package:studyu_designer_v2/features/app_drawer.dart';
import 'package:studyu_designer_v2/features/email/email_status.dart';
import 'package:studyu_designer_v2/repositories/designer_email_repository.dart';

class const DashboardScaffold({
  required final Widget body,
  final Widget? overlay,
  final Widget? endDrawer,
  final Key? scaffoldKey,
  super.key,
}) extends ConsumerWidget {
  static const double compactWidthThreshold = 900;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.of(context).size;
    final isCompact = size.width < compactWidthThreshold;
    final inviteCount =
        ref.watch(currentDesignerInboxProvider)?.value?.invitations.length ?? 0;
    return Scaffold(
      key: scaffoldKey,
      appBar: isCompact
          ? AppBar(
              title: Image.asset(Assets.logoWide, height: 40),
              leading: inviteCount == 0
                  ? null
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        const DrawerButton(),
                        PositionedDirectional(
                          top: 10,
                          end: 9,
                          child: IgnorePointer(
                            child: InvitationBadge(
                              count: inviteCount,
                              dot: true,
                            ),
                          ),
                        ),
                      ],
                    ),
            )
          : null,
      drawer: isCompact ? const AppDrawer() : null,
      endDrawer: endDrawer,
      body: TwoColumnLayout(
        leftWidget: isCompact
            ? const SizedBox.shrink()
            : const AppDrawer(autoCloseDrawer: false),
        rightWidget: overlay == null
            ? body
            : Stack(
                fit: StackFit.expand,
                children: [
                  body,
                  Positioned.fill(child: overlay!),
                ],
              ),
        dividerWidget: null,
        scrollLeft: false,
        scrollRight: false,
        paddingLeft: null,
      ),
    );
  }
}
