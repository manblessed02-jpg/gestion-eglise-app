import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class PlanningScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const PlanningScreen({super.key, required this.session});

  @override
  State<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends State<PlanningScreen> {
  final _service = SupabaseService();
  List<Map<String, dynamic>> _plannings = [];
  List<MembershipModel> _members = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        _service.fetchPlannings(widget.session.church.id),
        _service.fetchMembers(widget.session.church.id),
      ]);
      if (!mounted) return;
      setState(() {
        _plannings = res[0] as List<Map<String, dynamic>>;
        _members = res[1] as List<MembershipModel>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _memberName(String? id) {
    if (id == null) return '-';
    for (final m in _members) {
      if (m.id == id) return m.fullName;
    }
    return '-';
  }

  Future<void> _add() async {
    final titleCtrl = TextEditingController(text: 'Culte principal');
    final dateCtrl = TextEditingController(text: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    String? leaderId;
    String? preacherId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Nouvelle programmation'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: dateCtrl, decoration: const InputDecoration(labelText: 'Date (AAAA-MM-JJ)')),
              const SizedBox(height: 8),
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Culte / activité')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: leaderId,
                decoration: const InputDecoration(labelText: 'Dirigeant'),
                items: _members.map((m) => DropdownMenuItem(value: m.id, child: Text(m.fullName))).toList(),
                onChanged: (v) => setLocal(() => leaderId = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: preacherId,
                decoration: const InputDecoration(labelText: 'Prédicateur'),
                items: _members.map((m) => DropdownMenuItem(value: m.id, child: Text(m.fullName))).toList(),
                onChanged: (v) => setLocal(() => preacherId = v),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _service.createPlanning(
        churchId: widget.session.church.id,
        serviceDate: dateCtrl.text.trim(),
        serviceTitle: titleCtrl.text,
        leaderMembershipId: leaderId,
        preacherMembershipId: preacherId,
      );
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Planning des cultes')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _plannings.isEmpty
              ? const EmptyStateView(icon: Icons.calendar_month_outlined, title: 'Aucun planning', subtitle: 'Programmez les cultes : Date | Dirigeant | Prédicateur.')
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(16),
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Date', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Dirigeant', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Prédicateur', style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                    rows: _plannings.map((p) {
                      return DataRow(cells: [
                        DataCell(Text(p['service_date']?.toString() ?? '-')),
                        DataCell(Text(_memberName(p['leader_membership_id'] as String?))),
                        DataCell(Text(_memberName(p['preacher_membership_id'] as String?))),
                      ]);
                    }).toList(),
                  ),
                ),
      floatingActionButton: widget.session.canManageAnnouncementsAndPlanning
          ? FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Programmer'))
          : null,
    );
  }
}
