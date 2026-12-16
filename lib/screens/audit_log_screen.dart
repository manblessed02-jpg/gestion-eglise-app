import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class AuditLogScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const AuditLogScreen({super.key, required this.session});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  final _service = SupabaseService();
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _service.fetchAuditLogs(widget.session.church.id);
      if (!mounted) return;
      setState(() {
        _logs = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Journal d\'audit')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _logs.isEmpty
              ? const EmptyStateView(icon: Icons.history_edu_outlined, title: 'Aucune opération tracée', subtitle: 'Les actions sensibles s\'afficheront ici.')
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _logs.length,
                  itemBuilder: (ctx, i) {
                    final l = _logs[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.verified_user_outlined),
                        title: Text(l['action']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('Périmètre : ${l['scope'] ?? '-'} • ${l['created_at']?.toString().substring(0, 16) ?? ''}'),
                      ),
                    );
                  },
                ),
    );
  }
}
