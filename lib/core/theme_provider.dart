import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import 'constants.dart';

/// Contrôleur de thème dynamique isolé par Église et personnalisable par session.
/// Chaque utilisateur peut choisir ses couleurs et sa bannière personnelle
/// (enregistrées localement par session), tandis que le logo de l'Église
/// reste commun et modifiable uniquement par le pasteur.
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
  String? _sessionBannerUrl;
  String? _activeSessionKey;

  Color get primary => _primary;
  Color get accent => _accent;
  Color get background => _background;
  Color get buttonColor => _buttonColor;
  Color get menuColor => _menuColor;
  Color get iconColor => _iconColor;
  Color get activeColor => _activeColor;
  String? get logoUrl => _logoUrl;
  String get churchName => _churchName;
  String? get sessionBannerUrl => _sessionBannerUrl;

  String _prefKey(String sessionKey, String field) =>
      'session_theme_${sessionKey}_$field';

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

  Future<void> loadSessionTheme(String sessionKey) async {
    _activeSessionKey = sessionKey;
    final prefs = await SharedPreferences.getInstance();
    final savedPrimary = prefs.getString(_prefKey(sessionKey, 'primary'));
    final savedAccent = prefs.getString(_prefKey(sessionKey, 'accent'));
    final savedBg = prefs.getString(_prefKey(sessionKey, 'bg'));
    final savedBanner = prefs.getString(_prefKey(sessionKey, 'banner'));

    bool changed = false;
    if (savedPrimary != null && savedPrimary.isNotEmpty) {
      _primary = parseHexColor(savedPrimary, _primary);
      _buttonColor = _primary;
      _iconColor = _primary;
      changed = true;
    }
    if (savedAccent != null && savedAccent.isNotEmpty) {
      _accent = parseHexColor(savedAccent, _accent);
      _activeColor = _accent;
      changed = true;
    }
    if (savedBg != null && savedBg.isNotEmpty) {
      _background = parseHexColor(savedBg, _background);
      changed = true;
    }
    if (savedBanner != _sessionBannerUrl) {
      _sessionBannerUrl = (savedBanner != null && savedBanner.isNotEmpty)
          ? savedBanner
          : null;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  Future<void> saveSessionColors({
    required String sessionKey,
    required Color primary,
    required Color accent,
    required Color background,
  }) async {
    _activeSessionKey = sessionKey;
    _primary = primary;
    _accent = accent;
    _background = background;
    _buttonColor = primary;
    _iconColor = primary;
    _activeColor = accent;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey(sessionKey, 'primary'), colorToHex(primary));
    await prefs.setString(_prefKey(sessionKey, 'accent'), colorToHex(accent));
    await prefs.setString(_prefKey(sessionKey, 'bg'), colorToHex(background));
  }

  Future<void> saveSessionBanner({
    required String sessionKey,
    required String? bannerUrl,
  }) async {
    _activeSessionKey = sessionKey;
    _sessionBannerUrl =
        (bannerUrl != null && bannerUrl.trim().isNotEmpty) ? bannerUrl : null;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    if (_sessionBannerUrl == null) {
      await prefs.remove(_prefKey(sessionKey, 'banner'));
    } else {
      await prefs.setString(_prefKey(sessionKey, 'banner'), _sessionBannerUrl!);
    }
  }

  Future<void> clearSessionColors(
    String sessionKey,
    ChurchModel church,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKey(sessionKey, 'primary'));
    await prefs.remove(_prefKey(sessionKey, 'accent'));
    await prefs.remove(_prefKey(sessionKey, 'bg'));
    applyChurch(church);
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
    _sessionBannerUrl = null;
    _activeSessionKey = null;
    notifyListeners();
  }

  String? get activeSessionKey => _activeSessionKey;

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
