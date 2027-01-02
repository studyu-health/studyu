import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_material_design_icons/flutter_material_design_icons.dart';
import 'package:studyu_app/l10n/app_localizations.dart';

class const DebugInformationCard({
  super.key,
  required final String? information,
  final bool canCopy = false,
}) extends StatefulWidget {
  @override
  State<DebugInformationCard> createState() => _DebugInformationCardState();
}

class _DebugInformationCardState() extends State<DebugInformationCard> {
  String? _copyResult;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final report = widget.information;
    final canCopy = widget.canCopy;
    const textStyle = TextStyle(fontFamily: 'monospace', fontSize: 12);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(MdiIcons.informationOutline),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Debug Information',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (canCopy)
                  Flexible(
                    child: TextButton(
                      onPressed: report == null ? null : () => _copyAll(report),
                      child: Text(l10n.copy_all_information),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (report == null)
              const Center(child: CircularProgressIndicator())
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: canCopy
                    ? SelectableText(report, style: textStyle)
                    : Text(report, style: textStyle),
              ),
            if (_copyResult case final result?) ...[
              const SizedBox(height: 8),
              Semantics(liveRegion: true, child: Text(result)),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _copyAll(String report) async {
    final l10n = AppLocalizations.of(context)!;
    String message;
    try {
      // Clipboard.setData uses an optional channel and treats a missing
      // platform handler as success. Require a reply for the copy confirmation.
      const platform = SystemChannels.platform;
      await MethodChannel(
        platform.name,
        platform.codec,
      ).invokeMethod<void>('Clipboard.setData', {'text': report});
      message = l10n.all_information_copied;
    } catch (_) {
      message = l10n.copy_failed;
    }
    if (!mounted) return;
    setState(() => _copyResult = message);
  }
}
