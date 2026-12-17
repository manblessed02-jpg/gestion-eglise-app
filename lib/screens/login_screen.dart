import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants.dart';
import '../core/theme_provider.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';
import 'announcements_screen.dart';
import 'attendance_screen.dart';
import 'audit_log_screen.dart';
import 'branding_settings_screen.dart';
import 'discussions_screen.dart';
import 'finances_screen.dart';
import 'login_screen.dart';
import 'member_directory_screen.dart';
import 'member_profile_screen.dart';
import 'notifications_screen.dart';
import 'org_structure_screen.dart';
import 'planning_screen.dart';
import 'reports_screen.dart';
import 'visitors_screen.dart';

class HomeScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const HomeScreen({super.key, required this.session});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _service = SupabaseService();
  final _picker = ImagePicker();
  int _tabIndex = 0;
  Map<String, dynamic>? _stats;
  bool _loading = true;
  bool _uploadingBanner = false;
  String? _bannerSignedUrl;
  String? _error;
  late ChurchModel _church;

  ActiveSessionContext get _session => ActiveSessionContext(
        church: _church,
        currentMember: widget.session.currentMember,
        sessionMode: widget.session.sessionMode,
        activeResponsibility: widget.session.activeResponsibility,
        myResponsibilities: widget.session.myResponsibilities,
      );

  @override
  void initState() {
    super.initState();
    _church = widget.session.church;
    _loadDashboard();
  }

  Future<void> _loadMyBanner() async {
    try {
      final client = Supabase.instance.client;
      final row = await client
          .from('church_memberships')
          .select('banner_url')
          .eq('id', widget.session.currentMember.id)
          .maybeSingle();
      final stored = row?['banner_url']?.toString();
      if (stored == null || stored.isEmpty) {
        if (mounted) setState(() => _bannerSignedUrl = null);
        return;
      }
      if (stored.startsWith('http')) {
        if (mounted) setState(() => _bannerSignedUrl = stored);
        return;
      }
      final signed = await client.storage
          .from('church-assets')
          .createSignedUrl(stored, 60 * 60 * 24 * 7);
      if (mounted) setState(() => _bannerSignedUrl = signed);
    } catch (_) {
      // Silencieux si la colonne n'est pas encore créée
    }
  }

  Future<void> _pickAndUploadBanner() async {
    if (_uploadingBanner) return;
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 80,
      );
      if (file == null) return;

      setState(() => _uploadingBanner = true);
      final bytes = await file.readAsBytes();
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) {
        throw Exception('Session expirée. Veuillez vous reconnecter.');
      }

      final path = '${_church.id}/banners/$uid.jpg';
      await client.storage.from('church-assets').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
          );

      await client.rpc('update_my_banner_url', params: {
        'p_church': _church.id,
        'p_banner_url': path,
      });

      final signed = await client.storage
          .from('church-assets')
          .createSignedUrl(path, 60 * 60 * 24 * 7);

      if (!mounted) return;
      setState(() => _bannerSignedUrl = signed);
      showAppSnack(context, 'Bannière mise à jour !');
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'Impossible de changer la bannière : $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _uploadingBanner = false);
    }
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final church = await _service.fetchChurch(_church.id);
      final stats = await _service.fetchDashboardStats(_church.id);
      await _loadMyBanner();
      if (!mounted) return;
      ChurchThemeScope.of(context).applyChurch(church);
      setState(() {
        _church = church;
        _stats = stats;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _signOut() async {
    await _service.signOut();
    if (!mounted) return;
    ChurchThemeScope.of(context).reset();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  String _sessionBadgeText() {
    if (_session.isPastor && _session.isResponsibilityMode) {
      return 'Pasteur — Administrateur principal';
    }
    if (_session.activeResponsibility != null) {
      return '${ResponsibilityTypes.label(_session.activeResponsibility!.responsibilityType)} (${_session.activeResponsibility!.sessionCode})';
    }
    return 'Session membre (${widget.session.currentMember.memberCode})';
  }

  @override
  Widget build(BuildContext context) {
    final theme = ChurchThemeScope.of(context);

    final pages = [
      _buildDashboardTab(theme),
      MemberDirectoryScreen(session: _session),
      AnnouncementsScreen(session: _session),
      DiscussionsScreen(session: _session),
      MemberProfileScreen(session: _session),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ChurchLogoAvatar(
              logoUrl: _church.logoUrl,
              initials: _church.initials,
              color: theme.primary,
              radius: 17,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _church.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => NotificationsScreen(session: _session)),
            ),
          ),
          IconButton(
            tooltip: 'Déconnexion',
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
          ),
        ],
      ),
      body: pages[_tabIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Accueil'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Membres'),
          NavigationDestination(icon: Icon(Icons.campaign_outlined), selectedIcon: Icon(Icons.campaign), label: 'Annonces'),
          NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum), label: 'Échanges'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
    );
  }

  Widget _buildSessionBanner(ChurchThemeController theme) {
    final hasBanner = _bannerSignedUrl != null && _bannerSignedUrl!.isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        constraints: const BoxConstraints(minHeight: 112),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [theme.primary, theme.primary.withValues(alpha: 0.85)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            if (hasBanner)
              Positioned.fill(
                child: Image.network(
                  _bannerSignedUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            if (hasBanner)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.black.withValues(alpha: 0.62),
                        Colors.black.withValues(alpha: 0.30),
                      ],
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 52, 20),
              child: Row(
                children: [
                  ChurchLogoAvatar(
                    logoUrl: _church.logoUrl,
                    initials: _church.initials,
                    color: theme.primary,
                    radius: 28,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.session.currentMember.fullName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _sessionBadgeText(),
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Colors.black.withValues(alpha: 0.35),
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Changer la photo de bannière',
                  icon: _uploadingBanner
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.photo_camera_outlined, color: Colors.white, size: 20),
                  onPressed: _uploadingBanner ? null : _pickAndUploadBanner,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardTab(ChurchThemeController theme) {
    final fmt = NumberFormat('#,##0', 'fr_FR');
    final s = _stats;

    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        padding: const
