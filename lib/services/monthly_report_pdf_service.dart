import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

typedef StringMap = Map<String, String>;
typedef _JsonMap = Map<String, dynamic>;

class MonthlyDepartmentStat {
  final String name;
  final int membersCount;
  final int activitiesCount;
  final String note;

  const MonthlyDepartmentStat({
    required this.name,
    required this.membersCount,
    required this.activitiesCount,
    this.note = '',
  });
}

class MonthlyReportData {
  final String churchName;
  final String periodLabel;
  final int totalMembers;
  final int averageAttendance;
  final int newVisitors;
  final int conversions;
  final int announcementsCount;
  final int meetingsCount;
  final List<MonthlyDepartmentStat> departments;
  final String pastoralSummary;

  const MonthlyReportData({
    required this.churchName,
    required this.periodLabel,
    required this.totalMembers,
    required this.averageAttendance,
    required this.newVisitors,
    required this.conversions,
    required this.announcementsCount,
    required this.meetingsCount,
    required this.departments,
    this.pastoralSummary = '',
  });

  factory MonthlyReportData.fromMap(_JsonMap map) {
    final List<dynamic> rawDeps =
        (map['departments'] as List<dynamic>?) ?? <dynamic>[];
    final List<MonthlyDepartmentStat> parsedDeps = <MonthlyDepartmentStat>[];
    for (final dynamic item in rawDeps) {
      if (item is Map) {
        parsedDeps.add(
          MonthlyDepartmentStat(
            name: (item['name'] ?? '').toString(),
            membersCount: (item['membersCount'] as int?) ?? 0,
            activitiesCount: (item['activitiesCount'] as int?) ?? 0,
            note: (item['note'] ?? '').toString(),
          ),
        );
      }
    }

    return MonthlyReportData(
      churchName: (map['churchName'] ?? 'Église').toString(),
      periodLabel: (map['periodLabel'] ?? map['monthLabel'] ?? '').toString(),
      totalMembers: (map['totalMembers'] as int?) ?? 0,
      averageAttendance: (map['averageAttendance'] as int?) ?? 0,
      newVisitors: (map['newVisitors'] as int?) ?? 0,
      conversions: (map['conversions'] as int?) ?? 0,
      announcementsCount: (map['announcementsCount'] as int?) ?? 0,
      meetingsCount: (map['meetingsCount'] as int?) ?? 0,
      departments: parsedDeps,
      pastoralSummary: (map['pastoralSummary'] ?? '').toString(),
    );
  }
}

class MonthlyReportPdfService {
  static const PdfColor _primary = PdfColor.fromInt(0xFF134E36);
  static const PdfColor _gold = PdfColor.fromInt(0xFFC6A45A);
  static const PdfColor _softBg = PdfColor.fromInt(0xFFF4F6F5);

  /// Génère le PDF A4 pour la période choisie et ouvre le partage / impression Android.
  static Future<void> shareOrPrint(MonthlyReportData data) async {
    final Uint8List bytes = await buildPdfBytes(data);
    final String safePeriod = data.periodLabel
        .replaceAll(' ', '_')
        .replaceAll('/', '-')
        .replaceAll(':', '-');
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'Rapport_${safePeriod.isEmpty ? "Eglise" : safePeriod}.pdf',
    );
  }

  static Future<Uint8List> buildPdfBytes(MonthlyReportData data) async {
    final pw.Document doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (pw.Context ctx) => pw.Container(
          alignment: pw.Alignment.center,
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _gold, width: 0.8),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.Text(
                'Conçu par le Pasteur DOUKROU JEAN-VICTORIA',
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
              ),
              pw.Text(
                'Page ${ctx.pageNumber}/${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
              ),
            ],
          ),
        ),
        build: (pw.Context ctx) => <pw.Widget>[
          _buildHeader(data),
          pw.SizedBox(height: 16),
          _buildKpiGrid(data),
          pw.SizedBox(height: 18),
          pw.Text(
            'Synthèse des activités',
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: _primary,
            ),
          ),
          pw.SizedBox(height: 8),
          _buildDepartmentsTable(data.departments),
          if (data.pastoralSummary.trim().isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 18),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: _softBg,
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: _gold, width: 0.8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.Text(
                    'Note de synthèse',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: _primary,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    data.pastoralSummary.trim(),
                    style: const pw.TextStyle(fontSize: 10, lineSpacing: 2),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildHeader(MonthlyReportData data) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: _primary,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            'RAPPORT DE PÉRIODE',
            style: pw.TextStyle(
              color: _gold,
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            data.churchName,
            style: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 19,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            'Période : ${data.periodLabel}',
            style: const pw.TextStyle(color: PdfColors.white, fontSize: 11),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildKpiGrid(MonthlyReportData data) {
    final List<StringMap> items = <StringMap>[
      <String, String>{'label': 'Membres inscrits', 'val': '${data.totalMembers}'},
      <String, String>{'label': 'Présence moyenne', 'val': '${data.averageAttendance}'},
      <String, String>{'label': 'Nouveaux visiteurs', 'val': '${data.newVisitors}'},
      <String, String>{'label': 'Conversions', 'val': '${data.conversions}'},
      <String, String>{'label': 'Annonces', 'val': '${data.announcementsCount}'},
      <String, String>{'label': 'Comptes rendus', 'val': '${data.meetingsCount}'},
    ];

    return pw.Wrap(
      spacing: 8,
      runSpacing: 8,
      children: items.map((StringMap item) {
        return pw.Container(
          width: 170,
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: _softBg,
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: PdfColors.grey300, width: 0.6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Text(
                item['val'] ?? '0',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                item['label'] ?? '',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  static pw.Widget _buildDepartmentsTable(List<MonthlyDepartmentStat> deps) {
    if (deps.isEmpty) {
      return pw.Text(
        'Aucune donnée pour cette période.',
        style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
      );
    }

    final List<List<String>> rows = <List<String>>[];
    for (final MonthlyDepartmentStat d in deps) {
      rows.add(<String>[
        d.name,
        '${d.membersCount}',
        '${d.activitiesCount}',
        d.note.isEmpty ? '—' : d.note,
      ]);
    }

    return pw.TableHelper.fromTextArray(
      headers: <String>['Département / Responsabilité', 'Membres', 'Activités', 'Observation'],
      data: rows,
      headerStyle: pw.TextStyle(
        color: PdfColors.white,
        fontWeight: pw.FontWeight.bold,
        fontSize: 9.5,
      ),
      headerDecoration: const pw.BoxDecoration(color: _primary),
      cellStyle: const pw.TextStyle(fontSize: 9),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      rowDecoration: const pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        ),
      ),
      columnWidths: <int, pw.TableColumnWidth>{
        0: const pw.FlexColumnWidth(2.4),
        1: const pw.FlexColumnWidth(1.0),
        2: const pw.FlexColumnWidth(1.0),
        3: const pw.FlexColumnWidth(2.6),
      },
    );
  }
}
