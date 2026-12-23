import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/monthly_report_pdf_service.dart';

typedef StringMap = Map<String, String>;
typedef _JsonMap = Map<String, dynamic>;

class MonthlyReportScreen extends StatefulWidget {
  final String churchName;
  final bool canViewAllReports;
  final bool isReadOnly;
  final String scopeLabel;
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
    this.canViewAllReports = true,
    this.isReadOnly = false,
    this.scopeLabel = 'Tous les départements',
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

  String _preset = 'mois'; // 'mois', 'trimestre', 'annee', 'perso'
  late DateTime _startDate;
  late DateTime _endDate;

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
    _applyPreset('mois', rebuild: false);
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

    final List<String> activeDepartments = widget.canViewAllReports
        ? widget.departmentNames
        : <String>[widget.scopeLabel];

    _deptCtrls = <_DepartmentFormControllers>[];
    for (final String name in activeDepartments) {
      _deptCtrls.add(_DepartmentFormControllers(name: name));
    }
  }

  @override
  void dispose() {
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

  void _applyPreset(String preset, {bool rebuild = true}) {
    final DateTime now = DateTime.now();
    DateTime start;
    DateTime end;

    if (preset == 'trimestre') {
      final int qStartMonth = ((now.month - 1) ~/ 3) * 3 + 1;
      start = DateTime(now.year, qStartMonth, 1);
      end = DateTime(now.year, qStartMonth + 3, 0);
    } else if (preset == 'annee') {
      start = DateTime(now.year, 1, 1);
      end = DateTime(now.year, 12, 31);
    } else {
      start = DateTime(now.year, now.month, 1);
      end = DateTime(now.year, now.month + 1, 0);
    }

    if (rebuild) {
      setState(() {
        _preset = preset;
        _startDate = start;
        _endDate = end;
      });
    } else {
      _preset = preset;
      _startDate = start;
      _endDate = end;
    }
  }

  Future<void> _pickCustomRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      helpText: 'Sélectionner la période du rapport',
      cancelText: 'Annuler',
      confirmText: 'Valider',
    );
    if (picked != null && mounted) {
      setState(() {
        _preset = 'perso';
        _startDate = picked.start;
        _endDate = picked.end;
      });
    }
  }

  String _formatPeriodLabel() {
    final DateFormat fmt = DateFormat('dd/MM/yyyy');
    return 'Du ${fmt.format(_startDate)} au ${fmt.format(_endDate)}';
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

      final String fullChurchTitle = widget.canViewAllReports
          ? (_churchNameCtrl.text.trim().isEmpty
              ? 'Église'
              : _churchNameCtrl.text.trim())
          : '${widget.churchName} — ${widget.scopeLabel}';

      final _JsonMap rawData = <String, dynamic>{
        'churchName': fullChurchTitle,
        'periodLabel': _formatPeriodLabel(),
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
        periodLabel: (rawData['periodLabel'] ?? '').toString(),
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
        readOnly: widget.isReadOnly,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: widget.isReadOnly ? Colors.grey.shade100 : Colors.white,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _buildAccessBanner() {
    if (widget.isReadOnly) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.amber.shade300),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.visibility_outlined, color: Colors.amber.shade900, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mode Secrétaire : lecture seule et impression PDF de tous les rapports sur la période choisie.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.amber.shade900,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!widget.canViewAllReports) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.teal.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.teal.shade200),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.badge_outlined, color: Colors.teal.shade800, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Espace responsable : accès uniquement à vos propres rapports (${widget.scopeLabel}) sur la période choisie.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.teal.shade900,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final String appBarTitle = widget.canViewAllReports
        ? 'Rapports par période'
        : 'Mes rapports — ${widget.scopeLabel}';

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: Text(appBarTitle, overflow: TextOverflow.ellipsis),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildAccessBanner(),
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
                        'Période du rapport',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          ChoiceChip(
                            label: const Text('Ce mois'),
                            selected: _preset == 'mois',
                            selectedColor: _primary.withValues(alpha: 0.16),
                            onSelected: (_) => _applyPreset('mois'),
                          ),
                          ChoiceChip(
                            label: const Text('Ce trimestre'),
                            selected: _preset == 'trimestre',
                            selectedColor: _primary.withValues(alpha: 0.16),
                            onSelected: (_) => _applyPreset('trimestre'),
                          ),
                          ChoiceChip(
                            label: const Text('Cette année'),
                            selected: _preset == 'annee',
                            selectedColor: _primary.withValues(alpha: 0.16),
                            onSelected: (_) => _applyPreset('annee'),
                          ),
                          ChoiceChip(
                            label: const Text('Dates personnalisées'),
                            selected: _preset == 'perso',
                            selectedColor: _gold.withValues(alpha: 0.25),
                            onSelected: (_) => _pickCustomRange(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _pickCustomRange,
                        icon: const Icon(Icons.date_range_outlined, size: 18),
                        label: Text(_formatPeriodLabel()),
                      ),
                      if (widget.canViewAllReports) ...<Widget>[
                        const SizedBox(height: 10),
                        TextField(
                          controller: _churchNameCtrl,
                          readOnly: widget.isReadOnly,
                          decoration: InputDecoration(
                            labelText: 'Nom de l’église',
                            filled: true,
                            fillColor: widget.isReadOnly
                                ? Colors.grey.shade100
                                : Colors.white,
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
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
                        'Chiffres clés de la période',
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
                      Text(
                        widget.canViewAllReports
                            ? 'Synthèse des départements'
                            : 'Mon périmètre : ${widget.scopeLabel}',
                        style: const TextStyle(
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
                                readOnly: widget.isReadOnly,
                                decoration: InputDecoration(
                                  labelText: 'Observation (optionnel)',
                                  filled: true,
                                  fillColor: widget.isReadOnly
                                      ? Colors.grey.shade100
                                      : Colors.white,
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
                    readOnly: widget.isReadOnly,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: 'Note de synthèse de la période',
                      filled: true,
                      fillColor: widget.isReadOnly
                          ? Colors.grey.shade100
                          : Colors.white,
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
                      : 'Imprimer / partager le rapport PDF',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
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
