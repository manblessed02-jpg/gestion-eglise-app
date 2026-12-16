import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class AnnouncementsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const AnnouncementsScreen({super.key, required this.session});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  final _service = SupabaseService();
  List<Map<String, dynamic>> _items = [];
  bool _showArchived = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _service.fetchAnnouncements(widget.session.church.id);
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isExpired(Map<String, dynamic> a) {
    if (a['archived'] == true) return true;
    final exp = a['expires_at'] as String?;
    if (exp == null || exp.isEmpty) return false;
    final dt = DateTime.tryParse(exp);
    return dt != null && dt.isBefore(DateTime.now());
  }

  Future<void> _create() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String priority = 'normal';
    int expireDays = 14;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Nouvelle annonce'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Titre *')),
              const SizedBox(height: 8),
              TextField(controller: bodyCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Contenu *')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: priority,
                decoration: const InputDecoration(labelText: 'Priorité'),
                items: const [
                  DropdownMenuItem(value: 'normal', child: Text('Normale')),
                  DropdownMenuItem(value: 'important', child: Text('Importante')),
                ],
                onChanged: (v) => setLocal(() => priority = v ?? 'normal'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: expireDays,
                decoration: const InputDecoration(labelText: 'Archivage automatique'),
                items: const [
                  DropdownMenuItem(value: 7, child: Text('Après 7 jours')),
                  DropdownMenuItem(value: 14, child: Text('Après 14 jours')),
                  DropdownMenuItem(value: 30, child: Text('Après 30 jours')),
                ],
                onChanged: (v) => setLocal(() => expireDays = v ?? 14),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publier')),
          ],
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty && bodyCtrl.text.trim().isNotEmpty) {
      await _service.createAnnouncement(
        churchId: widget.session.church.id,
        title: titleCtrl.text,
        body: bodyCtrl.text,
        priority: priority,
        expiresAt: DateTime.now().add(Duration(days: expireDays)).toIso8601String(),
      );
      if (mounted) showAppSnack(context, 'Annonce publiée.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _items.where((a) => _showArchived ? _isExpired(a) : !_isExpired(a)).toList();
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Actives')),
                ButtonSegment(value: true, label: Text('Archivées')),
              ],
              selected: {_showArchived},
              onSelectionChanged: (s) => setState(() => _showArchived = s.first),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? const EmptyStateView(icon: Icons.campaign_outlined, title: 'Aucune annonce', subtitle: 'Les annonces expirées basculent automatiquement dans les archives.')
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: visible.length,
                        itemBuilder: (ctx, i) {
                          final a = visible[i];
                          final important = a['priority'] == 'important';
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: Icon(important ? Icons.priority_high : Icons.campaign_outlined, color: important ? Colors.red : Colors.teal),
                              title: Text(a['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(a['body']?.toString() ?? ''),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: widget.session.canManageAnnouncementsAndPlanning
          ? FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('Publier'))
          : null,
    );
  }
}
