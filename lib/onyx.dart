import 'package:flutter/material.dart';

abstract final class Onyx {
  static const canvas = Colors.black;
  static const surface = Color(0xff161617);
  static const input = Color(0xff232325);
  static const text = Color(0xfff4f4f4);
  static const muted = Color(0xff999ca0);
  static const lime = Color(0xffd4fc80);
  static const ice = Color(0xff91d5ff);
  static const met = Color(0xffbdee9d);
  static const missed = Color(0xffee9086);
  static const unknown = Color(0xff343436);
  static const gutter = 20.0;
  static const corner = BorderRadius.all(Radius.circular(20));

  static const deleteBackground = DecoratedBox(
    decoration: BoxDecoration(
      color: Color(0x55ee9086),
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
    child: Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: EdgeInsets.only(right: 10),
        child: Icon(Icons.delete_outline, color: missed, size: 20),
      ),
    ),
  );

  static ThemeData theme(Color accent) => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: canvas,
    colorScheme: ColorScheme.dark(
      primary: accent,
      onPrimary: canvas,
      surface: surface,
      onSurface: text,
    ),
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        letterSpacing: -1,
      ),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      bodySmall: TextStyle(color: muted, fontSize: 13),
    ),
    cardTheme: const CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: corner),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: input,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: const Color(0xff080808),
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected) ? accent : muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          color: states.contains(WidgetState.selected) ? accent : muted,
        ),
      ),
    ),
  );
}
