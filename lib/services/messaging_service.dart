import 'package:url_launcher/url_launcher.dart';

/// Service de communication zéro coût via liens profonds WhatsApp (`wa.me`) et SMS (`sms:`).
/// Aucun abonnement ni passerelle SMS payante requis.
class MessagingService {
  /// Nettoie un numéro de téléphone pour WhatsApp (chiffres uniquement).
  static String cleanPhoneForWhatsApp(String rawPhone, {String defaultCountryCode = '225'}) {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('00')) return digits.substring(2);
    if (digits.length == 10 && digits.startsWith('0')) {
      return '$defaultCountryCode$digits';
    }
    if (digits.length == 8) {
      return '$defaultCountryCode$digits';
    }
    return digits;
  }

  static Uri buildWhatsAppUri(String phone, String message) {
    final clean = cleanPhoneForWhatsApp(phone);
    final encoded = Uri.encodeComponent(message);
    return Uri.parse('https://wa.me/$clean?text=$encoded');
  }

  static Uri buildSmsUri(String phone, String message) {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    return Uri(
      scheme: 'sms',
      path: clean,
      queryParameters: {'body': message},
    );
  }

  static Future<bool> openWhatsApp(String phone, String message) async {
    if (cleanPhoneForWhatsApp(phone).isEmpty) return false;
    final uri = buildWhatsAppUri(phone, message);
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<bool> openSms(String phone, String message) async {
    if (phone.trim().isEmpty) return false;
    final uri = buildSmsUri(phone, message);
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
