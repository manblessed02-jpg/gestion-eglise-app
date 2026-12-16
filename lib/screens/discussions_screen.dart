import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class DiscussionsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const DiscussionsScreen({super.key, required this.session});

  @override
  State<DiscussionsScreen> createState() => _DiscussionsScreenState();
}

class _DiscussionsScreenState extends State<DiscussionsScreen> {
  final _service = SupabaseService();
  List<Map<String, dynamic>> _conversations = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _service.fetchConversations(widget.session.church.id);
      if (!mounted) return;
      setState(() {
        _conversations = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_conversations.isEmpty) {
      return const EmptyStateView(
        icon: Icons.forum_outlined,
        title: 'Aucune discussion disponible',
        subtitle: 'Les espaces de discussion autorisés de votre Église apparaîtront ici.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _conversations.length,
      itemBuilder: (ctx, i) {
        final c = _conversations[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.chat_bubble_outline)),
            title: Text(c['title']?.toString() ?? 'Discussion', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('Espace : ${c['scope_type']}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _ChatRoomScreen(
                  session: widget.session,
                  conversationId: c['id'].toString(),
                  title: c['title']?.toString() ?? 'Discussion',
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChatRoomScreen extends StatefulWidget {
  final ActiveSessionContext session;
  final String conversationId;
  final String title;
  const _ChatRoomScreen({required this.session, required this.conversationId, required this.title});

  @override
  State<_ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<_ChatRoomScreen> {
  final _service = SupabaseService();
  final _msgCtrl = TextEditingController();
  final _linkCtrl = TextEditingController();

  Future<void> _send() async {
    if (_msgCtrl.text.trim().isEmpty && _linkCtrl.text.trim().isEmpty) return;
    final link = _linkCtrl.text.trim();
    String? linkType;
    if (link.contains('youtube.com') || link.contains('youtu.be')) {
      linkType = 'youtube';
    } else if (link.contains('drive.google.com')) {
      linkType = 'drive';
    } else if (link.isNotEmpty) {
      linkType = 'other';
    }
    await _service.sendMessage(
      churchId: widget.session.church.id,
      conversationId: widget.conversationId,
      senderName: widget.session.currentMember.fullName,
      body: _msgCtrl.text,
      linkUrl: link.isEmpty ? null : link,
      linkType: linkType,
    );
    _msgCtrl.clear();
    _linkCtrl.clear();
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myUid = _service.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _service.streamMessages(widget.conversationId),
              builder: (ctx, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final msgs = snap.data!;
                if (msgs.isEmpty) {
                  return const EmptyStateView(icon: Icons.chat, title: 'Aucun message', subtitle: 'Lancez la conversation ou partagez un lien YouTube / Drive.');
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: msgs.length,
                  itemBuilder: (ctx, i) {
                    final m = msgs[i];
                    final isMe = m['sender_user_id'] == myUid;
                    final link = m['link_url'] as String?;
                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        constraints: const BoxConstraints(maxWidth: 290),
                        decoration: BoxDecoration(
                          color: isMe ? Colors.teal.shade100 : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m['sender_name']?.toString() ?? '', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            if ((m['body'] ?? '').toString().isNotEmpty) Text(m['body'].toString()),
                            if (link != null && link.isNotEmpty)
                              TextButton.icon(
                                onPressed: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
                                icon: const Icon(Icons.link, size: 16),
                                label: Text(m['link_type'] == 'youtube' ? 'Ouvrir YouTube' : 'Ouvrir le lien'),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _msgCtrl,
                        decoration: const InputDecoration(hintText: 'Écrire un message...'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(onPressed: _send, icon: const Icon(Icons.send)),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _linkCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Lien YouTube / Drive / vidéo (optionnel)',
                    prefixIcon: Icon(Icons.link),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
