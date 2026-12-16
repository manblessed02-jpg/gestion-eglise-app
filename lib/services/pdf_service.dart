import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../core/constants.dart';
import '../models/models.dart';

/// Service de génération et partage natif de documents PDF personnalisés
/// aux couleurs et avec le logo de l'Église concernée.
class PdfService {
  static Future<pw.MemoryImage?> _loadLogo(String? logoUrl) async {
    if (logoUrl == null || logoUrl.isEmpty) return null;
    try {
      final res = await http.get(Uri.parse(logoUrl)).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        return pw.MemoryImage(res.bodyBytes);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static PdfColor _toPdfColor(String hex, PdfColor fallback) {
    final cleaned = hex.trim().replaceAll('#', '');
    if (cleaned.length == 6) {
      final value = int.tryParse(cleaned, radix: 16);
      if (value != null) {
        return PdfColor.fromInt(0xFF000000 | value);
      }
    }
    return fallback;
  }

  static Future<Uint8List> _buildBrandedDocument({
    required ChurchModel church,
    required String title,
    required String subtitle,
    required List<pw.Widget> content,
  }) async {
    final doc = pw.Document();
    final logo = await _loadLogo(church.logoUrl);
    final primary = _toPdfColor(church.primaryColor, PdfColors.teal700);
    final accent = _toPdfColor(church.accentColor, PdfColors.amber700);
    final today = DateFormat('dd/MM/yyyy HH:mm', 'fr_FR').format(DateTime.now());

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 12),
          margin: const pw.EdgeInsets.only(bottom: 14),
          decoration: pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: primary, width: 2)),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (logo != null)
                pw.Container(
                  width: 44,
                  height: 44,
                  margin: const pw.EdgeInsets.only(right: 12),
                  child: pw.Image(logo, fit: pw.BoxFit.contain),
                )
              else
                pw.Container(
                  width: 44,
                  height: 44,
                  margin: const pw.EdgeInsets.only(right: 12),
                  decoration: pw.BoxDecoration(
                    color: primary,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    church.initials,
                    style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 13),
                  ),
                ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(church.name, style: pw.TextStyle(color: primary, fontSize: 15, fontWeight: pw.FontWeight.bold)),
                    pw.Text(title, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    pw.Text(subtitle, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                  ],
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: pw.BoxDecoration(color: accent, borderRadius: pw.BorderRadius.circular(6)),
                child: pw.Text(church.code, style: pw.TextStyle(color: PdfColors.white, fontSize: 9, fontWeight: pw.FontWeight.bold)),
              ),
            ],
          ),
        ),
        footer: (ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            'Généré le $today — Page ${ctx.pageNumber}/${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        build: (ctx) => content,
      ),
    );

    return doc.save();
  }

  static Future<void> shareFinanceReport({
    required ChurchModel church,
    required List<FinancialTransactionModel> transactions,
  }) async {
    double income = 0;
    double expense = 0;
    for (final tx in transactions) {
      if (tx.txType == 'income') {
        income += tx.amount;
      } else {
        expense += tx.amount;
      }
    }
    final balance = income - expense;
    final fmt = NumberFormat('#,##0', 'fr_FR');

    final bytes = await _buildBrandedDocument(
      church: church,
      title: 'Bilan Financier',
      subtitle: 'Mode des dîmes : ${church.isAnonymousTithe ? "Anonyme" : "Nominatif"}',
      content: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            _kpiBox('Total Entrées', '${fmt.format(income)} XOF', PdfColors.green700),
            _kpiBox('Total Sorties', '${fmt.format(expense)} XOF', PdfColors.red700),
            _kpiBox('Solde Net', '${fmt.format(balance)} XOF', PdfColors.blueGrey800),
          ],
        ),
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          headers: ['Date', 'Type', 'Catégorie', 'Description', 'Montant (XOF)'],
          data: transactions.map((tx) {
            return [
              tx.txDate,
              tx.txType == 'income' ? 'Entrée' : 'Sortie',
              FinanceCategories.label(tx.category),
              tx.description ?? (tx.isAnonymousTithe ? 'Dîme anonyme' : '-'),
              '${tx.txType == 'income' ? '+' : '-'}${fmt.format(tx.amount)}',
            ];
          }).toList(),
        ),
      ],
    );

    await Printing.sharePdf(bytes: bytes, filename: 'bilan_financier_${church.code}.pdf');
  }

  static Future<void> shareMembersList({
    required ChurchModel church,
    required List<MembershipModel> members,
  }) async {
    final bytes = await _buildBrandedDocument(
      church: church,
      title: 'Répertoire des Membres',
      subtitle: 'Total affiché : ${members.length} personne(s)',
      content: [
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          headers: ['Matricule', 'Nom & Prénoms', 'Rôle', 'Téléphone', 'Quartier / Commune'],
          data: members.map((m) {
            final loc = [m.addressQuarter, m.commune].where((e) => (e ?? '').isNotEmpty).join(', ');
            return [
              m.memberCode,
              m.fullName,
              RoleCodes.label(m.roleCode),
              m.phone ?? '-',
              loc.isEmpty ? '-' : loc,
            ];
          }).toList(),
        ),
      ],
    );

    await Printing.sharePdf(bytes: bytes, filename: 'membres_${church.code}.pdf');
  }

  static Future<void> shareActivityReport({
    required ChurchModel church,
    required Map<String, dynamic> report,
  }) async {
    final bytes = await _buildBrandedDocument(
      church: church,
      title: 'Rapport d\'activité',
      subtitle: 'Date : ${report['report_date'] ?? '-'} • Statut : ${report['status'] ?? '-'}',
      content: [
        pw.Text('Objet : ${report['subject'] ?? '-'}', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Text('Lieu : ${report['location'] ?? '-'}', style: const pw.TextStyle(fontSize: 10)),
        pw.Text('Nombre de participants : ${report['participants_count'] ?? 0}', style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 12),
        pw.Text('Compte rendu', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text((report['summary'] ?? '').toString(), style: const pw.TextStyle(fontSize: 10)),
        if ((report['observations'] ?? '').toString().trim().isNotEmpty) ...[
          pw.SizedBox(height: 12),
          pw.Text('Observations', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text(report['observations'].toString(), style: const pw.TextStyle(fontSize: 10)),
        ],
      ],
    );

    await Printing.sharePdf(bytes: bytes, filename: 'rapport_${church.code}.pdf');
  }

  static Future<void> shareWorshipCountsReport({
    required ChurchModel church,
    required List<WorshipCountModel> counts,
  }) async {
    final bytes = await _buildBrandedDocument(
      church: church,
      title: 'Fréquentation des Cultes',
      subtitle: 'Comptage global indépendant du pointage nominatif',
      content: [
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          headers: ['Date', 'Culte', 'Hommes', 'Femmes', 'Enfants', 'Visiteurs', 'Total'],
          data: counts.map((c) {
            return [
              c.serviceDate,
              c.serviceTitle,
              c.menCount.toString(),
              c.womenCount.toString(),
              c.childrenCount.toString(),
              c.visitorsCount.toString(),
              c.total.toString(),
            ];
          }).toList(),
        ),
      ],
    );

    await Printing.sharePdf(bytes: bytes, filename: 'frequentation_cultes_${church.code}.pdf');
  }

  static pw.Widget _kpiBox(String label, String value, PdfColor color) {
    return pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.symmetric(horizontal: 4),
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: color, width: 1),
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
            pw.SizedBox(height: 4),
            pw.Text(value, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }
}
