import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

typedef _JsonMap = Map<String, dynamic>;

const Duration _voiceRetentionDuration = Duration(hours: 48);

class DiscussionsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const DiscussionsScreen({super.key, required this.session});

  @override
  State<DiscussionsScreen> createState() => _DiscussionsScreenState();
}

class _DiscussionsScreenState extends State<DiscussionsScreen> {
  final _service = SupabaseService();
  List<_JsonMap> _conversations = [];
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
          .fetchConversations(widget.session.church.id)
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      setState(() {
        _conversations = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _scopeLabel(String? scopeType) {
    switch (scopeType) {
      case 'cell':
        return widget.session.church.cellTerm;
      case 'global':
      case 'all':
        return 'Toute l\'Église';
      case 'department':
        return 'Département';
      case 'leaders':
        return 'Responsables';
      default:
        return scopeType ?? 'Général';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_conversations.isEmpty) {
      return const EmptyStateView(
        icon: Icons.forum_outlined,
        title: 'Aucune discussion disponible',
        subtitle:
            'Les espaces de discussion autorisés de votre Église apparaîtront ici.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _conversations.length,
        itemBuilder: (ctx, i) {
          final c = _conversations[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: ChurchLogoAvatar(
                logoUrl: widget.session.church.logoUrl,
                initials: widget.session.church.initials,
                color: Theme.of(context).colorScheme.primary,
                radius: 22,
              ),
              title: Text(
                c['title']?.toString() ?? 'Discussion',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle:
                  Text('Espace : ${_scopeLabel(c['scope_type']?.toString())}'),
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
      ),
    );
  }
}

class _ChatRoomScreen extends StatefulWidget {
  final ActiveSessionContext session;
  final String conversationId;
  final String title;
  const _ChatRoomScreen({
    required this.session,
    required this.conversationId,
    required this.title,
  });

  @override
  State<_ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<_ChatRoomScreen> {
  final _service = SupabaseService();
  final _msgCtrl = TextEditingController();
  final _linkCtrl = TextEditingController();
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  final Set<String> _cleanupAttempted = {};

  bool _isRecording = false;
  bool _isUploadingVoice = false;
  bool _showLinkField = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  String? _currentRecordPath;

  String? _playingMessageId;
  bool _isPlaying = false;
  StreamSubscription<void>? _completeSub;
  StreamSubscription<PlayerState>? _stateSub;

  @override
  void initState() {
    super.initState();
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _playingMessageId = null;
      });
    });
    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _isPlaying = state == PlayerState.playing;
      });
    });
  }

  String _formatDuration(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  DateTime? _parseCreatedAt(_JsonMap msg) {
    final raw = msg['created_at']?.toString();
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  bool _isExpiredVoice(_JsonMap msg) {
    if (msg['link_type']?.toString() != 'voice') return false;
    final created = _parseCreatedAt(msg);
    if (created == null) return false;
    return DateTime.now().difference(created) >= _voiceRetentionDuration;
  }

  String _remainingTimeLabel(_JsonMap msg) {
    final created = _parseCreatedAt(msg);
    if (created == null) return 'Auto-suppression : 48 h';
    final expiresAt = created.add(_voiceRetentionDuration);
    final diff = expiresAt.difference(DateTime.now());
    if (diff.isNegative) return 'Expiré';
    final hours = diff.inHours;
    if (hours >= 24) {
      final days = hours ~/ 24;
      final remHours = hours % 24;
      return 'Expire dans ${days}j ${remHours}h';
    }
    if (hours >= 1) return 'Expire dans $hours h';
    final mins = diff.inMinutes.clamp(1, 59);
    return 'Expire dans $mins min';
  }

  Future<void> _deleteExpiredVoice(_JsonMap msg) async {
    final id = msg['id']?.toString() ?? '';
    if (id.isEmpty || _cleanupAttempted.contains(id)) return;
    _cleanupAttempted.add(id);
    try {
      final client = _service.client;
      if (client == null) return;
      await client.from('conversation_messages').delete().eq('id', id);
    } catch (_) {
      // Le message reste masqué localement même si la suppression serveur échoue.
    }
  }

  Future<void> _sendTextOrLink() async {
    final body = _msgCtrl.text.trim();
    final link = _linkCtrl.text.trim();
    if (body.isEmpty && link.isEmpty) return;

    String? linkType;
    if (link.contains('youtube.com') || link.contains('youtu.be')) {
      linkType = 'youtube';
    } else if (link.contains('drive.google.com')) {
      linkType = 'drive';
    } else if (link.isNotEmpty) {
      linkType = 'other';
    }

    try {
      await _service.sendMessage(
        churchId: widget.session.church.id,
        conversationId: widget.conversationId,
        senderName: widget.session.currentMember.fullName,
        body: body,
        linkUrl: link.isEmpty ? null : link,
        linkType: linkType,
      );
      _msgCtrl.clear();
      _linkCtrl.clear();
      if (mounted && _showLinkField) {
        setState(() => _showLinkField = false);
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Impossible d\'envoyer le message. Vérifiez votre connexion.',
          isError: true,
        );
      }
    }
  }

  Future<void> _startRecording() async {
    if (_isUploadingVoice || _isRecording) return;
    try {
      final allowed = await _recorder.hasPermission();
      if (!allowed) {
        if (mounted) {
          showAppSnack(
            context,
            'Autorisez l\'accès au microphone dans les réglages du téléphone.',
            isError: true,
          );
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final filePath = '${tempDir.path}/voice_$ts.m4a';

      await _player.stop();
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 24000,
          numChannels: 1,
        ),
        path: filePath,
      );

      _recordTimer?.cancel();
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
        _currentRecordPath = filePath;
        _playingMessageId = null;
        _isPlaying = false;
      });

      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordSeconds += 1);
      });
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Impossible de démarrer l\'enregistrement vocal.',
          isError: true,
        );
      }
    }
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    try {
      await _recorder.cancel();
    } catch (_) {}
    final oldPath = _currentRecordPath;
    if (oldPath != null) {
      try {
        final f = File(oldPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordSeconds = 0;
        _currentRecordPath = null;
      });
    }
  }

  Future<void> _stopAndSendRecording() async {
    _recordTimer?.cancel();
    final durationSec = _recordSeconds;
    setState(() {
      _isRecording = false;
      _isUploadingVoice = true;
    });

    try {
      final path = await _recorder.stop() ?? _currentRecordPath;
      _currentRecordPath = null;
      if (path == null || path.isEmpty) {
        throw Exception('Fichier audio introuvable.');
      }

      final file = File(path);
      if (!await file.exists()) {
        throw Exception('Enregistrement vide.');
      }

      final bytes = await file.readAsBytes();
      if (bytes.length < 512) {
        try {
          await file.delete();
        } catch (_) {}
        if (mounted) {
          showAppSnack(
            context,
            'Message vocal trop court. Réessayez.',
            isError: true,
          );
        }
        return;
      }

      final ts = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'voice_$ts.m4a';
      final url = await _service
          .uploadChurchAsset(
            churchId: widget.session.church.id,
            folder: 'voices',
            fileName: fileName,
            bytes: bytes,
            contentType: 'audio/mp4',
          )
          .timeout(const Duration(seconds: 25));

      await _service.sendMessage(
        churchId: widget.session.church.id,
        conversationId: widget.conversationId,
        senderName: widget.session.currentMember.fullName,
        body: 'Message vocal (${_formatDuration(durationSec)})',
        linkUrl: url,
        linkType: 'voice',
      );

      try {
        await file.delete();
      } catch (_) {}

      if (mounted) {
        showAppSnack(
          context,
          'Message vocal envoyé (effacé automatiquement après 48 h).',
        );
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Échec de l\'envoi du message vocal. Vérifiez la connexion et les permissions.',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingVoice = false;
          _recordSeconds = 0;
        });
      }
    }
  }

  Future<void> _toggleVoicePlayback(String messageId, String url) async {
    try {
      if (_playingMessageId == messageId && _isPlaying) {
        await _player.pause();
        return;
      }
      if (_playingMessageId == messageId && !_isPlaying) {
        await _player.resume();
        return;
      }
      await _player.stop();
      setState(() {
        _playingMessageId = messageId;
        _isPlaying = true;
      });
      await _player.play(UrlSource(url));
    } catch (_) {
      if (mounted) {
        setState(() {
          _playingMessageId = null;
          _isPlaying = false;
        });
        showAppSnack(
          context,
          'Impossible de lire ce message vocal (lien expiré ou hors ligne).',
          isError: true,
        );
      }
    }
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _completeSub?.cancel();
    _stateSub?.cancel();
    _msgCtrl.dispose();
    _linkCtrl.dispose();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myUid = _service.currentUser?.id;
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            ChurchLogoAvatar(
              logoUrl: widget.session.church.logoUrl,
              initials: widget.session.church.initials,
              color: primary,
              radius: 17,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.title,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            color: primary.withValues(alpha: 0.08),
            child: Row(
              children: [
                Icon(Icons.auto_delete_outlined, size: 16, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Les messages vocaux s\'effacent automatiquement après 48 heures.',
                    style: TextStyle(fontSize: 12, color: primary),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<_JsonMap>>(
              stream: _service.streamMessages(widget.conversationId),
              builder: (ctx, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rawMsgs = snap.data!;
                final visibleMsgs = <_JsonMap>[];
                for (final m in rawMsgs) {
                  if (_isExpiredVoice(m)) {
                    _deleteExpiredVoice(m);
                  } else {
                    visibleMsgs.add(m);
                  }
                }
                if (visibleMsgs.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.chat,
                    title: 'Aucun message',
                    subtitle:
                        'Écrivez un message, envoyez un vocal ou partagez un lien YouTube / Drive.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: visibleMsgs.length,
                  itemBuilder: (ctx, i) {
                    final m = visibleMsgs[i];
                    final msgId = m['id']?.toString() ?? '$i';
                    final isMe = m['sender_user_id'] == myUid;
                    final link = m['link_url']?.toString();
                    final linkType = m['link_type']?.toString();
                    final isVoice =
                        linkType == 'voice' && link != null && link.isNotEmpty;
                    final isThisPlaying =
                        isVoice && _playingMessageId == msgId && _isPlaying;

                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        constraints: const BoxConstraints(maxWidth: 300),
                        decoration: BoxDecoration(
                          color: isMe
                              ? primary.withValues(alpha: 0.14)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m['sender_name']?.toString() ?? '',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (isVoice) ...[
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton.filled(
                                    onPressed: () =>
                                        _toggleVoicePlayback(msgId, link),
                                    icon: Icon(
                                      isThisPlaying
                                          ? Icons.pause
                                          : Icons.play_arrow,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (m['body'] ?? 'Message vocal')
                                              .toString(),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        Text(
                                          _remainingTimeLabel(m),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              if ((m['body'] ?? '').toString().isNotEmpty)
                                Text(m['body'].toString()),
                              if (link != null && link.isNotEmpty)
                                TextButton.icon(
                                  onPressed: () => launchUrl(
                                    Uri.parse(link),
                                    mode: LaunchMode.externalApplication,
                                  ),
                                  icon: const Icon(Icons.link, size: 16),
                                  label: Text(
                                    linkType == 'youtube'
                                        ? 'Ouvrir YouTube'
                                        : (linkType == 'drive'
                                            ? 'Ouvrir Drive'
                                            : 'Ouvrir le lien'),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: _isRecording
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.mic, color: Colors.red.shade700),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Enregistrement : ${_formatDuration(_recordSeconds)}',
                              style: TextStyle(
                                color: Colors.red.shade800,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Annuler',
                            onPressed: _cancelRecording,
                            icon: Icon(Icons.delete_outline,
                                color: Colors.red.shade700),
                          ),
                          IconButton.filled(
                            tooltip: 'Envoyer le vocal',
                            onPressed: _stopAndSendRecording,
                            icon: const Icon(Icons.send),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_showLinkField) ...[
                          TextField(
                            controller: _linkCtrl,
                            decoration: const InputDecoration(
                              hintText:
                                  'Lien YouTube / Drive / vidéo (optionnel)',
                              prefixIcon: Icon(Icons.link),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Joindre un lien',
                              onPressed: () => setState(
                                () => _showLinkField = !_showLinkField,
                              ),
                              icon: Icon(
                                _showLinkField
                                    ? Icons.link_off
                                    : Icons.add_link,
                              ),
                            ),
                            Expanded(
                              child: TextField(
                                controller: _msgCtrl,
                                minLines: 1,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  hintText: 'Écrire un message...',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            _isUploadingVoice
                                ? const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    ),
                                  )
                                : IconButton(
                                    tooltip: 'Message vocal (effacé après 48 h)',
                                    onPressed: _startRecording,
                                    icon: Icon(Icons.mic_none, color: primary),
                                  ),
                            IconButton.filled(
                              tooltip: 'Envoyer',
                              onPressed: _sendTextOrLink,
                              icon: const Icon(Icons.send),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
