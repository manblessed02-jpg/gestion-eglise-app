import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

typedef JsonMap = Map<String, dynamic>;

/// Stockage local sur le téléphone pour conserver l'identité de l'Église,
/// le dernier code d'accès utilisé et une sauvegarde locale JSON.
class LocalCacheService {
  static const String _lastChurchKey = 'last_church_branding';
  static const String _lastAccessCodeKey = 'last_access_code';
  static const String _backupPrefix = 'church_backup_';
  static const String _backupDatePrefix = 'church_backup_date_';

  static Future<void> saveLastChurch(JsonMap churchMap) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastChurchKey, jsonEncode(churchMap));
  }

  static Future<JsonMap?> getLastChurch() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastChurchKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return JsonMap.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearLastChurch() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastChurchKey);
  }

  static Future<void> saveLastAccessCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastAccessCodeKey, code.trim().toUpperCase());
  }

  static Future<String?> getLastAccessCode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastAccessCodeKey);
  }

  static Future<void> saveLocalBackup(String churchId, JsonMap backup) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_backupPrefix$churchId', jsonEncode(backup));
    await prefs.setString('$_backupDatePrefix$churchId', DateTime.now().toIso8601String());
  }

  static Future<JsonMap?> getLocalBackup(String churchId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_backupPrefix$churchId');
    if (raw == null || raw.isEmpty) return null;
    try {
      return JsonMap.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<String?> getLastBackupDate(String churchId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('$_backupDatePrefix$churchId');
  }
}
