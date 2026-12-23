import 'package:flutter/material.dart';
import '../services/monthly_report_pdf_service.dart';

typedef StringMap = Map<String, String>;
typedef _JsonMap = Map<String, dynamic>;

class MonthlyReportScreen extends StatefulWidget {
  final String churchName;
  final int initialTotalMembers;
  final int initialAverageAttendance;
  final int initialNewVisitors;
  final int initialConversions;
  final int initialAnnouncementsCount;
  final int initialMeetingsCount;
  final List<String> departmentNames;

  const MonthlyReportScreen({
    super.key,
    required this.churchName,
    this.initialTotalMembers = 0,
    this.initialAverageAttendance = 0,
    this.initialNewVisitors = 0,
    this.initialConversions = 0,
    this.initialAnnouncementsCount = 0,
    this.initialMeetingsCount = 0,
    this.departmentNames = const <String>[
      'Évangélisation',
      'Intercession',
      'Louange & Adoration',
      'Jeunesse',
      'Femmes',
      'Hommes',
      'École du dimanche',
      'Accueil & Protocole',
      'Diaconat',
      'Médias & Technique',
      'Chorales',
      'Cellules de maison',
    ],
  });

  @override
  State<MonthlyReportScreen> createState() => _MonthlyReportScreenState();
}

class _DepartmentFormControllers {
  final String name;
  final TextEditingController membersCtrl;
  final TextEditingController activitiesCtrl;
  final TextEditingController noteCtrl;

  _DepartmentFormControllers({
    required this.name,
  })  : membersCtrl = TextEditingController(text: '0'),
        activitiesCtrl = TextEditingController(text: '0'),
        noteCtrl = TextEditingController();

  MonthlyDepartmentStat toStat() {
    return MonthlyDepartmentStat(
      name: name,
      membersCount: int.tryParse(membersCtrl.text.trim()) ?? 0,
      activitiesCount: int.tryParse(activitiesCtrl.text.trim()) ?? 0,
      note: noteCtrl.text.trim(),
    );
  }

  void dispose() {
    membersCtrl.dispose();
    activitiesCtrl.dispose();
    noteCtrl.dispose();
  }
}

class _MonthlyReportScreenState extends State<MonthlyReportScreen> {
  static const Color _primary = Color(0xFF134E36);
  static const Color _gold = Color(0xFFC6A45A);
  static const Color _bg = Color(0xFFF4F6F5);

  static const List<String> _months = <String>[
    'Janvier',
    'Février',
    'Mars',
    'Avril',
    'Mai',
    'Juin',
    'Juillet',
    'Août',
    'Septembre',
    'Octobre',
    'Novembre',
    'Décembre',
  ];

  late String _selectedMonth;
  late TextEditingController _yearCtrl;
  late TextEditingController _churchNameCtrl;
  late TextEditingController _totalMembersCtrl;
  late TextEditingController _avgAttendanceCtrl;
  late TextEditingController _newVisitorsCtrl;
  late TextEditingController _conversionsCtrl;
  late TextEditingController _announcementsCtrl;
  late TextEditingController _meetingsCtrl;
  late TextEditingController _summaryCtrl;
  late List<_DepartmentFormControllers> _deptCtrls;

  bool _generating = false;

  @override
  void initState() {
    super.initState();
    final DateTime now = DateTime.now();
    _selectedMonth = _months[now.month - 1];
    _yearCtrl = TextEditingController(text: '${now.year}');
    _churchNameCtrl = TextEditingController(text: widget.churchName);
    _totalMembersCtrl =
        TextEditingController(text: '${widget.initialTotalMembers}');
    _avgAttendanceCtrl =
        TextEditingController(text: '${widget.initialAverageAttendance}');
    _newVisitorsCtrl =
        TextEditingController(text: '${widget.initialNewVisitors}');
    _conversionsCtrl =
        TextEditingController(text: '${widget.initialConversions}');
    _announcementsCtrl =
        TextEditingController(text: '${widget.initialAnnouncementsCount}');
    _meetingsCtrl =
        TextEditingController(text: '${widget.initialMeetingsCount}');
    _summaryCtrl = TextEditingController();

    _deptCtrls = <_DepartmentFormControllers>[];
    for (final String name in widget.departmentNames) {
      _deptCtrls.add(_DepartmentFormControllers(name: name));
    }
  }

  @override
  void dispose() {
    _yearCtrl.dispose();
    _churchNameCtrl.dispose();
    _totalMembersCtrl.dispose();
    _avgAttendanceCtrl.dispose();
    _newVisitorsCtrl.dispose();
    _conversionsCtrl.dispose();
    _announcementsCtrl.dispose();
    _meetingsCtrl.dispose();
    _summaryCtrl.dispose();
    for (final _DepartmentFormControllers d in _deptCtrls) {
      d.dispose();
    }
    super.dispose();
  }

  int _parseInt(TextEditingController c) {
    return int.tryParse(c.text.trim()) ?? 0;
  }

  Future<void> _generatePdf() async {
    if (_generating) return;
    setState(() => _generating = true);

    try {
      final List<MonthlyDepartmentStat> stats = <MonthlyDepartmentStat>[];
      for (final _DepartmentFormControllers d in _deptCtrls) {
        stats.add(d.toStat());
      }

      final String yearText = _yearCtrl.text.trim();
      final String monthLabel =
          yearText.isEmpty ? _selectedMonth : '$_selectedMonth $yearText';

      final _JsonMap rawData = <String, dynamic>{
        'churchName': _churchNameCtrl.text.trim().isEmpty
            ? 'Église'
            : _churchNameCtrl.text.trim(),
        'monthLabel': monthLabel,
        'totalMembers': _parseInt(_totalMembersCtrl),
        'averageAttendance': _parseInt(_avgAttendanceCtrl),
        'newVisitors': _parseInt(_newVisitorsCtrl),
        'conversions': _parseInt(_conversionsCtrl),
        'announcementsCount': _parseInt(_announcementsCtrl),
        'meetingsCount': _parseInt(_meetingsCtrl),
        'pastoralSummary': _summaryCtrl.text.trim(),
      };

      final MonthlyReportData reportData = MonthlyReportData(
        churchName: (rawData['churchName'] ?? 'Église').toString(),
        monthLabel: (rawData['monthLabel'] ?? '').toString(),
        totalMembers: (rawData['totalMembers'] as int?) ?? 0,
        averageAttendance: (rawData['averageAttendance'] as int?) ?? 0,
        newVisitors: (rawData['newVisitors'] as int?) ?? 0,
        conversions: (rawData['conversions'] as int?) ?? 0,
        announcementsCount: (rawData['announcementsCount'] as int?) ?? 0,
        meetingsCount: (rawData['meetingsCount'] as int?) ?? 0,
        departments: stats,
        pastoralSummary: (rawData['pastoralSummary'] ?? '').toString(),
      );

      await MonthlyReportPdfService.shareOrPrint(reportData);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible de générer le PDF. Vérifiez vos données.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Widget _numberField(String label, TextEditingController controller) {
    return Expanded(
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text('Rapport mensuel pastoral'),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'Période et identification',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _churchNameCtrl,
                        decoration: InputDecoration(
                          labelText: 'Nom de l’église',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              value: _selectedMonth,
                              decoration: InputDecoration(
                                labelText: 'Mois',
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: _months.map((String m) {
                                return DropdownMenuItem<String>(
                                  value: m,
                                  child: Text(m),
                                );
                              }).toList(),
                              onChanged: (String? v) {
                                if (v != null) {
                                  setState(() => _selectedMonth = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          _numberField('Année', _yearCtrl),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'Chiffres clés du mois',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          _numberField('Membres', _totalMembersCtrl),
                          const SizedBox(width: 10),
                          _numberField('Présence moy.', _avgAttendanceCtrl),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          _numberField('Nouveaux', _newVisitorsCtrl),
                          const SizedBox(width: 10),
                          _numberField('Conversions', _conversionsCtrl),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          _numberField('Annonces', _announcementsCtrl),
                          const SizedBox(width: 10),
                          _numberField('Comptes rendus', _meetingsCtrl),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'Synthèse des départements',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._deptCtrls.map((_DepartmentFormControllers d) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _bg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                d.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: _primary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: <Widget>[
                                  _numberField('Membres', d.membersCtrl),
                                  const SizedBox(width: 8),
                                  _numberField('Activités', d.activitiesCtrl),
                                ],
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: d.noteCtrl,
                                decoration: InputDecoration(
                                  labelText: 'Observation (optionnel)',
                                  filled: true,
                                  fillColor: Colors.white,
                                  isDense: true,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: TextField(
                    controller: _summaryCtrl,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: 'Note pastorale du mois (optionnel)',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _generating ? null : _generatePdf,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: _gold, width: 1.2),
                  ),
                ),
                icon: _generating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded),
                label: Text(
                  _generating
                      ? 'Génération en cours...'
                      : 'Générer et partager le PDF',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Conçu par le Pasteur DOUKROU JEAN-VICTORIA',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.black54,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
