import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

typedef _JsonMap = Map<String, dynamic>;

class PlanningScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const PlanningScreen({super.key, required this.session});

  @override
  State<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends State<PlanningScreen> {
  final _service = SupabaseService();
  List<_JsonMap> _plannings = [];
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
        _service
            .fetchPlannings(widget.session.church.id)
            .timeout(const Duration(seconds: 10)),
        _service
            .fetchMembers(widget.session.church.id)
            .timeout(const Duration(seconds: 10)),
      ]);
      if (!mounted) return;
      setState(() {
        _plannings = res[0] as List<_JsonMap>;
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

  MembershipModel? _findMember(String? id) {
    if (id == null) return null;
    for (final m in _members) {
      if (m.id == id) return m;
    }
    return null;
  }

  Future<void> _notifyParticipants({
    required String serviceDate,
    required String serviceTitle,
    String? leaderId,
    String? preacherId,
  }) async {
    final leader = _findMember(leaderId);
    final preacher = _findMember(preacherId);
    final targets = <String>{};
    if (leader?.userId != null && leader!.userId!.isNotEmpty) {
      targets.add(leader.userId!);
    }
    if (preacher?.userId != null && preacher!.userId!.isNotEmpty) {
      targets.add(preacher.userId!);
    }
    for (final uid in targets) {
      try {
        await _service.client!.from('notifications').insert({
          'church_id': widget.session.church.id,
          'user_id': uid,
          'title': 'Planning publié : $serviceTitle',
          'body':
              'Date : $serviceDate • Dirigeant : ${_memberName(leaderId)} • Prédicateur : ${_memberName(preacherId)}',
        });
      } catch (_) {
        // Ne bloque pas la publication si une notification échoue.
      }
    }
  }

  Future<void> _add() async {
    final titleCtrl = TextEditingController(text: 'Culte principal');
    final dateCtrl = TextEditingController(
      text: DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
    String? leaderId;
    String? preacherId;
    bool notifyNow = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Nouvelle programmation'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: dateCtrl,
                  decoration: const InputDecoration(labelText: 'Date (AAAA-MM-JJ)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Culte / activité'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: leaderId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Dirigeant'),
                  items: _members
                      .map((m) => DropdownMenuItem(
                            value: m.id,
                            child: Text(m.fullName),
                          ))
                      .toList(),
                  onChanged: (v) => setLocal(() => leaderId = v),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: preacherId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Prédicateur'),
                  items: _members
                      .map((m) => DropdownMenuItem(
                            value: m.id,
                            child: Text(m.fullName),
                          ))
                      .toList(),
                  onChanged: (v) => setLocal(() => preacherId = v),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Notifier les personnes nommées',
                    style: TextStyle(fontSize: 13),
                  ),
                  value: notifyNow,
                  onChanged: (v) => setLocal(() => notifyNow = v ?? true),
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
              child: const Text('Publier'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        await _service.createPlanning(
          churchId: widget.session.church.id,
          serviceDate: dateCtrl.text.trim(),
          serviceTitle: titleCtrl.text,
          leaderMembershipId: leaderId,
          preacherMembershipId: preacherId,
        );
        if (notifyNow) {
          await _notifyParticipants(
            serviceDate: dateCtrl.text.trim(),
            serviceTitle: titleCtrl.text.trim(),
            leaderId: leaderId,
            preacherId: preacherId,
          );
        }
        if (mounted) {
          showAppSnack(
            context,
            notifyNow
                ? 'Planning publié et intervenants notifiés.'
                : 'Planning enregistré.',
          );
        }
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible de publier le planning.',
            isError: true,
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
              child: Text('Planning des cultes', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _plannings.isEmpty
              ? const EmptyStateView(
                  icon: Icons.calendar_month_outlined,
                  title: 'Aucun planning',
                  subtitle:
                      'Programmez les cultes : Date | Dirigeant | Prédicateur.',
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(16),
                  child: DataTable(
                    columns: const [
                      DataColumn(
                        label: Text('Date', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      DataColumn(
                        label: Text(
                          'Dirigeant',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      DataColumn(
                        label: Text(
                          'Prédicateur',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                    rows: _plannings.map((p) {
                      return DataRow(cells: [
                        DataCell(Text(p['service_date']?.toString() ?? '-')),
                        DataCell(
                          Text(_memberName(p['leader_membership_id'] as String?)),
                        ),
                        DataCell(
                          Text(_memberName(p['preacher_membership_id'] as String?)),
                        ),
                      ]);
                    }).toList(),
                  ),
                ),
      floatingActionButton: widget.session.canManageAnnouncementsAndPlanning
          ? FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.publish),
              label: const Text('Publier'),
            )
          : null,
    );
  }
}
