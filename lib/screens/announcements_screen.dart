import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

typedef _JsonMap = Map<String, dynamic>;

class AnnouncementsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const AnnouncementsScreen({super.key, required this.session});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  final _service = SupabaseService();
  List<_JsonMap> _items = [];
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
      final rows = await _service
          .fetchAnnouncements(widget.session.church.id)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isExpired(_JsonMap a) {
    if (a['archived'] == true) return true;
    final exp = a['expires_at'] as String?;
    if (exp == null || exp.isEmpty) return false;
    final dt = DateTime.tryParse(exp);
    return dt != null && dt.isBefore(DateTime.now());
  }

  String _formatDateTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    return DateFormat('dd/MM/yyyy à HH:mm').format(dt);
  }

  Future<void> _openEditor({_JsonMap? existing}) async {
    final isEdit = existing != null;
    final titleCtrl = TextEditingController(
      text: isEdit ? (existing['title']?.toString() ?? '') : '',
    );
    final bodyCtrl = TextEditingController(
      text: isEdit ? (existing['body']?.toString() ?? '') : '',
    );
    String priority = isEdit
        ? (existing['priority']?.toString() ?? 'normal')
        : 'normal';

    DateTime selectedDt = DateTime.now().add(const Duration(days: 3));
    if (isEdit) {
      final parsed = DateTime.tryParse(existing['expires_at']?.toString() ?? '');
      if (parsed != null) selectedDt = parsed.toLocal();
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(isEdit ? 'Modifier l\'annonce' : 'Nouvelle annonce'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Titre *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Contenu *'),
                ),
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
                const SizedBox(height: 12),
                const Text(
                  'Fin / heure de l\'activité (archivage auto) :',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text(DateFormat('dd/MM/yyyy à HH:mm').format(selectedDt)),
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: ctx,
                      initialDate: selectedDt,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2035),
                    );
                    if (date == null || !ctx.mounted) return;
                    final time = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(selectedDt),
                    );
                    if (time == null) return;
                    setLocal(() {
                      selectedDt = DateTime(
                        date.year,
                        date.month,
                        date.day,
                        time.hour,
                        time.minute,
                      );
                    });
                  },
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
              child: Text(isEdit ? 'Enregistrer' : 'Publier'),
            ),
          ],
        ),
      ),
    );

    if (ok == true &&
        titleCtrl.text.trim().isNotEmpty &&
        bodyCtrl.text.trim().isNotEmpty) {
      try {
        if (isEdit) {
          await _service.client!.from('announcements').update({
            'title': titleCtrl.text.trim(),
            'body': bodyCtrl.text.trim(),
            'priority': priority,
            'expires_at': selectedDt.toUtc().toIso8601String(),
          }).eq('id', existing['id'].toString());
          if (mounted) showAppSnack(context, 'Annonce modifiée.');
        } else {
          await _service.createAnnouncement(
            churchId: widget.session.church.id,
            title: titleCtrl.text,
            body: bodyCtrl.text,
            priority: priority,
            expiresAt: selectedDt.toUtc().toIso8601String(),
          );
          if (mounted) showAppSnack(context, 'Annonce publiée.');
        }
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible d\'enregistrer l\'annonce.',
            isError: true,
          );
        }
      }
    }
  }

  Future<void> _delete(_JsonMap a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette annonce ?'),
        content: Text('Voulez-vous supprimer « ${a['title'] ?? ''} » ?'),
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
    if (ok != true) return;
    try {
      await _service.client!
          .from('announcements')
          .delete()
          .eq('id', a['id'].toString());
      if (mounted) showAppSnack(context, 'Annonce supprimée.');
      _load();
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Impossible de supprimer l\'annonce.',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible =
        _items.where((a) => _showArchived ? _isExpired(a) : !_isExpired(a)).toList();
    final canManage = widget.session.canManageAnnouncementsAndPlanning;

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                ChurchLogoAvatar(
                  logoUrl: widget.session.church.logoUrl,
                  initials: widget.session.church.initials,
                  color: Colors.teal,
                  radius: 16,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Actives')),
                      ButtonSegment(value: true, label: Text('Archivées')),
                    ],
                    selected: {_showArchived},
                    onSelectionChanged: (s) => setState(() => _showArchived = s.first),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.campaign_outlined,
                        title: 'Aucune annonce',
                        subtitle:
                            'Chaque annonce s\'archive automatiquement après la date et l\'heure de l\'activité.',
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: visible.length,
                          itemBuilder: (ctx, i) {
                            final a = visible[i];
                            final important = a['priority'] == 'important';
                            final expLabel = _formatDateTime(a['expires_at']?.toString());
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          important
                                              ? Icons.priority_high
                                              : Icons.campaign_outlined,
                                          color: important ? Colors.red : Colors.teal,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            a['title']?.toString() ?? '',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(a['body']?.toString() ?? ''),
                                    if (expLabel.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        _isExpired(a)
                                            ? 'Archivée automatiquement (prévue le $expLabel)'
                                            : 'Activité prévue : $expLabel',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                    if (canManage) ...[
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 4,
                                        children: [
                                          TextButton.icon(
                                            onPressed: () => _openEditor(existing: a),
                                            icon: const Icon(Icons.edit_outlined, size: 18),
                                            label: const Text('Modifier'),
                                          ),
                                          TextButton.icon(
                                            style: TextButton.styleFrom(
                                              foregroundColor: Colors.red,
                                            ),
                                            onPressed: () => _delete(a),
                                            icon: const Icon(Icons.delete_outline, size: 18),
                                            label: const Text('Supprimer'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('Publier'),
            )
          : null,
    );
  }
}
