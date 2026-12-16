import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Cache local léger pour conserver l'identité visuelle de la dernière Église
/// et permettre un affichage dégradé propre en cas de perte réseau temporaire.
class LocalCacheService {
  static const String _lastChurchKey = 'last_church_branding';

  static Future<void> saveLastChurch(Map<String, dynamic> churchMap) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastChurchKey, jsonEncode(churchMap));
  }

  static Future<Map<String, dynamic>?> getLastChurch() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastChurchKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearLastChurch() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastChurchKey);
  }
}
