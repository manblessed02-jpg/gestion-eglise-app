import 'package:flutter/material.dart';

/// Codes de rôle officiels pour les matricules `[INITIALES]-[ROLE]-[NUMERO]`.
class RoleCodes {
  static const String pastor = '01';
  static const String secretary = '02';
  static const String leader = '03';
  static const String treasurer = '04';
  static const String member = '05';

  static String label(String code) {
    switch (code) {
      case pastor:
        return 'Pasteur';
      case secretary:
        return 'Secrétaire';
      case leader:
        return 'Responsable';
      case treasurer:
        return 'Trésorier';
      default:
        return 'Membre';
    }
  }
}

/// Types de sessions de responsabilité.
class ResponsibilityTypes {
  static const String secretaire = 'secretaire';
  static const String tresorier = 'tresorier';
  static const String departement = 'departement';
  static const String cellule = 'cellule';
  static const String ordreAccueil = 'ordre_accueil';
  static const String suiviNouveaux = 'suivi_nouveaux';

  static const List<Map<String, String>> all = [
    {'value': secretaire, 'label': 'Secrétaire'},
    {'value': tresorier, 'label': 'Trésorier'},
    {'value': departement, 'label': 'Responsable de département'},
    {'value': cellule, 'label': 'Responsable de cellule'},
    {'value': ordreAccueil, 'label': 'Ordre et Accueil'},
    {'value': suiviNouveaux, 'label': 'Responsable de suivi des nouveaux'},
  ];

  static String label(String type) {
    for (final item in all) {
      if (item['value'] == type.toLowerCase()) {
        return item['label']!;
      }
    }
    return type;
  }

  static IconData icon(String type) {
    switch (type.toLowerCase()) {
      case secretaire:
        return Icons.assignment_outlined;
      case tresorier:
        return Icons.account_balance_wallet_outlined;
      case departement:
        return Icons.groups_outlined;
      case cellule:
        return Icons.home_work_outlined;
      case ordreAccueil:
        return Icons.fact_check_outlined;
      case suiviNouveaux:
        return Icons.person_add_alt_1_outlined;
      default:
        return Icons.badge_outlined;
    }
  }
}

/// Catégories financières (Entrées & Sorties).
class FinanceCategories {
  static const List<Map<String, String>> income = [
    {'value': 'dimes', 'label': 'Dîmes'},
    {'value': 'offrandes', 'label': 'Offrandes'},
    {'value': 'actions_de_grace', 'label': 'Actions de grâce'},
    {'value': 'dons', 'label': 'Dons'},
    {'value': 'projets', 'label': 'Contributions aux projets'},
  ];

  static const List<Map<String, String>> expense = [
    {'value': 'charges', 'label': 'Charges'},
    {'value': 'materiel', 'label': 'Matériel'},
    {'value': 'social', 'label': 'Actions sociales'},
    {'value': 'evenements', 'label': 'Événements'},
    {'value': 'soutien_levites', 'label': 'Soutien aux lévites'},
    {'value': 'autres', 'label': 'Autres dépenses autorisées'},
  ];

  static String label(String value) {
    for (final item in [...income, ...expense]) {
      if (item['value'] == value) return item['label']!;
    }
    return value;
  }
}

/// Parseur hexadécimal robuste pour les couleurs personnalisées d'une Église.
Color parseHexColor(dynamic value, Color fallback) {
  if (value is! String) return fallback;
  final cleaned = value.trim().replaceAll('#', '');
  if (cleaned.length == 6) {
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    if (parsed != null) return Color(parsed);
  } else if (cleaned.length == 8) {
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed != null) return Color(parsed);
  }
  return fallback;
}

String colorToHex(Color color) {
  final r = ((color.r * 255.0).round() & 0xFF).toRadixString(16).padLeft(2, '0');
  final g = ((color.g * 255.0).round() & 0xFF).toRadixString(16).padLeft(2, '0');
  final b = ((color.b * 255.0).round() & 0xFF).toRadixString(16).padLeft(2, '0');
  return '#${r.toUpperCase()}${g.toUpperCase()}${b.toUpperCase()}';
}
