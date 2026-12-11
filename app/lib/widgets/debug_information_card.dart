import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_material_design_icons/flutter_material_design_icons.dart';
import 'package:studyu_app/l10n/app_localizations.dart';

class const DebugInformationCard({
  super.key,
  required final String information,
  final bool isLoading = false,
  final bool canCopy = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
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
                      onPressed: isLoading ? null : () => _copyAll(context),
                      child: Text(l10n.copy_all_information),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (isLoading)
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
                    ? SelectableText(information, style: textStyle)
                    : Text(information, style: textStyle),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _copyAll(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: information));
      message = l10n.all_information_copied;
    } on PlatformException {
      message = 'Could not copy. Select the text to copy it manually.';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
