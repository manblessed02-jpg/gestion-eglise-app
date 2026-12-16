import 'package:flutter/material.dart';
import '../core/constants.dart';
import '../models/models.dart';
import '../services/pdf_service.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class MemberDirectoryScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const MemberDirectoryScreen({super.key, required this.session});

  @override
  State<MemberDirectoryScreen> createState() => _MemberDirectoryScreenState();
}

class _MemberDirectoryScreenState extends State<MemberDirectoryScreen> {
  final _service = SupabaseService();
  final _searchCtrl = TextEditingController();
  List<MembershipModel> _members = [];
  List<CellModel> _cells = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _service.fetchMembers(widget.session.church.id),
        _service.fetchCells(widget.session.church.id),
      ]);
      if (!mounted) return;
      setState(() {
        _members = results[0] as List<MembershipModel>;
        _cells = results[1] as List<CellModel>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showAppSnack(context, 'Erreur chargement : $e', isError: true);
    }
  }

  List<MembershipModel> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _members;
    return _members.where((m) {
      return m.fullName.toLowerCase().contains(q) ||
          m.memberCode.toLowerCase().contains(q) ||
          (m.phone ?? '').toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openAddMemberDialog() async {
    final firstNameCtrl = TextEditingController();
    final lastNameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final quarterCtrl = TextEditingController();
    final communeCtrl = TextEditingController();
    final professionCtrl = TextEditingController();
    String gender = 'H';
    String? cellId;
    bool consent = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Enregistrer un membre'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: firstNameCtrl, decoration: const InputDecoration(labelText: 'Prénoms *')),
                const SizedBox(height: 8),
                TextField(controller: lastNameCtrl, decoration: const InputDecoration(labelText: 'Nom *')),
                const SizedBox(height: 8),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Téléphone')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: gender,
                  decoration: const InputDecoration(labelText: 'Sexe'),
                  items: const [
                    DropdownMenuItem(value: 'H', child: Text('Homme')),
                    DropdownMenuItem(value: 'F', child: Text('Femme')),
                  ],
                  onChanged: (v) => setLocal(() => gender = v ?? 'H'),
                ),
                const SizedBox(height: 8),
                if (_cells.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: cellId,
                    decoration: InputDecoration(labelText: widget.session.church.cellTerm),
                    items: _cells.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                    onChanged: (v) => setLocal(() => cellId = v),
                  ),
                const SizedBox(height: 8),
                TextField(controller: quarterCtrl, decoration: const InputDecoration(labelText: 'Quartier')),
                const SizedBox(height: 8),
                TextField(controller: communeCtrl, decoration: const InputDecoration(labelText: 'Commune')),
                const SizedBox(height: 8),
                TextField(controller: professionCtrl, decoration: const InputDecoration(labelText: 'Fonction / métier')),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Consentement informations facultatives', style: TextStyle(fontSize: 12.5)),
                  value: consent,
                  onChanged: (v) => setLocal(() => consent = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;
    try {
      final res = await _service.registerMemberSafe(
        churchId: widget.session.church.id,
        firstName: firstNameCtrl.text,
        lastName: lastNameCtrl.text,
        phone: phoneCtrl.text,
        gender: gender,
        addressQuarter: quarterCtrl.text,
        commune: communeCtrl.text,
        profession: professionCtrl.text,
        consent: consent,
        cellId: cellId,
      );
      if (!mounted) return;
      if (res['status'] == 'duplicate') {
        showAppSnack(context, res['message']?.toString() ?? 'Doublon détecté.', isError: true);
      } else {
        showAppSnack(context, 'Membre créé — Matricule : ${res['member_code']}');
      }
      _load();
    } catch (e) {
      if (mounted) showAppSnack(context, 'Erreur : $e', isError: true);
    }
  }

  Future<void> _openMemberDetails(MembershipModel m) async {
    final noteCtrl = TextEditingController();
    List<Map<String, dynamic>> notes = [];
    if (widget.session.canAccessPastoralNotes) {
      try {
        notes = await _service.fetchPastoralNotes(widget.session.church.id, m.id);
      } catch (_) {}
    }

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(m.fullName, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              StatusBadge(text: '${m.memberCode} • ${RoleCodes.label(m.roleCode)}', color: Colors.teal),
              const SizedBox(height: 12),
              if (m.phone != null) Text('Téléphone : ${m.phone}'),
              if (m.commune != null || m.addressQuarter != null)
                Text('Localisation : ${[m.addressQuarter, m.commune].where((e) => (e ?? '').isNotEmpty).join(', ')}'),
              if (m.profession != null) Text('Profession : ${m.profession}'),
              if (_cells.isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.swap_horiz),
                  label: Text('Demander un transfert de ${widget.session.church.cellTerm}'),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _requestTransfer(m);
                  },
                ),
              ],
              if (widget.session.canAccessPastoralNotes) ...[
                const SizedBox(height: 16),
                const Text('Notes pastorales confidentielles (Pasteur uniquement)', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ...notes.map((n) => Card(
                      color: Colors.amber.shade50,
                      child: ListTile(
                        dense: true,
                        title: Text(n['note']?.toString() ?? ''),
                        subtitle: Text(n['created_at']?.toString().substring(0, 10) ?? ''),
                      ),
                    )),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'Ajouter une note confidentielle'),
                  maxLines: 2,
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () async {
                    if (noteCtrl.text.trim().isEmpty) return;
                    try {
                      await _service.addPastoralNote(widget.session.church.id, m.id, noteCtrl.text);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) showAppSnack(context, 'Note pastorale enregistrée.');
                    } catch (e) {
                      if (mounted) showAppSnack(context, 'Erreur : $e', isError: true);
                    }
                  },
                  child: const Text('Enregistrer la note'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _requestTransfer(MembershipModel m) async {
    String? targetCellId = _cells.isNotEmpty ? _cells.first.id : null;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Transfert de ${widget.session.church.cellTerm}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Membre : ${m.fullName}\nLe pasteur doit autoriser ce transfert.'),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: targetCellId,
                decoration: InputDecoration(labelText: 'Nouvelle ${widget.session.church.cellTerm}'),
                items: _cells.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                onChanged: (v) => setLocal(() => targetCellId = v),
              ),
              const SizedBox(height: 8),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Motif')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer la demande')),
          ],
        ),
      ),
    );
    if (ok == true && targetCellId != null) {
      try {
        await _service.requestCellTransfer(
          churchId: widget.session.church.id,
          membershipId: m.id,
          toCellId: targetCellId!,
          reason: reasonCtrl.text,
        );
        if (mounted) showAppSnack(context, 'Demande de transfert transmise au pasteur.');
      } catch (e) {
        if (mounted) showAppSnack(context, 'Erreur : $e', isError: true);
      }
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = widget.session.isPastor || widget.session.isSecretary || widget.session.isCellLeader || widget.session.isDeptLeader;
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Rechercher nom, matricule ou téléphone',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Exporter en PDF',
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  onPressed: () => PdfService.shareMembersList(
                    church: widget.session.church,
                    members: _filtered,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _filtered.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.people_outline,
                        title: 'Aucun membre trouvé',
                        subtitle: 'Ajoutez un membre ou modifiez votre recherche.',
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _filtered.length,
                        itemBuilder: (ctx, i) {
                          final m = _filtered[i];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(child: Text(m.fullName.isNotEmpty ? m.fullName[0].toUpperCase() : '?')),
                              title: Text(m.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text('${m.memberCode} • ${RoleCodes.label(m.roleCode)}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _openMemberDetails(m),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: canAdd
          ? FloatingActionButton.extended(
              onPressed: _openAddMemberDialog,
              icon: const Icon(Icons.person_add),
              label: const Text('Nouveau'),
            )
          : null,
    );
  }
}
