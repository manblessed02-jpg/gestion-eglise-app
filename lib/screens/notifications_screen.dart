import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class NotificationsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const NotificationsScreen({super.key, required this.session});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _service = SupabaseService();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _service.fetchNotifications(widget.session.church.id);
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const EmptyStateView(
                  icon: Icons.notifications_none,
                  title: 'Aucune notification',
                  subtitle: 'Annonces, plannings, rapports, absences et suivis s\'affichent ici.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _items.length,
                  itemBuilder: (ctx, i) {
                    final n = _items[i];
                    final isRead = n['is_read'] == true;
                    return Card(
                      color: isRead ? Colors.white : Colors.teal.shade50,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(Icons.notifications, color: isRead ? Colors.grey : Colors.teal),
                        title: Text(n['title']?.toString() ?? '', style: TextStyle(fontWeight: isRead ? FontWeight.normal : FontWeight.bold)),
                        subtitle: Text(n['body']?.toString() ?? ''),
                        onTap: () async {
                          await _service.markNotificationRead(n['id'].toString());
                          _load();
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
