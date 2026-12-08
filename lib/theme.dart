import 'package:flutter/material.dart';

const appName = 'BirevAy Music App';

const accent = Color(0xFF1DB954);
const background = Color(0xFF121212);
const surface = Color(0xFF1F1F1F);
const surfaceHigh = Color(0xFF2A2A2A);
const muted = Color(0xFFB3B3B3);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: accent,
    onPrimary: Colors.black,
    surface: background,
    onSurface: Colors.white,
    onSurfaceVariant: muted,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: surfaceHigh,
    surfaceContainerHighest: surfaceHigh,
    secondaryContainer: surfaceHigh,
    onSecondaryContainer: muted,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
          fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.black,
      indicatorColor: Colors.transparent,
    ),
    sliderTheme: const SliderThemeData(
      trackHeight: 4,
      activeTrackColor: Colors.white,
      inactiveTrackColor: Colors.white24,
      thumbColor: Colors.white,
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
    ),
  );
}
