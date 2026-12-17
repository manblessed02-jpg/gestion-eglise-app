import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class _OrgStructureScreenState extends State<OrgStructureScreen> {
  final _service = SupabaseService();

  List<DepartmentModel> _depts = [];
  List<CellModel> _cells = [];
  List<MembershipModel> _members = [];
  List<ResponsibilitySessionModel> _sessions = [];
  List<JsonMap> _transfers = [];
  bool _loading = true;

  bool get _usesCells => widget.session.church.usesCells;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final churchId = widget.session.church.id;

    Future<List<DepartmentModel>> loadDepts() async {
      try {
        return await _service
            .fetchDepartments(churchId)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        return _depts;
      }
    }

    Future<List<CellModel>> loadCells() async {
      if (!_usesCells) return [];
      try {
        return await _service
            .fetchCells(churchId)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        return _cells;
      }
    }

    Future<List<MembershipModel>> loadMembers() async {
      try {
        return await _service
            .fetchMembers(churchId)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        return _members;
      }
    }

    Future<List<ResponsibilitySessionModel>> loadSessions() async {
      try {
        return await _service
            .fetchAllResponsibilities(churchId)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        return _sessions;
      }
    }

    Future<List<JsonMap>> loadTransfers() async {
      if (!_usesCells) return [];
      try {
        return await _service
            .fetchPendingTransfers(churchId)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        return _transfers;
      }
    }

    final results = await Future.wait([
      loadDepts(),
      loadCells(),
      loadMembers(),
      loadSessions(),
      loadTransfers(),
    ]);

    if (!mounted) return;
    setState(() {
      _depts = results[0] as List<DepartmentModel>;
      _cells = results[1] as List<CellModel>;
      _members = results[2] as List<MembershipModel>;
      _sessions = results[3] as List<ResponsibilitySessionModel>;
      _transfers = results[4] as List<JsonMap>;
      _loading = false;
    });
  }

  String _generateRandomSuffix() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();
    return List.generate(4, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  String _prefixForType(String type) {
    switch (type.toLowerCase()) {
      case ResponsibilityTypes.secretaire:
        return 'SEC';
      case ResponsibilityTypes.tresorier:
        return 'TRE';
      case ResponsibilityTypes.departement:
        return 'DEP';
      case ResponsibilityTypes.cellule:
        return 'CEL';
      case ResponsibilityTypes.ordreAccueil:
        return 'ORD';
      case ResponsibilityTypes.suiviNouveaux:
        return 'SUI';
      default:
        return 'RSP';
    }
  }

  String _memberNameById(String id) {
    for (final m in _members) {
      if (m.id == id) return m.fullName;
    }
    return '';
  }

  Future<bool> _confirmDelete({
    required String title,
    required String message,
  }) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    return res == true;
  }

  // ==================== DÉPARTEMENTS ====================

  Future<void> _createDept() async {
    final existing = _depts.map((d) => d.name.toLowerCase()).toSet();
    final availablePresets = DefaultDepartments.presets
        .where((p) => !existing.contains(p['name']!.toLowerCase()))
        .map((p) => p['name']!)
        .toList();

    const customOption = '__custom__';
    String selected = availablePresets.isNotEmpty ? availablePresets.first : customOption;
    final customNameCtrl = TextEditingController();
    final dayCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Ajouter un département'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Choisir un département prêt',
                  ),
                  items: [
                    ...availablePresets.map(
                      (name) => DropdownMenuItem(value: name, child: Text(name)),
                    ),
                    const DropdownMenuItem(
                      value: customOption,
                      child: Text('Autre (nom personnalisé)'),
                    ),
                  ],
                  onChanged: (v) => setLocal(() => selected = v ?? customOption),
                ),
                if (selected == customOption) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: customNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nom du département *',
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: dayCtrl,
                  decoration: const InputDecoration(labelText: 'Jour de réunion'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Créer'),
            ),
          ],
        ),
      ),
    );

    final finalName = selected == customOption ? customNameCtrl.text.trim() : selected;
    if (ok == true && finalName.isNotEmpty) {
      try {
        await _service.createDepartment(
          churchId: widget.session.church.id,
          name: finalName,
          meetingDay: dayCtrl.text,
        );
        if (mounted) {
          showAppSnack(context, 'Département « $finalName » créé.');
        }
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(context, 'Impossible de créer le département.', isError: true);
        }
      }
    }
  }

  Future<void> _editDept(DepartmentModel d) async {
    final nameCtrl = TextEditingController(text: d.name);
    final dayCtrl = TextEditingController(text: d.meetingDay ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifier le département'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Nom du département *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: dayCtrl,
              decoration: const InputDecoration(labelText: 'Jour de réunion'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        await _service.client!.from('departments').update({
          'name': nameCtrl.text.trim(),
          'meeting_day': dayCtrl.text.trim(),
        }).eq('id', d.id);
        if (mounted) showAppSnack(context, 'Département modifié.');
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(context, 'Impossible de modifier le département.', isError: true);
        }
      }
    }
  }

  Future<void> _deleteDept(DepartmentModel d) async {
    final ok = await _confirmDelete(
      title: 'Supprimer le département ?',
      message: 'Voulez-vous supprimer « ${d.name} » ? Il sera archivé sans perdre son historique.',
    );
    if (!ok) return;
    try {
      await _service.client!
          .from('departments')
          .update({'archived_at': DateTime.now().toIso8601String()})
          .eq('id', d.id);
      if (mounted) showAppSnack(context, 'Département supprimé.');
      _load();
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Impossible de supprimer le département.', isError: true);
      }
    }
  }

  // ==================== CELLULES / FAMILLES ====================

  Future<void> _createCell() async {
    final nameCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Créer : ${widget.session.church.cellTerm}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Nom *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: locCtrl,
              decoration: const InputDecoration(labelText: 'Quartier / lieu'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Créer'),
          ),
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
      } catch (_) {
        if (mounted) {
          showAppSnack(context, 'Impossible de créer cet élément.', isError: true);
        }
      }
    }
  }

  Future<void> _editCell(CellModel c) async {
    final nameCtrl = TextEditingController(text: c.name);
    final locCtrl = TextEditingController(text: c.location ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Modifier : ${widget.session.church.cellTerm}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Nom *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: locCtrl,
              decoration: const InputDecoration(labelText: 'Quartier / lieu'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      try {
        await _service.client!.from('cells').update({
          'name': nameCtrl.text.trim(),
          'location': locCtrl.text.trim(),
        }).eq('id', c.id);
        if (mounted) showAppSnack(context, 'Modification enregistrée.');
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(context, 'Impossible de modifier cet élément.', isError: true);
        }
      }
    }
  }

  Future<void> _deleteCell(CellModel c) async {
    final ok = await _confirmDelete(
      title: 'Supprimer ${widget.session.church.cellTerm} ?',
      message: 'Voulez-vous supprimer « ${c.name} » ? Il sera archivé sans perdre son historique.',
    );
    if (!ok) return;
    try {
      await _service.client!
          .from('cells')
          .update({'archived_at': DateTime.now().toIso8601String()})
          .eq('id', c.id);
      if (mounted) showAppSnack(context, '${widget.session.church.cellTerm} supprimé(e).');
      _load();
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Impossible de supprimer cet élément.', isError: true);
      }
    }
  }

  // ==================== RESPONSABILITÉS & AUTRES ====================

  List> get _allowedTypes {
    if (_usesCells) return ResponsibilityTypes.all;
    return ResponsibilityTypes.all
        .where((e) => e['value'] != ResponsibilityTypes.cellule)
        .toList();
  }

  Future<void> _assignResp({bool customMode = false}) async {
    if (_members.isEmpty) {
      showAppSnack(context, 'Ajoutez d\'abord un membre.', isError: true);
      return;
    }
    String type = customMode
        ? ResponsibilityTypes.departement
        : (_allowedTypes.isNotEmpty
            ? _allowedTypes.first['value']!
            : ResponsibilityTypes.departement);
    String memberId = _members.first.id;
    String? deptId;
    String? cellId;
    final titleCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            customMode
                ? 'Autre responsabilité'
                : 'Créer une session de responsabilité',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (customMode)
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nom de la responsabilité *',
                      hintText: 'Ex : Protocole, Sono, Intercession...',
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Type de responsabilité'),
                    items: _allowedTypes
                        .map((e) => DropdownMenuItem(
                              value: e['value'],
                              child: Text(e['label']!),
                            ))
                        .toList(),
                    onChanged: (v) => setLocal(() => type = v ?? type),
                  ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: memberId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Personne désignée'),
                  items: _members
                      .map((m) => DropdownMenuItem(
                            value: m.id,
                            child: Text('${m.fullName} (${m.memberCode})'),
                          ))
                      .toList(),
                  onChanged: (v) => setLocal(() => memberId = v ?? memberId),
                ),
                if (!customMode && type == 'departement' && _depts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: deptId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Département'),
                    items: _depts
                        .map((d) => DropdownMenuItem(value: d.id, child: Text(d.name)))
                        .toList(),
                    onChanged: (v) => setLocal(() {
                      deptId = v;
                      if (v != null && titleCtrl.text.trim().isEmpty) {
                        final match = _depts.firstWhere((d) => d.id == v);
                        type = DefaultDepartments.typeForName(match.name);
                        titleCtrl.text = match.name;
                      }
                    }),
                  ),
                ],
                if (!customMode && _usesCells && type == 'cellule' && _cells.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: cellId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: widget.session.church.cellTerm),
                    items: _cells
                        .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                        .toList(),
                    onChanged: (v) => setLocal(() => cellId = v),
                  ),
                ],
                if (!customMode) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Intitulé (optionnel)'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Attribuer'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final finalTitle = titleCtrl.text.trim().isEmpty
          ? ResponsibilityTypes.label(type)
          : titleCtrl.text.trim();
      try {
        final res = await _service.assignResponsibility(
          churchId: widget.session.church.id,
          membershipId: memberId,
          type: type,
          title: finalTitle,
          departmentId: type == 'departement' ? deptId : null,
          cellId: (_usesCells && type == 'cellule') ? cellId : null,
        );
        if (mounted) {
          showAppSnack(
            context,
            'Session créée : ${res['session_code']} • Matricule : ${res['member_code']}',
          );
        }
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible d\'attribuer cette responsabilité.',
            isError: true,
          );
        }
      }
    }
  }

  Future<void> _editResp(ResponsibilitySessionModel s) async {
    String type = s.responsibilityType;
    if (!_allowedTypes.any((e) => e['value'] == type)) {
      type = ResponsibilityTypes.departement;
    }
    String memberId = s.responsibleMembershipId;
    if (!_members.any((m) => m.id == memberId) && _members.isNotEmpty) {
      memberId = _members.first.id;
    }
    String? deptId = s.departmentId;
    if (!_depts.any((d) => d.id == deptId)) deptId = null;
    String? cellId = s.cellId;
    if (!_cells.any((c) => c.id == cellId)) cellId = null;
    final titleCtrl = TextEditingController(text: s.title);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Modifier la responsabilité'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: type,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Type de responsabilité'),
                  items: _allowedTypes
                      .map((e) => DropdownMenuItem(value: e['value'], child: Text(e['label']!)))
                      .toList(),
                  onChanged: (v) => setLocal(() => type = v ?? type),
                ),
                if (_members.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: memberId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Responsable désigné'),
                    items: _members
                        .map((m) => DropdownMenuItem(
                              value: m.id,
                              child: Text('${m.fullName} (${m.memberCode})'),
                            ))
                        .toList(),
                    onChanged: (v) => setLocal(() => memberId = v ?? memberId),
                  ),
                ],
                if (type == 'departement' && _depts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: deptId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Département'),
                    items: _depts
                        .map((d) => DropdownMenuItem(value: d.id, child: Text(d.name)))
                        .toList(),
                    onChanged: (v) => setLocal(() => deptId = v),
                  ),
                ],
                if (_usesCells && type == 'cellule' && _cells.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: cellId,
                    isExpanded: true,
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
                  decoration: const InputDecoration(labelText: 'Intitulé'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        await _service.client!.from('responsibility_sessions').update({
          'responsibility_type': type,
          'responsible_membership_id': memberId,
          'title': titleCtrl.text.trim().isEmpty
              ? ResponsibilityTypes.label(type)
              : titleCtrl.text.trim(),
          'department_id': type == 'departement' ? deptId : null,
          'cell_id': (_usesCells && type == 'cellule') ? cellId : null,
        }).eq('id', s.id);
        if (mounted) showAppSnack(context, 'Responsabilité modifiée.');
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible de modifier cette responsabilité.',
            isError: true,
          );
        }
      }
    }
  }

  Future<void> _regenerateCode(ResponsibilitySessionModel s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Régénérer le code ?'),
        content: Text(
          'L\'ancien code (${s.sessionCode}) cessera de fonctionner pour « ${s.title} ».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Régénérer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final prefix = _prefixForType(s.responsibilityType);
    final newCode = '${widget.session.church.code}-$prefix-${_generateRandomSuffix()}';
    try {
      await _service.client!
          .from('responsibility_sessions')
          .update({'session_code': newCode})
          .eq('id', s.id);
      await Clipboard.setData(ClipboardData(text: newCode));
      if (mounted) showAppSnack(context, 'Nouveau code copié : $newCode');
      _load();
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Impossible de régénérer le code.', isError: true);
      }
    }
  }

  Future<void> _deleteResp(ResponsibilitySessionModel s) async {
    final ok = await _confirmDelete(
      title: 'Supprimer la responsabilité ?',
      message: 'Voulez-vous supprimer « ${s.title} » (${s.sessionCode}) ?',
    );
    if (!ok) return;
    try {
      await _service.client!
          .from('responsibility_sessions')
          .delete()
          .eq('id', s.id);
      if (mounted) showAppSnack(context, 'Responsabilité supprimée.');
      _load();
    } catch (_) {
      try {
        await _service.setResponsibilityActive(
          s.id,
          false,
          note: 'Désactivée lors de la suppression',
        );
        if (mounted) {
          showAppSnack(context, 'Liée à un historique : responsabilité désactivée.');
        }
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible de supprimer cette responsabilité.',
            isError: true,
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = <Tab>[
      const Tab(text: 'Départements'),
      if (_usesCells) Tab(text: widget.session.church.cellTerm),
      const Tab(text: 'Responsabilités'),
      if (_usesCells) Tab(text: 'Transferts (${_transfers.length})'),
    ];

    final views = <Widget>[
      // Départements
      RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.icon(
              onPressed: _createDept,
              icon: const Icon(Icons.add),
              label: const Text('Choisir / créer un département'),
            ),
            const SizedBox(height: 12),
            if (_depts.isEmpty)
              const EmptyStateView(
                icon: Icons.groups_outlined,
                title: 'Aucun département actif',
                subtitle: 'Appuyez ci-dessus pour choisir dans la liste prête ou en créer un.',
              )
            else
              ..._depts.map((d) => Card(
                    child: ListTile(
                      title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        (d.meetingDay ?? '').isNotEmpty
                            ? d.meetingDay!
                            : 'Réunion non définie',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Modifier',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _editDept(d),
                          ),
                          IconButton(
                            tooltip: 'Supprimer',
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () => _deleteDept(d),
                          ),
                        ],
                      ),
                    ),
                  )),
          ],
        ),
      ),

      // Cellules / Familles (si actif)
      if (_usesCells)
        RefreshIndicator(
          onRefresh: _load,
          child: ListView(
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
                  title: 'Aucune ${widget.session.church.cellTerm.toLowerCase()}',
                  subtitle: 'Créez autant de ${widget.session.church.cellTerm.toLowerCase()}s que nécessaire.',
                )
              else
                ..._cells.map((c) => Card(
                      child: ListTile(
                        title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(c.location ?? ''),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Modifier',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _editCell(c),
                            ),
                            IconButton(
                              tooltip: 'Supprimer',
                              icon: const Icon(Icons.delete_outline, color: Colors.red),
                              onPressed: () => _deleteCell(c),
                            ),
                          ],
                        ),
                      ),
                    )),
            ],
          ),
        ),

      // Responsabilités & Autres responsabilités
      RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.icon(
              onPressed: () => _assignResp(customMode: false),
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Créer une session responsabilité'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _assignResp(customMode: true),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Autres responsabilités'),
            ),
            const SizedBox(height: 12),
            ..._sessions.map((s) {
              final holder = (s.responsibleName ?? '').isNotEmpty
                  ? s.responsibleName!
                  : _memberNameById(s.responsibleMembershipId);
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(ResponsibilityTypes.icon(s.responsibilityType)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  holder.isNotEmpty
                                      ? '${s.sessionCode} • $holder'
                                      : s.sessionCode,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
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
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        children: [
                          TextButton.icon(
                            onPressed: () => _editResp(s),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Modifier'),
                          ),
                          TextButton.icon(
                            onPressed: () => _regenerateCode(s),
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('Code'),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: Colors.red),
                            onPressed: () => _deleteResp(s),
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: const Text('Supprimer'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),

      // Transferts (si cellules actives)
      if (_usesCells)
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
                            icon: const Icon(Icons.close, color: Colors.red),
                            onPressed: () async {
                              await _service.approveCellTransfer(
                                t['id'].toString(),
                                false,
                              );
                              _load();
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.check, color: Colors.green),
                            onPressed: () async {
                              await _service.approveCellTransfer(
                                t['id'].toString(),
                                true,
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
    ];

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Organisation & Nominations'),
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            isScrollable: true,
            tabs: tabs,
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(children: views),
      ),
    );
  }
}
