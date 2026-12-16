import 'package:flutter/material.dart';
import '../models/models.dart';
import 'constants.dart';

/// Contrôleur de thème dynamique isolé par Église.
/// Chaque Église applique automatiquement son logo, ses couleurs principales,
/// secondaires, boutons, menus, icônes, éléments actifs et arrière-plans.
class ChurchThemeController extends ChangeNotifier {
  static const Color defaultPrimary = Color(0xFF0F766E);
  static const Color defaultAccent = Color(0xFFF59E0B);
  static const Color defaultBackground = Color(0xFFF8FAFC);

  Color _primary = defaultPrimary;
  Color _accent = defaultAccent;
  Color _background = defaultBackground;
  Color _buttonColor = defaultPrimary;
  Color _menuColor = Colors.white;
  Color _iconColor = defaultPrimary;
  Color _activeColor = defaultAccent;
  String? _logoUrl;
  String _churchName = 'Gestion Église';

  Color get primary => _primary;
  Color get accent => _accent;
  Color get background => _background;
  Color get buttonColor => _buttonColor;
  Color get menuColor => _menuColor;
  Color get iconColor => _iconColor;
  Color get activeColor => _activeColor;
  String? get logoUrl => _logoUrl;
  String get churchName => _churchName;

  void applyChurch(ChurchModel church) {
    _primary = parseHexColor(church.primaryColor, defaultPrimary);
    _accent = parseHexColor(church.accentColor, defaultAccent);
    _background = parseHexColor(church.backgroundColor, defaultBackground);
    _buttonColor = parseHexColor(church.buttonColor, _primary);
    _menuColor = parseHexColor(church.menuColor, Colors.white);
    _iconColor = parseHexColor(church.iconColor, _primary);
    _activeColor = parseHexColor(church.activeColor, _accent);
    _logoUrl = church.logoUrl;
    _churchName = church.name;
    notifyListeners();
  }

  void applyPreview({
    required Color primary,
    required Color accent,
    required Color background,
    required Color buttonColor,
    required Color menuColor,
    required Color iconColor,
    required Color activeColor,
  }) {
    _primary = primary;
    _accent = accent;
    _background = background;
    _buttonColor = buttonColor;
    _menuColor = menuColor;
    _iconColor = iconColor;
    _activeColor = activeColor;
    notifyListeners();
  }

  void reset() {
    _primary = defaultPrimary;
    _accent = defaultAccent;
    _background = defaultBackground;
    _buttonColor = defaultPrimary;
    _menuColor = Colors.white;
    _iconColor = defaultPrimary;
    _activeColor = defaultAccent;
    _logoUrl = null;
    _churchName = 'Gestion Église';
    notifyListeners();
  }

  ThemeData buildTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _primary,
      primary: _primary,
      secondary: _accent,
      surface: _background,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: _background,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      iconTheme: IconThemeData(color: _iconColor),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: _menuColor,
        indicatorColor: _activeColor.withValues(alpha: 0.22),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: _primary);
          }
          return IconThemeData(color: Colors.grey.shade600);
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: _buttonColor,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: _primary,
          side: BorderSide(color: _primary),
          minimumSize: const Size.fromHeight(46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: _primary, width: 1.6),
        ),
      ),
    );
  }
}

/// Héritage simple du contrôleur de thème sans dépendance externe lourde.
class ChurchThemeScope extends InheritedNotifier<ChurchThemeController> {
  const ChurchThemeScope({
    super.key,
    required ChurchThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ChurchThemeController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ChurchThemeScope>();
    assert(scope != null, 'ChurchThemeScope introuvable dans l\'arbre de widgets.');
    return scope!.notifier!;
  }
}
