import 'package:flutter/material.dart';
import 'package:reactive_forms/reactive_forms.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_designer_v2/localization/app_translation.dart';

class const WearableOptions({
  required final FormControl<WearableConfig> control,
  required final bool readOnly,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(
    BuildContext context,
  ) => ReactiveValueListenableBuilder<WearableConfig>(
    formControl: control,
    builder: (context, field, child) {
      final config =
          field.value ??
          const WearableConfig(integration: WearableIntegration.googleHealth);
      final supported = WearableConfig.supported(config.integration);
      void update(WearableConfig next) {
        control.value = next;
        control.markAsDirty();
      }

      void reject() =>
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(tr.wearableInvalid)));
      final google = config.integration == WearableIntegration.googleHealth;
      return ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(tr.fitbit_question_title),
        childrenPadding: const EdgeInsets.only(bottom: 20),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.wearableHint),
          const SizedBox(height: 16),
          Text(tr.wearableIntegration),
          DropdownButton<WearableIntegration>(
            value: config.integration,
            isExpanded: true,
            items: [
              for (final method in WearableIntegration.values)
                DropdownMenuItem(
                  value: method,
                  child: Text(switch (method) {
                    WearableIntegration.googleHealth => 'Google Health API',
                    WearableIntegration.local =>
                      'Health Connect / Apple Health',
                    WearableIntegration.choice => tr.wearableChoice,
                  }),
                ),
            ],
            onChanged: readOnly
                ? null
                : (method) async {
                    if (method == null) return;
                    final kept = config.devices.intersection(
                      WearableConfig.supported(method),
                    );
                    if (config.devices.isNotEmpty && kept.isEmpty) {
                      // Keep the old selection until the researcher picks a compatible device.
                      final replacement = await showDialog<WearableDevice>(
                        context: context,
                        builder: (ctx) => SimpleDialog(
                          title: Text(tr.wearableInvalid),
                          children: [
                            for (final device in WearableConfig.supported(
                              method,
                            ))
                              SimpleDialogOption(
                                onPressed: () => Navigator.pop(ctx, device),
                                child: Text(
                                  device == WearableDevice.fitbit
                                      ? 'Fitbit'
                                      : 'Google Pixel Watch',
                                ),
                              ),
                          ],
                        ),
                      );
                      if (replacement != null && context.mounted) {
                        update(
                          config.change(
                            method: method,
                            selected: {replacement},
                          ),
                        );
                      }
                      return;
                    }
                    update(config.change(method: method));
                  },
          ),
          const SizedBox(height: 16),
          Text(
            tr.wearableDevices,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(tr.wearableAll),
                selected: config.devices.isEmpty,
                onSelected: readOnly
                    ? null
                    : (_) => update(config.change(selected: {})),
              ),
              for (final device in WearableDevice.values)
                FilterChip(
                  key: ValueKey(device),
                  label: Text(switch (device) {
                    WearableDevice.fitbit => 'Fitbit',
                    WearableDevice.pixelWatch => 'Google Pixel Watch',
                    WearableDevice.appleWatch => 'Apple Watch',
                    WearableDevice.garmin => 'Garmin',
                    WearableDevice.samsung => 'Samsung Galaxy Watch',
                    WearableDevice.otherWearable => tr.wearableOther,
                    WearableDevice.phone => tr.wearablePhone,
                  }),
                  selected: config.devices.contains(device),
                  onSelected: readOnly || !supported.contains(device)
                      ? null
                      : (chosen) {
                          final devices = {...config.devices};
                          if (chosen) {
                            devices.add(device);
                          } else {
                            devices.remove(device);
                          }
                          if (devices.isEmpty) {
                            reject();
                            return;
                          }
                          update(config.change(selected: devices));
                        },
                ),
            ],
          ),
          SwitchListTile(
            title: Text(tr.wearableLock),
            value: config.lockSource,
            onChanged: readOnly ? null : (v) => update(config.change(lock: v)),
          ),
          SwitchListTile(
            title: Text(tr.wearableManual),
            value: !google && config.allowManual,
            onChanged: readOnly || google
                ? null
                : (v) => update(config.change(manual: v)),
          ),
        ],
      );
    },
  );
}
