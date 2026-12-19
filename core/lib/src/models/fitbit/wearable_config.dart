enum WearableIntegration() {
  googleHealth,
  local,
  choice,
}

enum WearableDevice() {
  fitbit,
  pixelWatch,
  appleWatch,
  garmin,
  samsung,
  otherWearable,
  phone,
}

class const WearableConfig({
  final WearableIntegration integration = WearableIntegration.choice,
  final Set<WearableDevice> devices = const {},
  final bool lockSource = true,
  final bool allowManual = false,
}) {
  // An empty set means all devices supported by the selected provider.
  static const googleDevices = {
    WearableDevice.fitbit,
    WearableDevice.pixelWatch,
  };
  static Set<WearableDevice> supported(WearableIntegration method) =>
      method == WearableIntegration.googleHealth
      ? googleDevices
      : WearableDevice.values.toSet();

  bool accepts(WearableIntegration provider, WearableDevice? device) {
    if (!offers(provider)) return false;
    if (device != null && !supported(provider).contains(device)) return false;
    return devices.isEmpty || devices.contains(device);
  }

  bool canLink(
    WearableIntegration? prior,
    WearableIntegration next, {
    required bool change,
  }) =>
      offers(next) &&
      (prior == null || prior == next && !change || !lockSource && change);

  bool offers(WearableIntegration provider) =>
      provider != WearableIntegration.choice &&
      (integration == WearableIntegration.choice || integration == provider) &&
      (devices.isEmpty || devices.any(supported(provider).contains));

  WearableConfig change({
    WearableIntegration? method,
    Set<WearableDevice>? selected,
    bool? lock,
    bool? manual,
  }) {
    final next = method ?? integration;
    final filtered = (selected ?? devices).intersection(supported(next));
    if ((selected ?? devices).isNotEmpty && filtered.isEmpty) {
      throw ArgumentError(
        'Select a compatible device before changing the integration.',
      );
    }
    return WearableConfig(
      integration: next,
      devices: Set.unmodifiable(filtered),
      lockSource: lock ?? lockSource,
      allowManual: manual ?? allowManual,
    );
  }

  factory fromJson(Map<String, dynamic> json) {
    final method = WearableIntegration.values.byName(
      json['integration'] as String,
    );
    final selected = (json['devices'] as List)
        .map((v) => WearableDevice.values.byName(v as String))
        .toSet();
    if (!supported(method).containsAll(selected)) {
      throw const FormatException('Incompatible wearable');
    }
    return WearableConfig(
      integration: method,
      devices: selected,
      lockSource: json['lockSource'] as bool,
      allowManual: json['allowManual'] as bool,
    );
  }
  Map<String, dynamic> toJson() => {
    'integration': integration.name,
    'devices': [for (final d in devices) d.name],
    'lockSource': lockSource,
    'allowManual': allowManual,
  };
}
