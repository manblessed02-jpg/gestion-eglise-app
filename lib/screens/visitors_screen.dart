import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/messaging_service.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

typedef _JsonMap = Map<String, dynamic>;

class VisitorsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const VisitorsScreen({super.key, required this.session});

  @override
  State<VisitorsScreen> createState() => _VisitorsScreenState();
}

class _VisitorsScreenState extends State<VisitorsScreen> {
  final _service = SupabaseService();
  List<VisitorModel> _visitors = [];
  List<_JsonMap> _regulars = [];
  List<CellModel> _cells = [];
  bool _loading = true;

  bool get _usesCells => widget.session.church.usesCells;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        _service
            .fetchVisitors(widget.session.church.id)
            .timeout(const Duration(seconds: 10)),
        _service
            .fetchRegularVisitors(widget.session.church.id)
            .timeout(const Duration(seconds: 10)),
        _usesCells
            ? _service
                .fetchCells(widget.session.church.id)
                .timeout(const Duration(seconds: 10))
            : Future.value(<CellModel>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _visitors = res[0] as List<VisitorModel>;
        _regulars = res[1] as List<_JsonMap>;
        _cells = res[2] as List<CellModel>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _sendFollowupReportOneClick() async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final activeVisitors =
        _visitors.where((v) => v.status != 'converted').toList();
    final convertedCount = _visitors.length - activeVisitors.length;
    try {
      await _service.submitReport(
        churchId: widget.session.church.id,
        reportType: 'followup',
        reportDate: today,
        subject: 'Rapport de suivi des nouveaux venus — $today',
        location: widget.session.church.name,
        participantsCount: activeVisitors.length,
        summary:
            'Nouveaux en suivi actif : ${activeVisitors.length}\n'
            '• Réguliers à inscrire (signal 2 mois) : ${_regulars.length}\n'
            '• Déjà officialisés en membre : $convertedCount',
        observations:
            'Transmis en 1 clic par ${widget.session.currentMember.fullName}.',
      );
      if (mounted) {
        showAppSnack(context, 'Rapport de suivi envoyé au pasteur.');
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Impossible d\'envoyer le rapport.', isError: true);
      }
    }
  }

  Future<void> _addVisitor() async {
    final firstCtrl = TextEditingController();
    final lastCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final invitedCtrl = TextEditingController();
    final quarterCtrl = TextEditingController();
    final profCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouveau visiteur (sans matricule)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: firstCtrl,
                decoration: const InputDecoration(labelText: 'Prénoms *'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: lastCtrl,
                decoration: const InputDecoration(labelText: 'Nom *'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Téléphone'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: invitedCtrl,
                decoration: const InputDecoration(labelText: 'Invité par'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: quarterCtrl,
                decoration: const InputDecoration(labelText: 'Quartier'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: profCtrl,
                decoration: const InputDecoration(labelText: 'Fonction / métier'),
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
    );
    if (ok == true &&
        firstCtrl.text.trim().isNotEmpty &&
        lastCtrl.text.trim().isNotEmpty) {
      await _service.addVisitor(
        churchId: widget.session.church.id,
        firstName: firstCtrl.text,
        lastName: lastCtrl.text,
        phone: phoneCtrl.text,
        invitedBy: invitedCtrl.text,
        quarter: quarterCtrl.text,
        profession: profCtrl.text,
        firstVisitDate: DateFormat('yyyy-MM-dd').format(DateTime.now()),
      );
      if (mounted) {
        showAppSnack(context, 'Nouveau ajouté au suivi (aucun matricule généré).');
      }
      _load();
    }
  }

  Future<void> _convert(VisitorModel v) async {
    if (!_usesCells || _cells.isEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Officialiser en membre'),
          content: Text(
            'Convertir ${v.fullName} en membre officiel ? '
            'Il obtiendra son matricule et quittera automatiquement la liste des nouveaux.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Convertir'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      try {
        final res = await _service.registerMemberSafe(
          churchId: widget.session.church.id,
          firstName: v.firstName,
          lastName: v.lastName,
          phone: v.phone,
          addressQuarter: v.addressQuarter,
          commune: v.commune,
          maritalStatus: v.maritalStatus,
          profession: v.profession,
        );
        if (res['status'] == 'duplicate') {
          if (mounted) {
            showAppSnack(
              context,
              res['message']?.toString() ?? 'Doublon détecté.',
              isError: true,
            );
          }
          return;
        }
        await _service.client!
            .from('visitors')
            .update({'status': 'converted'})
            .eq('id', v.id);
        if (mounted) {
          showAppSnack(
            context,
            'Inscrit officiellement ! Matricule : ${res['member_code']}',
          );
        }
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible de convertir ce visiteur.',
            isError: true,
          );
        }
      }
      return;
    }

    String selectedCell = _cells.first.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Officialiser en membre'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Convertir ${v.fullName} en membre officiel ? '
                'Il recevra son matricule et sera retiré automatiquement de la liste des nouveaux.',
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedCell,
                decoration: InputDecoration(
                  labelText: widget.session.church.cellTerm,
                ),
                items: _cells
                    .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                    .toList(),
                onChanged: (val) => setLocal(() => selectedCell = val ?? selectedCell),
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
              child: const Text('Convertir'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        final res = await _service.convertVisitorToMember(v.id, selectedCell);
        if (mounted) {
          showAppSnack(
            context,
            'Inscrit officiellement ! Matricule : ${res['member_code']}',
          );
        }
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible de convertir ce visiteur.',
            isError: true,
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canRemind = widget.session.canSendFollowupReminders;
    final canConvert = widget.session.isPastor || widget.session.isCellLeader;
    // Dès qu'un visiteur est validé comme membre, il disparaît de la liste active des nouveaux.
    final activeVisitors =
        _visitors.where((v) => v.status != 'converted').toList();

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
            const Expanded(
              child: Text('Suivi des nouveaux venus', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          if (!widget.session.isPastor)
            IconButton(
              tooltip: 'Envoyer le rapport au pasteur (1 clic)',
              icon: const Icon(Icons.send),
              onPressed: _sendFollowupReportOneClick,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_regulars.isNotEmpty) ...[
                    Card(
                      color: Colors.amber.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(children: [
                              Icon(Icons.notifications_active, color: Colors.deepOrange),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Signal 2 mois — À inscrire par les responsables de cellule',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ]),
                            const SizedBox(height: 6),
                            ..._regulars.map((r) => Text(
                                  '• ${r['full_name']} (${r['recent_presences']}/${r['recent_meetings']} présences)',
                                )),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (activeVisitors.isEmpty)
                    const EmptyStateView(
                      icon: Icons.person_add_alt_1_outlined,
                      title: 'Aucun nouveau en suivi actif',
                      subtitle:
                          'Les nouveaux officialisés en membre quittent automatiquement cette liste.',
                    )
                  else
                    ...activeVisitors.map((v) => Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        v.fullName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ),
                                    const StatusBadge(
                                      text: 'En suivi',
                                      color: Colors.orange,
                                    ),
                                  ],
                                ),
                                Text(
                                  '1ère visite : ${v.firstVisitDate} • ${v.phone ?? 'Sans téléphone'}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    ActionChip(
                                      label: const Text('P'),
                                      onPressed: () async {
                                        await _service.logVisitorFollowup(
                                          churchId: widget.session.church.id,
                                          visitorId: v.id,
                                          date: DateFormat('yyyy-MM-dd')
                                              .format(DateTime.now()),
                                          status: 'P',
                                        );
                                        if (context.mounted) {
                                          showAppSnack(
                                            context,
                                            '${v.fullName} marqué Présent.',
                                          );
                                        }
                                        _load();
                                      },
                                    ),
                                    ActionChip(
                                      label: const Text('A'),
                                      onPressed: () async {
                                        await _service.logVisitorFollowup(
                                          churchId: widget.session.church.id,
                                          visitorId: v.id,
                                          date: DateFormat('yyyy-MM-dd')
                                              .format(DateTime.now()),
                                          status: 'A',
                                        );
                                        if (context.mounted) {
                                          showAppSnack(
                                            context,
                                            '${v.fullName} marqué Absent.',
                                          );
                                        }
                                        _load();
                                      },
                                    ),
                                    if (canRemind && (v.phone ?? '').isNotEmpty) ...[
                                      ActionChip(
                                        avatar: const Icon(Icons.chat, size: 16),
                                        label: const Text('WhatsApp'),
                                        onPressed: () => MessagingService.openWhatsApp(
                                          v.phone!,
                                          'Bonjour ${v.fullName}, toute l\'équipe de ${widget.session.church.name} a été ravie de vous accueillir !',
                                        ),
                                      ),
                                      ActionChip(
                                        avatar: const Icon(Icons.sms, size: 16),
                                        label: const Text('SMS'),
                                        onPressed: () => MessagingService.openSms(
                                          v.phone!,
                                          'Bonjour ${v.fullName}, merci pour votre visite à ${widget.session.church.name}.',
                                        ),
                                      ),
                                    ],
                                    if (canConvert)
                                      ActionChip(
                                        avatar: const Icon(Icons.verified, size: 16),
                                        label: const Text('Officialiser'),
                                        onPressed: () => _convert(v),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addVisitor,
        icon: const Icon(Icons.person_add),
        label: const Text('Nouveau visiteur'),
      ),
    );
  }
}
