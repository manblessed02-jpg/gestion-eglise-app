import 'package:flutter/material.dart';
import '../core/constants.dart';
import '../core/theme_provider.dart';
import '../models/models.dart';
import '../services/local_cache_service.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _service = SupabaseService();
  final _churchCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _sessionCodeCtrl = TextEditingController();

  // Création d'une nouvelle Église (Pasteur)
  final _newChurchNameCtrl = TextEditingController();
  final _newChurchCodeCtrl = TextEditingController();
  final _newChurchInitialsCtrl = TextEditingController();
  final _newChurchCellTermCtrl = TextEditingController(text: 'Cellule');
  final _newPastorNameCtrl = TextEditingController();
  String _newTitheMode = 'nominatif';

  String _sessionMode = 'member'; // 'member' | 'responsibility'
  bool _createChurchMode = false;
  bool _busy = false;
  ChurchModel? _selectedChurch;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCachedChurch();
  }

  Future<void> _loadCachedChurch() async {
    final cached = await LocalCacheService.getLastChurch();
    if (cached != null && mounted) {
      final church = ChurchModel.fromMap(cached);
      _churchCtrl.text = church.code;
      setState(() => _selectedChurch = church);
      ChurchThemeScope.of(context).applyChurch(church);
    }
  }

  Future<void> _findChurch() async {
    if (_churchCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Entrez le nom ou le code unique de votre Église.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final church = await _service.findChurch(_churchCtrl.text);
      await LocalCacheService.saveLastChurch({
        'id': church.id,
        'name': church.name,
        'code': church.code,
        'initials': church.initials,
        'logo_url': church.logoUrl,
        'primary_color': church.primaryColor,
        'accent_color': church.accentColor,
        'background_color': church.backgroundColor,
        'button_color': church.buttonColor,
        'menu_color': church.menuColor,
        'icon_color': church.iconColor,
        'active_color': church.activeColor,
        'cell_term': church.cellTerm,
        'tithe_mode': church.titheMode,
      });
      if (!mounted) return;
      ChurchThemeScope.of(context).applyChurch(church);
      setState(() => _selectedChurch = church);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    if (_selectedChurch == null) {
      setState(() => _error = 'Recherchez d\'abord votre Église.');
      return;
    }
    if (_emailCtrl.text.trim().isEmpty || _passwordCtrl.text.isEmpty) {
      setState(() => _error = 'Saisissez votre adresse e-mail et votre mot de passe.');
      return;
    }
    if (_sessionMode == 'responsibility' && _sessionCodeCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Saisissez également le code de session de responsabilité (ex: MEV-DEP-001).');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await _service.signIn(_emailCtrl.text, _passwordCtrl.text);
      final church = await _service.fetchChurch(_selectedChurch!.id);
      final membership = await _service.fetchMyMembership(church.id);

      if (membership == null) {
        await _service.signOut();
        throw Exception('Ce compte personnel n\'est pas rattaché à cette Église.');
      }

      final myResps = await _service.fetchMyResponsibilities(membership.id);
      ResponsibilitySessionModel? chosenResp;

      if (_sessionMode == 'responsibility') {
        final inputCode = _sessionCodeCtrl.text.trim().toUpperCase();
        // Le pasteur peut ouvrir son espace principal avec son code personnel ou un code session
        if (membership.isPastor && inputCode == membership.memberCode.toUpperCase()) {
          chosenResp = null;
        } else {
          for (final r in myResps) {
            if (r.sessionCode.toUpperCase() == inputCode && r.active) {
              chosenResp = r;
              break;
            }
          }
          if (chosenResp == null && !membership.isPastor) {
            await _service.signOut();
            throw Exception(
              'Code de session invalide, inactif ou non attribué à votre identité personnelle.',
            );
          }
        }
      }

      if (!mounted) return;
      ChurchThemeScope.of(context).applyChurch(church);
      final session = ActiveSessionContext(
        church: church,
        currentMember: membership,
        sessionMode: _sessionMode,
        activeResponsibility: chosenResp,
        myResponsibilities: myResps,
      );

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => HomeScreen(session: session)),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createChurch() async {
    if (_newChurchNameCtrl.text.trim().isEmpty ||
        _newChurchCodeCtrl.text.trim().isEmpty ||
        _newChurchInitialsCtrl.text.trim().isEmpty ||
        _emailCtrl.text.trim().isEmpty ||
        _passwordCtrl.text.length < 6) {
      setState(() => _error = 'Complétez tous les champs (mot de passe de 6 caractères minimum).');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      // Tente d'inscrire le pasteur, sinon connexion si le compte existe déjà
      try {
        await _service.signUp(_emailCtrl.text, _passwordCtrl.text);
      } catch (_) {}
      await _service.signIn(_emailCtrl.text, _passwordCtrl.text);

      final res = await _service.createChurchWithPastor(
        name: _newChurchNameCtrl.text,
        code: _newChurchCodeCtrl.text,
        initials: _newChurchInitialsCtrl.text,
        cellTerm: _newChurchCellTermCtrl.text,
        titheMode: _newTitheMode,
        pastorFullName: _newPastorNameCtrl.text,
      );

      final churchId = res['church_id'].toString();
      final church = await _service.fetchChurch(churchId);
      final membership = await _service.fetchMyMembership(churchId);
      if (membership == null) {
        throw Exception('Impossible de charger la fiche du pasteur.');
      }

      if (!mounted) return;
      ChurchThemeScope.of(context).applyChurch(church);
      showAppSnack(context, 'Église créée ! Matricule pasteur : ${res['member_code']}');

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => HomeScreen(
            session: ActiveSessionContext(
              church: church,
              currentMember: membership,
              sessionMode: 'responsibility',
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _churchCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _sessionCodeCtrl.dispose();
    _newChurchNameCtrl.dispose();
    _newChurchCodeCtrl.dispose();
    _newChurchInitialsCtrl.dispose();
    _newChurchCellTermCtrl.dispose();
    _newPastorNameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ChurchThemeScope.of(context);
    final configured = _service.isConfigured;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!configured)
                    Card(
                      color: Colors.amber.shade50,
                      margin: const EdgeInsets.only(bottom: 16),
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Serveur Supabase non configuré dans cette compilation. Renseignez SUPABASE_URL et SUPABASE_ANON_KEY dans les Secrets GitHub Actions.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                  Center(
                    child: ChurchLogoAvatar(
                      logoUrl: _selectedChurch?.logoUrl,
                      initials: _selectedChurch?.initials ?? 'GE',
                      color: theme.primary,
                      radius: 40,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _selectedChurch?.name ?? 'Gestion Église',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: theme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _createChurchMode
                        ? 'Créez l\'espace indépendant de votre Église'
                        : 'Connectez-vous à votre espace sécurisé',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
                  ),
                  const SizedBox(height: 22),

                  if (!_createChurchMode) ...[
                    // Sélecteur Session Membre / Session Responsabilité
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'member',
                          label: Text('Session membre'),
                          icon: Icon(Icons.person_outline),
                        ),
                        ButtonSegment(
                          value: 'responsibility',
                          label: Text('Responsabilité'),
                          icon: Icon(Icons.admin_panel_settings_outlined),
                        ),
                      ],
                      selected: {_sessionMode},
                      onSelectionChanged: (s) => setState(() => _sessionMode = s.first),
                    ),
                    const SizedBox(height: 20),
                    const Text('1. Identifier mon Église', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _churchCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Code ou nom de l\'Église',
                              prefixIcon: Icon(Icons.church_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 56,
                          height: 52,
                          child: FilledButton(
                            onPressed: _busy ? null : _findChurch,
                            style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                            child: const Icon(Icons.search),
                          ),
                        ),
                      ],
                    ),
                    if (_selectedChurch != null) ...[
                      const SizedBox(height: 8),
                      Card(
                        color: parseHexColor(_selectedChurch!.primaryColor, theme.primary).withValues(alpha: 0.08),
                        child: ListTile(
                          dense: true,
                          leading: Icon(Icons.verified, color: theme.primary),
                          title: Text(_selectedChurch!.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('Code : ${_selectedChurch!.code} • ${_selectedChurch!.cellTerm}'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Text('2. Authentification personnelle', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Adresse e-mail',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Mot de passe sécurisé',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                    if (_sessionMode == 'responsibility') ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _sessionCodeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Code session responsabilité (ex: MEV-DEP-001)',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _login,
                      child: _busy
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(_sessionMode == 'responsibility' ? 'Ouvrir ma session responsabilité' : 'Se connecter'),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _createChurchMode = true;
                        _error = null;
                      }),
                      icon: const Icon(Icons.add_business_outlined),
                      label: const Text('Je suis pasteur : créer mon Église'),
                    ),
                  ] else ...[
                    TextField(
                      controller: _newChurchNameCtrl,
                      decoration: const InputDecoration(labelText: 'Nom complet de l\'Église'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _newChurchCodeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(labelText: 'Code unique (ex: MEV2026)'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _newChurchInitialsCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(labelText: 'Initiales (ex: MEV)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _newChurchCellTermCtrl,
                      decoration: const InputDecoration(labelText: 'Terme pour les cellules (ex: Groupe de maison)'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _newTitheMode,
                      decoration: const InputDecoration(labelText: 'Mode de gestion des dîmes'),
                      items: const [
                        DropdownMenuItem(value: 'nominatif', child: Text('Nominatif (suivi individuel)')),
                        DropdownMenuItem(value: 'anonyme', child: Text('Anonyme (aucun nom associé)')),
                      ],
                      onChanged: (v) => setState(() => _newTitheMode = v ?? 'nominatif'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _newPastorNameCtrl,
                      decoration: const InputDecoration(labelText: 'Nom complet du pasteur'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'E-mail du pasteur'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Mot de passe (6+ caractères)'),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _createChurch,
                      child: _busy
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Créer mon espace Église'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _createChurchMode = false;
                        _error = null;
                      }),
                      child: const Text('Retour à la connexion'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
