import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/messaging_service.dart';
import '../services/pdf_service.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class AttendanceScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const AttendanceScreen({super.key, required this.session});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> with SingleTickerProviderStateMixin {
  final _service = SupabaseService();
  late final TabController _tabs;
  List<WorshipCountModel> _counts = [];
  List<MembershipModel> _members = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        _service.fetchWorshipCounts(widget.session.church.id),
        _service.fetchMembers(widget.session.church.id),
      ]);
      if (!mounted) return;
      setState(() {
        _counts = res[0] as List<WorshipCountModel>;
        _members = res[1] as List<MembershipModel>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _addWorshipCount() async {
    final titleCtrl = TextEditingController(text: 'Culte du dimanche');
    final menCtrl = TextEditingController(text: '0');
    final womenCtrl = TextEditingController(text: '0');
    final childrenCtrl = TextEditingController(text: '0');
    final visitorsCtrl = TextEditingController(text: '0');
    final obsCtrl = TextEditingController();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Comptage global du culte'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Libellé du culte')),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: menCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Hommes'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: womenCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Femmes'))),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: childrenCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Enfants'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: visitorsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Visiteurs'))),
              ]),
              const SizedBox(height: 8),
              TextField(controller: obsCtrl, decoration: const InputDecoration(labelText: 'Observations')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await _service.addWorshipCount(
          churchId: widget.session.church.id,
          serviceDate: today,
          serviceTitle: titleCtrl.text,
          men: int.tryParse(menCtrl.text) ?? 0,
          women: int.tryParse(womenCtrl.text) ?? 0,
          children: int.tryParse(childrenCtrl.text) ?? 0,
          visitors: int.tryParse(visitorsCtrl.text) ?? 0,
          observations: obsCtrl.text,
        );
        if (mounted) showAppSnack(context, 'Comptage enregistré et transmis.');
        _load();
      } catch (e) {
        if (mounted) showAppSnack(context, 'Erreur : $e', isError: true);
      }
    }
  }

  Future<void> _markMember(MembershipModel m, String status) async {
    String? excuseReason;
    if (status == 'E') {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Motif d\'excuse obligatoire'),
          content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Ex : Voyage, maladie...')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Valider')),
          ],
        ),
      );
      if (ok != true || ctrl.text.trim().isEmpty) {
        if (mounted) showAppSnack(context, 'Le motif est obligatoire pour le statut E.', isError: true);
        return;
      }
      excuseReason = ctrl.text.trim();
    }

    try {
      await _service.upsertAttendance(
        churchId: widget.session.church.id,
        membershipId: m.id,
        activityType: widget.session.activeResponsibility?.cellId != null ? 'cell' : 'department',
        activityId: widget.session.activeResponsibility?.cellId ?? widget.session.activeResponsibility?.departmentId,
        date: DateFormat('yyyy-MM-dd').format(DateTime.now()),
        status: status,
        excuseReason: excuseReason,
      );
      if (mounted) showAppSnack(context, '${m.fullName} : marqué $status');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Erreur : $e', isError: true);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canRemind = widget.session.canSendFollowupReminders;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Présences & Cultes'),
        actions: [
          IconButton(
            tooltip: 'Exporter PDF cultes',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => PdfService.shareWorshipCountsReport(church: widget.session.church, counts: _counts),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: 'Comptage cultes'),
            Tab(text: 'Pointage P / A / E'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                Scaffold(
                  body: _counts.isEmpty
                      ? const EmptyStateView(icon: Icons.church_outlined, title: 'Aucun comptage', subtitle: 'Enregistrez le comptage Hommes, Femmes, Enfants, Visiteurs.')
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _counts.length,
                          itemBuilder: (ctx, i) {
                            final c = _counts[i];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                title: Text('${c.serviceTitle} (${c.serviceDate})', style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text('H: ${c.menCount} • F: ${c.womenCount} • E: ${c.childrenCount} • V: ${c.visitorsCount}'),
                                trailing: StatusBadge(text: 'Total ${c.total}', color: Colors.teal),
                              ),
                            );
                          },
                        ),
                  floatingActionButton: (widget.session.isPastor || widget.session.isUsher)
                      ? FloatingActionButton.extended(onPressed: _addWorshipCount, icon: const Icon(Icons.add), label: const Text('Nouveau comptage'))
                      : null,
                ),
                ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _members.length,
                  itemBuilder: (ctx, i) {
                    final m = _members[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(m.memberCode, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                ],
                              ),
                            ),
                            IconButton(tooltip: 'Présent', onPressed: () => _markMember(m, 'P'), icon: const Icon(Icons.check_circle_outline, color: Colors.green)),
                            IconButton(tooltip: 'Absent', onPressed: () => _markMember(m, 'A'), icon: const Icon(Icons.cancel_outlined, color: Colors.red)),
                            IconButton(tooltip: 'Excusé', onPressed: () => _markMember(m, 'E'), icon: const Icon(Icons.info_outline, color: Colors.orange)),
                            if (canRemind && (m.phone ?? '').isNotEmpty) ...[
                              IconButton(
                                tooltip: 'Relancer WhatsApp',
                                icon: const Icon(Icons.chat_outlined, color: Colors.teal),
                                onPressed: () => MessagingService.openWhatsApp(
                                  m.phone!,
                                  'Bonjour ${m.fullName}, vous nous avez manqué à la rencontre de ${widget.session.church.name}. Que Dieu vous bénisse !',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
    );
  }
}
