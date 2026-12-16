import 'package:flutter/material.dart';
import '../core/constants.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class OrgStructureScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const OrgStructureScreen({super.key, required this.session});

  @override
  State<OrgStructureScreen> createState() => _OrgStructureScreenState();
}

class _OrgStructureScreenState extends State<OrgStructureScreen> with SingleTickerProviderStateMixin {
  final _service = SupabaseService();
  late final TabController _tabs;
  List<DepartmentModel> _depts = [];
  List<CellModel> _cells = [];
  List<MembershipModel> _members = [];
  List<ResponsibilitySessionModel> _sessions = [];
  List<Map<String, dynamic>> _transfers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        _service.fetchDepartments(widget.session.church.id),
        _service.fetchCells(widget.session.church.id),
        _service.fetchMembers(widget.session.church.id),
        _service.fetchAllResponsibilities(widget.session.church.id),
        _service.fetchPendingTransfers(widget.session.church.id),
      ]);
      if (!mounted) return;
      setState(() {
        _depts = res[0] as List<DepartmentModel>;
        _cells = res[1] as List<CellModel>;
        _members = res[2] as List<MembershipModel>;
        _sessions = res[3] as List<ResponsibilitySessionModel>;
        _transfers = res[4] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showAppSnack(context, 'Erreur : $e', isError: true);
    }
  }

  Future<void> _createDept() async {
    final nameCtrl = TextEditingController();
    final dayCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Créer un département'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nom du département')),
          const SizedBox(height: 8),
          TextField(controller: dayCtrl, decoration: const InputDecoration(labelText: 'Jour de réunion')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await _service.createDepartment(churchId: widget.session.church.id, name: nameCtrl.text, meetingDay: dayCtrl.text);
      _load();
    }
  }

  Future<void> _createCell() async {
    final nameCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Créer : ${widget.session.church.cellTerm}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nom')),
          const SizedBox(height: 8),
          TextField(controller: locCtrl, decoration: const InputDecoration(labelText: 'Quartier / lieu')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await _service.createCell(churchId: widget.session.church.id, name: nameCtrl.text, location: locCtrl.text);
      _load();
    }
  }

  Future<void> _assignResp() async {
    if (_members.isEmpty) {
      showAppSnack(context, 'Ajoutez d\'abord un membre.', isError: true);
      return;
    }
    String type = ResponsibilityTypes.departement;
    String memberId = _members.first.id;
    String? deptId;
    String? cellId;
    final titleCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Créer une session de responsabilité'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type de responsabilité'),
                  items: ResponsibilityTypes.all
                      .map((e) => DropdownMenuItem(value: e['value'], child: Text(e['label']!)))
                      .toList(),
                  onChanged: (v) => setLocal(() => type = v ?? type),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: memberId,
                  decoration: const InputDecoration(labelText: 'Personne désignée'),
                  items: _members
                      .map((m) => DropdownMenuItem(value: m.id, child: Text('${m.fullName} (${m.memberCode})')))
                      .toList(),
                  onChanged: (v) => setLocal(() => memberId = v ?? memberId),
                ),
                if (type == 'departement' && _depts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: deptId,
                    decoration: const InputDecoration(labelText: 'Département'),
                    items: _depts.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))).toList(),
                    onChanged: (v) => setLocal(() => deptId = v),
                  ),
                ],
                if (type == 'cellule' && _cells.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: cellId,
                    decoration: InputDecoration(labelText: widget.session.church.cellTerm),
                    items: _cells.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                    onChanged: (v) => setLocal(() => cellId = v),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Intitulé (optionnel)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Attribuer')),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        final res = await _service.assignResponsibility(
          churchId: widget.session.church.id,
          membershipId: memberId,
          type: type,
          title: titleCtrl.text.trim().isEmpty ? ResponsibilityTypes.label(type) : titleCtrl.text,
          departmentId: deptId,
          cellId: cellId,
        );
        if (mounted) {
          showAppSnack(
            context,
            'Session créée : ${res['session_code']} • Matricule : ${res['member_code']}',
          );
        }
        _load();
      } catch (e) {
        if (mounted) showAppSnack(context, 'Erreur : $e', isError: true);
      }
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Organisation & Nominations'),
        bottom: TabBar(
          controller: _tabs,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          isScrollable: true,
          tabs: [
            const Tab(text: 'Départements'),
            Tab(text: widget.session.church.cellTerm),
            const Tab(text: 'Responsabilités'),
            Tab(text: 'Transferts (${_transfers.length})'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    FilledButton.icon(onPressed: _createDept, icon: const Icon(Icons.add), label: const Text('Nouveau département')),
                    const SizedBox(height: 12),
                    ..._depts.map((d) => Card(child: ListTile(title: Text(d.name), subtitle: Text(d.meetingDay ?? 'Réunion non définie')))),
                  ],
                ),
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    FilledButton.icon(onPressed: _createCell, icon: const Icon(Icons.add), label: Text('Ajouter : ${widget.session.church.cellTerm}')),
                    const SizedBox(height: 12),
                    ..._cells.map((c) => Card(child: ListTile(title: Text(c.name), subtitle: Text(c.location ?? '')))),
                  ],
                ),
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    FilledButton.icon(onPressed: _assignResp, icon: const Icon(Icons.badge_outlined), label: const Text('Créer une session responsabilité')),
                    const SizedBox(height: 12),
                    ..._sessions.map((s) => Card(
                          child: ListTile(
                            leading: Icon(ResponsibilityTypes.icon(s.responsibilityType)),
                            title: Text('${s.title} (${s.sessionCode})'),
                            subtitle: Text(s.active ? 'Active' : 'Désactivée'),
                            trailing: Switch(
                              value: s.active,
                              onChanged: (val) async {
                                await _service.setResponsibilityActive(s.id, val);
                                _load();
                              },
                            ),
                          ),
                        )),
                  ],
                ),
                _transfers.isEmpty
                    ? const EmptyStateView(icon: Icons.swap_horiz, title: 'Aucun transfert en attente', subtitle: 'Les demandes des responsables apparaîtront ici.')
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _transfers.length,
                        itemBuilder: (ctx, i) {
                          final t = _transfers[i];
                          return Card(
                            child: ListTile(
                              title: const Text('Demande de transfert'),
                              subtitle: Text(t['reason']?.toString() ?? 'Sans motif'),
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.close, color: Colors.red),
                                    onPressed: () async {
                                      await _service.approveCellTransfer(t['id'].toString(), false);
                                      _load();
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.check, color: Colors.green),
                                    onPressed: () async {
                                      await _service.approveCellTransfer(t['id'].toString(), true);
                                      _load();
                                    },
                                  ),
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
