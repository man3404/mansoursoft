import 'package:flutter/material.dart';

/// ألوان MansourSoft الذهبية
class Gold {
  static const c50 = Color(0xFFFBF8F1);
  static const c100 = Color(0xFFF4EBD5);
  static const c200 = Color(0xFFE9D6A3);
  static const c300 = Color(0xFFDCBD6F);
  static const c400 = Color(0xFFCFA547);
  static const c500 = Color(0xFFB98B2C);
  static const c600 = Color(0xFF9A6F22);
  static const c700 = Color(0xFF7B561F);
  static const c800 = Color(0xFF5C411C);
  static const c900 = Color(0xFF3D2C15);
  static const background = Color(0xFFF6F4EF);
  static const foreground = Color(0xFF1C1917);
}

/// ألوان المعاني (أخضر للربح، أحمر للدين…)
class Tone {
  static const gold = Gold.c700;
  static const green = Color(0xFF059669);
  static const red = Color(0xFFDC2626);
  static const blue = Color(0xFF2563EB);
  static const amber = Color(0xFFD97706);
  static const violet = Color(0xFF7C3AED);
  static const cyan = Color(0xFF0891B2);
  static const stone = Color(0xFF57534E);
  static const muted = Color(0xFF78716C);
}

/// مقاييس التصميم الموحّدة
class Ui {
  static const font = 'Tajawal';

  // الأسطح
  static const surface = Colors.white;
  static const surfaceAlt = Color(0xFFFAF8F4);
  static const border = Color(0xFFEAE4D8);
  static const borderStrong = Color(0xFFDDD3C0);
  static const text = Color(0xFF1C1917);
  static const textSoft = Color(0xFF44403C);
  static const faint = Color(0xFFA8A29E);

  // الشريط الجانبي
  static const sidebar = Color(0xFF1E1912);
  static const sidebar2 = Color(0xFF2A2318);
  static const sidebarText = Color(0xFFD6CBB5);

  // الزوايا
  static const r8 = BorderRadius.all(Radius.circular(8));
  static const r10 = BorderRadius.all(Radius.circular(10));
  static const r12 = BorderRadius.all(Radius.circular(12));
  static const r16 = BorderRadius.all(Radius.circular(16));
  static const r20 = BorderRadius.all(Radius.circular(20));

  static const shadow = [
    BoxShadow(color: Color(0x0A1C1917), blurRadius: 16, offset: Offset(0, 4)),
    BoxShadow(color: Color(0x051C1917), blurRadius: 2, offset: Offset(0, 1)),
  ];
  static const shadowLg = [BoxShadow(color: Color(0x141C1917), blurRadius: 32, offset: Offset(0, 12))];

  static BoxDecoration card({Color color = surface, bool shadow = true}) => BoxDecoration(
    color: color,
    borderRadius: r16,
    border: Border.all(color: border),
    boxShadow: shadow ? Ui.shadow : null,
  );

  static const goldGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Gold.c400, Gold.c600],
  );

  /// أرقام بعرض ثابت (لا تتراقص الأعمدة)
  static const tabular = [FontFeature.tabularFigures()];
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Gold.c500,
    primary: Gold.c500,
    onPrimary: Colors.white,
    secondary: Gold.c700,
    surface: Ui.surface,
    onSurface: Ui.text,
    outline: Ui.borderStrong,
    outlineVariant: Ui.border,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: Ui.font);
  final text = base.textTheme.apply(bodyColor: Ui.text, displayColor: Ui.text, fontFamily: Ui.font);

  OutlineInputBorder ob(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: Ui.r10,
    borderSide: BorderSide(color: c, width: w),
  );

  return base.copyWith(
    scaffoldBackgroundColor: Gold.background,
    textTheme: text.copyWith(
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
      bodySmall: text.bodySmall?.copyWith(fontSize: 12.5, color: Tone.muted),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Ui.surface,
      foregroundColor: Ui.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: Ui.font, fontSize: 18, fontWeight: FontWeight.w800, color: Ui.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Ui.surfaceAlt,
      hoverColor: Gold.c50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: ob(Ui.border),
      enabledBorder: ob(Ui.border),
      disabledBorder: ob(Ui.border.withValues(alpha: 0.5)),
      focusedBorder: ob(Gold.c500, 1.6),
      errorBorder: ob(Tone.red),
      labelStyle: const TextStyle(color: Tone.muted, fontWeight: FontWeight.w500),
      floatingLabelStyle: const TextStyle(color: Gold.c700, fontWeight: FontWeight.w700),
      hintStyle: const TextStyle(color: Ui.faint),
      prefixIconColor: Tone.muted,
      suffixIconColor: Tone.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Gold.c500,
        foregroundColor: Colors.white,
        disabledBackgroundColor: Ui.border,
        minimumSize: const Size(64, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: Ui.r10),
        textStyle: const TextStyle(fontFamily: Ui.font, fontWeight: FontWeight.w700, fontSize: 14.5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Ui.textSoft,
        backgroundColor: Ui.surface,
        minimumSize: const Size(64, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        side: const BorderSide(color: Ui.borderStrong),
        shape: const RoundedRectangleBorder(borderRadius: Ui.r10),
        textStyle: const TextStyle(fontFamily: Ui.font, fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Gold.c700,
        textStyle: const TextStyle(fontFamily: Ui.font, fontWeight: FontWeight.w700),
        shape: const RoundedRectangleBorder(borderRadius: Ui.r8),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(shape: const RoundedRectangleBorder(borderRadius: Ui.r10)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Ui.surface,
      selectedColor: Gold.c100,
      side: const BorderSide(color: Ui.border),
      shape: const RoundedRectangleBorder(borderRadius: Ui.r10),
      labelStyle: const TextStyle(fontFamily: Ui.font, fontWeight: FontWeight.w600, color: Ui.textSoft),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      showCheckmark: false,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: Ui.surface,
        selectedBackgroundColor: Gold.c100,
        selectedForegroundColor: Gold.c900,
        foregroundColor: Ui.textSoft,
        side: const BorderSide(color: Ui.border),
        textStyle: const TextStyle(fontFamily: Ui.font, fontWeight: FontWeight.w700),
        minimumSize: const Size(0, 44),
      ),
    ),
    cardTheme: const CardThemeData(
      color: Ui.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: Ui.r16,
        side: BorderSide(color: Ui.border),
      ),
    ),
    dataTableTheme: DataTableThemeData(
      headingRowColor: const WidgetStatePropertyAll(Ui.surfaceAlt),
      headingTextStyle: const TextStyle(
        fontFamily: Ui.font,
        fontWeight: FontWeight.w700,
        color: Tone.stone,
        fontSize: 13,
      ),
      dataTextStyle: const TextStyle(fontFamily: Ui.font, fontSize: 14, color: Ui.text),
      dataRowMinHeight: 50,
      dataRowMaxHeight: 64,
      headingRowHeight: 46,
      horizontalMargin: 16,
      columnSpacing: 24,
      dividerThickness: 1,
      dataRowColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.hovered) ? Gold.c50 : null),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Ui.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: Ui.r20),
      titleTextStyle: TextStyle(fontFamily: Ui.font, fontSize: 18, fontWeight: FontWeight.w800, color: Ui.text),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: Ui.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: Ui.r12,
        side: BorderSide(color: Ui.border),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Ui.border, space: 1, thickness: 1),
    listTileTheme: const ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: Ui.r10)),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(color: Ui.sidebar, borderRadius: Ui.r8),
      textStyle: TextStyle(fontFamily: Ui.font, color: Colors.white, fontSize: 12.5),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: Ui.r12),
      elevation: 4,
    ),
    checkboxTheme: CheckboxThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5))),
    scrollbarTheme: const ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(Ui.borderStrong),
      radius: Radius.circular(8),
      thickness: WidgetStatePropertyAll(6),
    ),
  );
}
