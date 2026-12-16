import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/pdf_service.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class ReportsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const ReportsScreen({super.key, required this.session});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _service = SupabaseService();
  List<Map<String, dynamic>> _reports = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _service.fetchReports(widget.session.church.id);
      if (!mounted) return;
      setState(() {
        _reports = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final subjectCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    final countCtrl = TextEditingController(text: '0');
    final summaryCtrl = TextEditingController();
    final obsCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Transmettre un rapport'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: subjectCtrl, decoration: const InputDecoration(labelText: 'Objet *')),
            const SizedBox(height: 8),
            TextField(controller: locCtrl, decoration: const InputDecoration(labelText: 'Lieu')),
            const SizedBox(height: 8),
            TextField(controller: countCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Participants')),
            const SizedBox(height: 8),
            TextField(controller: summaryCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Compte rendu *')),
            const SizedBox(height: 8),
            TextField(controller: obsCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Observations')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Transmettre')),
        ],
      ),
    );
    if (ok == true && subjectCtrl.text.trim().isNotEmpty && summaryCtrl.text.trim().isNotEmpty) {
      await _service.submitReport(
        churchId: widget.session.church.id,
        reportType: widget.session.activeResponsibility?.responsibilityType == 'cellule'
            ? 'cell'
            : widget.session.activeResponsibility?.responsibilityType == 'departement'
                ? 'department'
                : 'general',
        reportDate: DateFormat('yyyy-MM-dd').format(DateTime.now()),
        subject: subjectCtrl.text,
        location: locCtrl.text,
        participantsCount: int.tryParse(countCtrl.text) ?? 0,
        summary: summaryCtrl.text,
        observations: obsCtrl.text,
      );
      if (mounted) showAppSnack(context, 'Rapport transmis au pasteur.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rapports d\'activités')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _reports.isEmpty
              ? const EmptyStateView(icon: Icons.description_outlined, title: 'Aucun rapport', subtitle: 'Les rapports transmis au pasteur apparaissent ici.')
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _reports.length,
                  itemBuilder: (ctx, i) {
                    final r = _reports[i];
                    final status = r['status']?.toString() ?? 'submitted';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(r['subject']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${r['report_date']} • ${r['participants_count']} participants • $status'),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: 'Exporter PDF',
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              onPressed: () => PdfService.shareActivityReport(church: widget.session.church, report: r),
                            ),
                            if (widget.session.isPastor && status != 'validated')
                              IconButton(
                                tooltip: 'Valider',
                                icon: const Icon(Icons.verified_outlined, color: Colors.green),
                                onPressed: () async {
                                  await _service.updateReportStatus(r['id'].toString(), 'validated');
                                  _load();
                                },
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(onPressed: _submit, icon: const Icon(Icons.send), label: const Text('Nouveau rapport')),
    );
  }
}
