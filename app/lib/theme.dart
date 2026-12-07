import 'package:flutter/material.dart';

const primaryColor = Colors.blue;
const accentColor = Colors.orange;
// Blue 800 keeps text at 4.5:1 or more on white and tinted surfaces; Colors.blue gives 3.1:1.
final inviteActionColor = Colors.blue.shade800;

class ThemeConfig() {
  static SliderThemeData coloredSliderTheme(ThemeData theme) => SliderThemeData(
    activeTrackColor: Colors.white.withValues(alpha: 0.4),
    inactiveTrackColor: Colors.white.withValues(alpha: 0),
  );
}

ThemeData get theme => ThemeData(
  brightness: Brightness.light,
  primaryColor: primaryColor,
  colorScheme: ThemeData().colorScheme.copyWith(
    secondary: accentColor,
    primary: primaryColor,
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ButtonStyle(foregroundColor: WidgetStateProperty.all(Colors.white)),
  ),
  visualDensity: VisualDensity.adaptivePlatformDensity,
);
