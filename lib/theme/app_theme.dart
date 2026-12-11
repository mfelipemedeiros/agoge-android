import 'package:material_ui/material_ui.dart';

/// Tema escuro "glaciar": azul-noite, azul-gelo e verde-água (ADR-022).
/// As mesmas cores estão em `android/app/src/main/res/values/colors.xml`
/// (tela de bloqueio, widgets, fallback e fundo de inicialização).
class AppTheme {
  AppTheme._();

  // Base
  static const background = Color(0xFF0A0F14);
  static const surfaceLow = Color(0xFF0F161D);
  static const surface = Color(0xFF131B24);
  static const surfaceHigh = Color(0xFF1A2430);
  static const surfaceHighest = Color(0xFF222E3C);
  static const outline = Color(0xFF2A3747);
  static const textPrimary = Color(0xFFE3EAF2);
  static const textMuted = Color(0xFF8A9BAE);

  // Acentos
  /// Acento principal (azul-glaciar).
  static const accent = Color(0xFF7DB9E8);

  /// Acento secundário (verde-água).
  static const accentAlt = Color(0xFF5FC2B5);

  /// Destaque pontual (XP, conquistas).
  static const highlight = Color(0xFF9AD8F5);

  /// Alerta/prioridade (rosa frio, sem puxar para o laranja).
  static const danger = Color(0xFFE0707E);

  /// Igreja (lavanda).
  static const lavender = Color(0xFFB49AF0);

  /// Cor discreta de cada área (identidade visual do launcher).
  static Color areaColor(String key) => switch (key) {
        'treino' => const Color(0xFF8593F5),
        'trabalho' => const Color(0xFF5AA7DE),
        'estudos' => accentAlt,
        'igreja' => lavender,
        'hobby' => const Color(0xFFE8B07D),
        _ => accent,
      };

  static IconData areaIcon(String key) => switch (key) {
        'treino' => Icons.fitness_center,
        'trabalho' => Icons.work_outline,
        'estudos' => Icons.menu_book_outlined,
        'igreja' => Icons.church_outlined,
        'hobby' => Icons.palette_outlined,
        _ => Icons.circle_outlined,
      };

  /// Cor do bloco por tipo (foco, oração, treino, descanso, dormir).
  static Color blockColor(String kind, String areaKey) => switch (kind) {
        'dormir' => const Color(0xFF4A5A80),
        'descanso' => const Color(0xFF5E9C8F),
        _ => areaColor(areaKey),
      };

  static const _radius = 16.0;
  static const _onAccent = Color(0xFF06141F);

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
    ).copyWith(
      primary: accent,
      onPrimary: _onAccent,
      primaryContainer: const Color(0xFF16324A),
      onPrimaryContainer: const Color(0xFFCFE6FA),
      secondary: accentAlt,
      onSecondary: const Color(0xFF04201C),
      secondaryContainer: const Color(0xFF123A36),
      onSecondaryContainer: const Color(0xFFC6EFE8),
      tertiary: lavender,
      error: danger,
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textMuted,
      surfaceContainerLowest: background,
      surfaceContainerLow: surfaceLow,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHighest,
      outline: outline,
      outlineVariant: const Color(0xFF1F2A36),
      surfaceTint: Colors.transparent,
    );

    final base = Typography.material2021(platform: TargetPlatform.android).white;
    final text = base
        .copyWith(
          displaySmall: base.displaySmall?.copyWith(fontWeight: FontWeight.w300),
          headlineLarge: base.headlineLarge?.copyWith(fontWeight: FontWeight.w300),
          headlineMedium: base.headlineMedium?.copyWith(fontWeight: FontWeight.w300),
          headlineSmall: base.headlineSmall?.copyWith(fontWeight: FontWeight.w400),
          titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.1),
          titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.3),
        )
        .apply(bodyColor: textPrimary, displayColor: textPrimary);

    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(_radius));
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(_radius),
      borderSide: BorderSide.none,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      dividerTheme: const DividerThemeData(color: outline, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: text.titleMedium?.copyWith(fontSize: 18),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: outline, width: 0.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 50),
          padding: buttonPadding,
          shape: rounded,
          textStyle: text.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: surfaceHigh,
          foregroundColor: accent,
          elevation: 0,
          minimumSize: const Size(64, 50),
          padding: buttonPadding,
          shape: rounded,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: const BorderSide(color: outline),
          minimumSize: const Size(64, 50),
          padding: buttonPadding,
          shape: rounded,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: _onAccent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        hintStyle: const TextStyle(color: textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: accent, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceHigh,
        selectedColor: accent.withValues(alpha: 0.22),
        side: const BorderSide(color: outline),
        shape: const StadiumBorder(),
        labelStyle: text.labelLarge?.copyWith(color: textPrimary),
      ),
      listTileTheme: const ListTileThemeData(iconColor: textMuted),
      expansionTileTheme: const ExpansionTileThemeData(
        shape: RoundedRectangleBorder(side: BorderSide.none),
        collapsedShape: RoundedRectangleBorder(side: BorderSide.none),
        iconColor: accent,
        collapsedIconColor: textMuted,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? _onAccent : textMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent : surfaceHigh,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.transparent : outline,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: const BorderSide(color: textMuted, width: 1.5),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: surfaceHigh,
        circularTrackColor: surfaceHigh,
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: surfaceHighest,
        thumbColor: accent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: outline,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surfaceHighest,
        contentTextStyle: text.bodyMedium?.copyWith(color: textPrimary),
        actionTextColor: accent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accent.withValues(alpha: 0.18),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accent : textMuted),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => text.labelMedium?.copyWith(
            color: s.contains(WidgetState.selected) ? textPrimary : textMuted,
          ),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: textPrimary,
        unselectedLabelColor: textMuted,
        indicatorColor: accent,
        dividerColor: outline,
      ),
    );
  }
}
