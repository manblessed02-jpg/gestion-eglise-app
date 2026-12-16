import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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
  int _tabIndex = 0;
  Map<String, dynamic>? _stats;
  bool _loading = true;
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

  Future<void> _loadDashboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final church = await _service.fetchChurch(_church.id);
      final stats = await _service.fetchDashboardStats(_church.id);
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

  Widget _buildDashboardTab(ChurchThemeController theme) {
    final fmt = NumberFormat('#,##0', 'fr_FR');
    final s = _stats;

    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Bannière d'accueil personnalisée par Église
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [theme.primary, theme.primary.withValues(alpha: 0.85)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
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
                    children: [
                      Text(
                        widget.session.currentMember.fullName,
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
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
          const SizedBox(height: 16),

          if (_error != null)
            Card(
              color: Colors.red.shade50,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Erreur réseau : $_error', style: TextStyle(color: Colors.red.shade800)),
              ),
            ),

          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (s != null) ...[
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.35,
              children: [
                StatCard(label: 'Membres actifs', value: '${s['members_count'] ?? 0}', icon: Icons.people, color: theme.primary),
                StatCard(label: 'Départements', value: '${s['departments_count'] ?? 0}', icon: Icons.groups, color: theme.accent),
                StatCard(label: _church.cellTerm, value: '${s['cells_count'] ?? 0}', icon: Icons.home_work, color: Colors.indigo),
                StatCard(label: 'Cultes (30j)', value: '${s['worship_last_30_days'] ?? 0}', icon: Icons.church, color: Colors.teal),
                if (_session.canAccessFinances && s['balance'] != null)
                  StatCard(
                    label: 'Solde Caisse',
                    value: '${fmt.format((s['balance'] as num).toDouble())} F',
                    icon: Icons.account_balance_wallet,
                    color: Colors.green.shade700,
                  ),
                if (_session.isPastor || _session.isFollowup)
                  StatCard(label: 'Nouveaux suivis', value: '${s['visitors_count'] ?? 0}', icon: Icons.person_add, color: Colors.deepOrange),
              ],
            ),
            const SizedBox(height: 18),
          ],

          const Text('Modules de votre espace', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),

          _moduleCard(
            icon: Icons.fact_check_outlined,
            title: 'Présences & Comptage des cultes',
            subtitle: _session.isUsher
                ? 'Comptage Hommes, Femmes, Enfants, Visiteurs'
                : 'Pointage nominatif P/A/E et fréquentation',
            color: theme.primary,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AttendanceScreen(session: _session))),
          ),
          if (_session.isPastor || _session.isFollowup || _session.isCellLeader)
            _moduleCard(
              icon: Icons.person_add_alt_1_outlined,
              title: 'Suivi des nouveaux venus',
              subtitle: 'Fiches provisoires, régularité & intégration en ${_church.cellTerm}',
              color: Colors.deepOrange,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VisitorsScreen(session: _session))),
            ),
          if (_session.canAccessFinances)
            _moduleCard(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Trésorerie & Finances',
              subtitle: 'Dîmes (${_church.titheMode}), offrandes, dépenses & PDF',
              color: Colors.green.shade700,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FinancesScreen(session: _session))),
            ),
          _moduleCard(
            icon: Icons.calendar_month_outlined,
            title: 'Planning des cultes',
            subtitle: 'Tableau Date | Dirigeant | Prédicateur',
            color: Colors.indigo,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlanningScreen(session: _session))),
          ),
          _moduleCard(
            icon: Icons.description_outlined,
            title: 'Rapports d\'activités',
            subtitle: 'Transmission au pasteur & export PDF',
            color: theme.accent,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsScreen(session: _session))),
          ),
          if (_session.isPastor) ...[
            _moduleCard(
              icon: Icons.account_tree_outlined,
              title: 'Départements, ${_church.cellTerm} & Responsabilités',
              subtitle: 'Nominations, codes sessions & transferts autorisés',
              color: Colors.purple,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrgStructureScreen(session: _session))),
            ),
            _moduleCard(
              icon: Icons.palette_outlined,
              title: 'Identité visuelle & Paramètres',
              subtitle: 'Logo, couleurs, dîmes & seuils de suivi',
              color: theme.primary,
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => BrandingSettingsScreen(session: _session)));
                _loadDashboard();
              },
            ),
            _moduleCard(
              icon: Icons.history_edu_outlined,
              title: 'Journal d\'audit & historique',
              subtitle: 'Traçabilité complète des opérations sensibles',
              color: Colors.blueGrey,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AuditLogScreen(session: _session))),
            ),
          ],
        ],
      ),
    );
  }

  Widget _moduleCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
