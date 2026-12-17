import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

typedef JsonMap = Map<String, dynamic>;

class OrgStructureScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const OrgStructureScreen({super.key, required this.session});

  @override
  State<OrgStructureScreen> createState() => _OrgStructureScreenState();
}

class _OrgStructureScreenState extends State<OrgStructureScreen>
    with SingleTickerProviderStateMixin {
  final _service = SupabaseService();
  late final TabController _tabs;
  List<DepartmentModel> _depts = [];
  List<CellModel> _cells = [];
  List<MembershipModel> _members = [];
  List<ResponsibilitySessionModel> _sessions = [];
  List<JsonMap> _transfers = [];
  bool _loading = true;
  String? _loadWarning;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadWarning = null;
    });

    final churchId = widget.session.church.id;
    const limit = Duration(seconds: 10);
    int failed = 0;

    final fDepts = _service.fetchDepartments(churchId).timeout(limit).catchError((_) {
      failed++;
      return <DepartmentModel>[];
    });
    final fCells = _service.fetchCells(churchId).timeout(limit).catchError((_) {
      failed++;
      return <CellModel>[];
    });
    final fMembers = _service.fetchMembers(churchId).timeout(limit).catchError((_) {
      failed++;
      return <MembershipModel>[];
    });
    final fSessions =
        _service.fetchAllResponsibilities(churchId).timeout(limit).catchError((_) {
      failed++;
      return <ResponsibilitySessionModel>[];
    });
    final fTransfers =
        _service.fetchPendingTransfers(churchId).timeout(limit).catchError((_) {
      failed++;
      return <JsonMap>[];
    });

    final depts = await fDepts;
    final cells = await fCells;
    final members = await fMembers;
    final sessions = await fSessions;
    final transfers = await fTransfers;

    if (!mounted) return;
    setState(() {
      _depts = depts;
      _cells = cells;
      _members = members;
      _sessions = sessions;
      _transfers = transfers;
      _loading = false;
      if (failed > 0) {
        _loadWarning =
            'Certaines données n\'ont pas pu être chargées ($failed sur 5). Appuyez sur Actualiser.';
      }
    });
  }

  Future<void> _createDept() async {
    final nameCtrl = TextEditingController();
    final dayCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Créer un département'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(labelText: 'Nom du département'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: dayCtrl,
            decoration: const InputDecoration(labelText: 'Jour de réunion'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        await _service.createDepartment(
          churchId: widget.session.church.id,
          name: nameCtrl.text,
          meetingDay: dayCtrl.text,
        );
        if (mounted) showAppSnack(context, 'Département créé.');
        _load();
      } catch (e) {
        if (mounted) showAppSnack(context, 'Erreur lors de la création.', isError: true);
      }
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
          TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(labelText: 'Nom'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: locCtrl,
            decoration: const InputDecoration(labelText: 'Quartier / lieu'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        await _service.createCell(
          churchId: widget.session.church.id,
          name: nameCtrl.text,
          location: locCtrl.text,
        );
        if (mounted) showAppSnack(context, '${widget.session.church.cellTerm} créé(e).');
        _load();
      } catch (e) {
        if (mounted) showAppSnack(context, 'Erreur lors de la création.', isError: true);
      }
    }
  }

  Future<void> _assignResp() async {
    if (_members.isEmpty) {
      showAppSnack(context, 'Ajoutez d\'abord un membre dans l\'annuaire.', isError: true);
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
                      .map((m) => DropdownMenuItem(
                            value: m.id,
                            child: Text('${m.fullName} (${m.memberCode})'),
                          ))
                      .toList(),
                  onChanged: (v) => setLocal(() => memberId = v ?? memberId),
                ),
                if (type == 'departement' && _depts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: deptId,
                    decoration: const InputDecoration(labelText: 'Département'),
                    items: _depts
                        .map((d) => DropdownMenuItem(value: d.id, child: Text(d.name)))
                        .toList(),
                    onChanged: (v) => setLocal(() => deptId = v),
                  ),
                ],
                if (type == 'cellule' && _cells.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: cellId,
                    decoration: InputDecoration(labelText: widget.session.church.cellTerm),
                    items: _cells
                        .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                        .toList(),
                    onChanged: (v) => setLocal(() => cellId = v),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Intitulé (optionnel)'),
                ),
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
          title: titleCtrl.text.trim().isEmpty
              ? ResponsibilityTypes.label(type)
              : titleCtrl.text,
          departmentId: deptId,
          cellId: cellId,
        );
        final sessionCode = (res['session_code'] ?? '').toString();
        if (sessionCode.isNotEmpty) {
          await Clipboard.setData(ClipboardData(text: sessionCode));
        }
        if (mounted) {
          showAppSnack(
            context,
            'Session créée & copiée : $sessionCode • Code perso : ${res['member_code']}',
          );
        }
        _load();
      } catch (e) {
        if (mounted) {
          showAppSnack(context, 'Impossible d\'attribuer cette responsabilité.', isError: true);
        }
      }
    }
  }

  Future<void> _regenerateCode(ResponsibilitySessionModel s) async {
    try {
      final res = await Supabase.instance.client.rpc(
        'regenerate_session_code',
        params: {
          'p_church': widget.session.church.id,
          'p_session_id': s.id,
        },
      );
      final newCode = res is Map ? (res['session_code'] ?? '').toString() : '';
      if (newCode.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: newCode));
      }
      if (mounted) {
        showAppSnack(context, 'Nouveau code copié : $newCode');
      }
      _load();
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'Impossible de régénérer le code.', isError: true);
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
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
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
      body: Column(
        children: [
          if (_loadWarning != null)
            Container(
              width: double.infinity,
              color: Colors.amber.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(
                _loadWarning!,
                style: TextStyle(fontSize: 12.5, color: Colors.amber.shade900),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabs,
                    children: [
                      ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          FilledButton.icon(
                            onPressed: _createDept,
                            icon: const Icon(Icons.add),
                            label: const Text('Nouveau département'),
                          ),
                          const SizedBox(height: 12),
                          if (_depts.isEmpty)
                            const EmptyStateView(
                              icon: Icons.groups_outlined,
                              title: 'Aucun département',
                              subtitle: 'Appuyez sur « Nouveau département » pour commencer.',
                            )
                          else
                            ..._depts.map((d) => Card(
                                  child: ListTile(
                                    title: Text(d.name),
                                    subtitle: Text(d.meetingDay ?? 'Réunion non définie'),
                                  ),
                                )),
                        ],
                      ),
                      ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          FilledButton.icon(
                            onPressed: _createCell,
                            icon: const Icon(Icons.add),
                            label: Text('Ajouter : ${widget.session.church.cellTerm}'),
                          ),
                          const SizedBox(height: 12),
                          if (_cells.isEmpty)
                            EmptyStateView(
                              icon: Icons.home_work_outlined,
                              title: 'Aucune entrée',
                              subtitle:
                                  'Ajoutez votre première structure ${widget.session.church.cellTerm}.',
                            )
                          else
                            ..._cells.map((c) => Card(
                                  child: ListTile(
                                    title: Text(c.name),
                                    subtitle: Text(c.location ?? ''),
                                  ),
                                )),
                        ],
                      ),
                      ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          FilledButton.icon(
                            onPressed: _assignResp,
                            icon: const Icon(Icons.badge_outlined),
                            label: const Text('Créer une session responsabilité'),
                          ),
                          const SizedBox(height: 12),
                          if (_sessions.isEmpty)
                            const EmptyStateView(
                              icon: Icons.badge_outlined,
                              title: 'Aucune responsabilité',
                              subtitle: 'Attribuez un rôle pour générer un code de session.',
                            )
                          else
                            ..._sessions.map((s) => Card(
                                  child: ListTile(
                                    leading: Icon(ResponsibilityTypes.icon(s.responsibilityType)),
                                    title: Text('${s.title} (${s.sessionCode})'),
                                    subtitle: Text(s.active ? 'Active' : 'Désactivée'),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Régénérer le code',
                                          icon: const Icon(Icons.autorenew),
                                          onPressed: () => _regenerateCode(s),
                                        ),
                                        Switch(
                                          value: s.active,
                                          onChanged: (val) async {
                                            await _service.setResponsibilityActive(s.id, val);
                                            _load();
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                )),
                        ],
                      ),
                      _transfers.isEmpty
                          ? const EmptyStateView(
                              icon: Icons.swap_horiz,
                              title: 'Aucun transfert en attente',
                              subtitle: 'Les demandes des responsables apparaîtront ici.',
                            )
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
                                          icon: const Icon(Icons.check_circle, color: Colors.green),
                                          onPressed: () async {
                                            await _service.decideTransfer(
                                              transferId: t['id'].toString(),
                                              approve: true,
                                            );
                                            _load();
                                          },
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.cancel, color: Colors.red),
                                          onPressed: () async {
                                            await _service.decideTransfer(
                                              transferId: t['id'].toString(),
                                              approve: false,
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
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
