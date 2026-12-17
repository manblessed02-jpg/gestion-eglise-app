import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/constants.dart';
import '../models/models.dart';
import '../services/pdf_service.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

typedef _JsonMap = Map<String, dynamic>;

class ReportsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const ReportsScreen({super.key, required this.session});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _service = SupabaseService();
  List<_JsonMap> _reports = [];
  bool _loading = true;

  bool get _isOnlySecretary =>
      widget.session.isSecretary && !widget.session.isPastor;

  bool get _isOnlyFollowup =>
      widget.session.isFollowup && !widget.session.isPastor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _service
          .fetchReports(widget.session.church.id)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() {
        _reports = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _roleReportType() {
    if (_isOnlySecretary) return 'meeting_summary';
    final t = widget.session.activeResponsibility?.responsibilityType ?? '';
    if (t == ResponsibilityTypes.cellule) return 'cell';
    if (t == ResponsibilityTypes.departement) return 'department';
    if (t == ResponsibilityTypes.tresorier) return 'finance';
    if (t == ResponsibilityTypes.suiviNouveaux) return 'followup';
    return 'general';
  }

  List<_JsonMap> get _visibleReports {
    if (widget.session.isPastor) return _reports;
    if (_isOnlyFollowup) {
      // Le responsable de suivi reçoit les rapports des familles/cellules et ses propres rapports.
      return _reports.where((r) {
        final type = r['report_type']?.toString() ?? '';
        return type == 'cell' || type == 'followup' || type == 'meeting_summary';
      }).toList();
    }
    if (widget.session.isTreasurer && !widget.session.isPastor) {
      return _reports.where((r) {
        final type = r['report_type']?.toString() ?? '';
        return type == 'finance' || type == 'meeting_summary';
      }).toList();
    }
    return _reports;
  }

  Future<void> _submit() async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final defaultSubject = _isOnlySecretary
        ? 'Compte rendu de réunion — $today'
        : '${widget.session.activeResponsibility?.title ?? "Rapport d'activité"} — $today';

    final subjectCtrl = TextEditingController(text: defaultSubject);
    final locCtrl = TextEditingController();
    final countCtrl = TextEditingController(text: '0');
    final summaryCtrl = TextEditingController();
    final obsCtrl = TextEditingController();
    bool publishGlobal = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            _isOnlySecretary
                ? 'Nouveau compte rendu de réunion'
                : 'Envoyer au pasteur',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: subjectCtrl,
                  decoration: const InputDecoration(labelText: 'Objet *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: locCtrl,
                  decoration: const InputDecoration(labelText: 'Lieu'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: countCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Participants'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: summaryCtrl,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: _isOnlySecretary
                        ? 'Résumé de la réunion *'
                        : 'Compte rendu *',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: obsCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Observations'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _isOnlySecretary
                        ? 'Publier aussi aux responsables'
                        : 'Publier aussi vers la session globale',
                    style: const TextStyle(fontSize: 13),
                  ),
                  value: publishGlobal,
                  onChanged: (v) => setLocal(() => publishGlobal = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.send, size: 18),
              label: Text(_isOnlySecretary ? 'Publier' : 'Envoyer'),
            ),
          ],
        ),
      ),
    );

    if (ok == true &&
        subjectCtrl.text.trim().isNotEmpty &&
        summaryCtrl.text.trim().isNotEmpty) {
      try {
        await _service.submitReport(
          churchId: widget.session.church.id,
          reportType: _roleReportType(),
          reportDate: today,
          subject: subjectCtrl.text,
          location: locCtrl.text,
          participantsCount: int.tryParse(countCtrl.text) ?? 0,
          summary: summaryCtrl.text,
          observations: publishGlobal
              ? '${obsCtrl.text.trim()} [Partagé]'.trim()
              : obsCtrl.text,
        );
        if (mounted) {
          showAppSnack(
            context,
            _isOnlySecretary
                ? 'Compte rendu publié.'
                : 'Rapport transmis au pasteur.',
          );
        }
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible d\'envoyer le rapport.',
            isError: true,
          );
        }
      }
    }
  }

  String _typeBadge(String type) {
    switch (type) {
      case 'cell':
        return widget.session.church.usesCells
            ? widget.session.church.cellTerm
            : 'Présences';
      case 'meeting_summary':
        return 'Compte rendu';
      case 'finance':
        return 'Finances';
      case 'followup':
        return 'Suivi';
      case 'department':
        return 'Département';
      default:
        return 'Général';
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _visibleReports;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ChurchLogoAvatar(
              logoUrl: widget.session.church.logoUrl,
              initials: widget.session.church.initials,
              color: Colors.teal,
              radius: 15,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _isOnlySecretary
                    ? 'Comptes rendus de réunion'
                    : (_isOnlyFollowup
                        ? 'Rapports de suivi & familles'
                        : 'Rapports d\'activités'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
              ? const EmptyStateView(
                  icon: Icons.description_outlined,
                  title: 'Aucun rapport',
                  subtitle: 'Les rapports transmis apparaissent ici.',
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    itemBuilder: (ctx, i) {
                      final r = items[i];
                      final status = r['status']?.toString() ?? 'submitted';
                      final type = r['report_type']?.toString() ?? 'general';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(
                            r['subject']?.toString() ?? '',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${_typeBadge(type)} • ${r['report_date']} • ${status == 'validated' ? 'Validé' : 'Envoyé'}',
                          ),
                          trailing: Wrap(
                            spacing: 4,
                            children: [
                              if (widget.session.canExportPdf)
                                IconButton(
                                  tooltip: 'Imprimer / Exporter PDF',
                                  icon: const Icon(Icons.picture_as_pdf_outlined),
                                  onPressed: () => PdfService.shareActivityReport(
                                    church: widget.session.church,
                                    report: r,
                                  ),
                                ),
                              if (widget.session.isPastor && status != 'validated')
                                IconButton(
                                  tooltip: 'Valider',
                                  icon: const Icon(
                                    Icons.verified_outlined,
                                    color: Colors.green,
                                  ),
                                  onPressed: () async {
                                    await _service.updateReportStatus(
                                      r['id'].toString(),
                                      'validated',
                                    );
                                    _load();
                                  },
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _submit,
        icon: const Icon(Icons.send),
        label: Text(_isOnlySecretary ? 'Nouveau compte rendu' : 'Envoyer au pasteur'),
      ),
    );
  }
}
