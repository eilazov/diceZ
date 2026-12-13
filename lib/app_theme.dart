import 'package:flutter/material.dart';

/// The app's Material 3 theme, seeded from indigo, for [brightness].
ThemeData appTheme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: Colors.indigo,
    brightness: brightness,
  ),
  useMaterial3: true,
);
