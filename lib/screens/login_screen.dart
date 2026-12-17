import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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

  // Connexion (fiche 1)
  final _churchCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _sessionCodeCtrl = TextEditingController();

  // Activation première connexion (membre / responsable)
  final _activateEmailCtrl = TextEditingController();
  final _activatePasswordCtrl = TextEditingController();

  // Création d'une nouvelle Église / Pasteur (fiche 2 séparée)
  final _newChurchNameCtrl = TextEditingController();
  final _newChurchCodeCtrl = TextEditingController();
  final _newChurchInitialsCtrl = TextEditingController();
  final _newChurchCellTermCtrl = TextEditingController(text: 'Cellule');
  final _newPastorNameCtrl = TextEditingController();
  final _newEmailCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  String _newTitheMode = 'nominatif';

  // Visibilité des mots de passe
  bool _obscureLoginPassword = true;
  bool _obscureActivatePassword = true;
  bool _obscureNewPassword = true;

  // 'login' | 'activate' | 'create' | 'created'
  String _screenMode = 'login';
  String _sessionMode = 'member'; // 'member' | 'responsibility'
  bool _busy = false;
  ChurchModel? _selectedChurch;
  String? _error;

  // Données conservées pour la fiche récapitulative (fiche 3)
  ActiveSessionContext? _createdSession;
  String _createdChurchCode = '';
  String _createdMemberCode = '';
  String _createdSessionCode = '';

  @override
  void initState() {
    super.initState();
    _loadCachedChurch();
  }

  /// Traduit les erreurs techniques Supabase/réseau en messages simples et clairs.
  String _friendlyError(Object e) {
    if (e is PostgrestException) {
      final msg = e.message;
      final lower = msg.toLowerCase();
      if (e.code == '23505' || lower.contains('churches_code_key')) {
        return 'Ce code d\'Église existe déjà. Si c\'est la vôtre, allez sur « Me connecter » ; sinon choisissez un autre code (ex. M002).';
      }
      if (lower.contains('aucune fiche membre') ||
          lower.contains('déjà liée') ||
          lower.contains('authentification requise')) {
        return msg;
      }
      return msg.isNotEmpty
          ? msg
          : 'Une erreur est survenue lors de l\'enregistrement. Veuillez réessayer.';
    }

    if (e is AuthException) {
      final lower = e.message.toLowerCase();
      if (lower.contains('invalid login credentials') ||
          lower.contains('invalid_credentials')) {
        return 'E-mail ou mot de passe incorrect. Vérifiez votre saisie avec l\'œil, ou appuyez sur « Première connexion ? Activer mon compte ».';
      }
      if (lower.contains('email not confirmed')) {
        return 'Votre adresse e-mail n\'est pas encore confirmée. Ouvrez le message reçu dans votre boîte mail et cliquez sur le lien.';
      }
      if (lower.contains('already registered') || lower.contains('already exists')) {
        return 'Un compte existe déjà avec cet e-mail. Essayez de vous connecter directement.';
      }
      if (lower.contains('password should be at least') || lower.contains('weak_password')) {
        return 'Votre mot de passe doit contenir au moins 6 caractères.';
      }
      if (lower.contains('rate limit') || lower.contains('too many requests')) {
        return 'Trop de tentatives en peu de temps. Patientez une minute avant de réessayer.';
      }
      if (lower.contains('socketfailed') ||
          lower.contains('failed host lookup') ||
          lower.contains('clientexception')) {
        return 'Impossible de contacter le serveur. Vérifiez votre connexion Internet et réessayez.';
      }
      return 'Impossible de vous authentifier. Vérifiez vos informations et réessayez.';
    }

    final raw = e.toString().replaceFirst('Exception: ', '');
    final lower = raw.toLowerCase();
    if (lower.contains('socketfailed') ||
        lower.contains('failed host lookup') ||
        lower.contains('clientexception')) {
      return 'Pas de connexion Internet. Vérifiez votre réseau et réessayez.';
    }
    if (lower.contains('churches_code_key') || lower.contains('23505')) {
      return 'Ce code d\'Église existe déjà. Allez sur « Me connecter » ou choisissez un autre code.';
    }
    if (lower.contains('invalid login credentials') ||
        lower.contains('invalid_credentials')) {
      return 'E-mail ou mot de passe incorrect. Vérifiez votre saisie avec l\'œil, ou utilisez « Première connexion ? Activer mon compte ».';
    }
    return raw;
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

  Future<void> _cacheChurch(ChurchModel church) async {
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
      await _cacheChurch(church);
      if (!mounted) return;
      ChurchThemeScope.of(context).applyChurch(church);
      setState(() => _selectedChurch = church);
    } catch (e) {
      if (mounted) {
        setState(() => _error = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    if (_selectedChurch == null) {
      setState(() => _error = 'Appuyez d\'abord sur la loupe verte pour sélectionner votre Église.');
      return;
    }
    if (_emailCtrl.text.trim().isEmpty || _passwordCtrl.text.isEmpty) {
      setState(() => _error = 'Saisissez votre adresse e-mail et votre mot de passe.');
      return;
    }
    if (_sessionMode == 'responsibility' && _sessionCodeCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Saisissez également votre code de session (ex: EEMD-DEP-DTFM).');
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
        throw Exception('Ce compte n\'est pas encore inscrit dans cette Église.');
      }

      final myResps = await _service.fetchMyResponsibilities(membership.id);
      ResponsibilitySessionModel? chosenResp;

      if (_sessionMode == 'responsibility') {
        final inputCode = _sessionCodeCtrl.text.trim().toUpperCase();
        for (final r in myResps) {
          if (r.sessionCode.toUpperCase() == inputCode && r.active) {
            chosenResp = r;
            break;
          }
        }
        if (chosenResp == null &&
            !(membership.isPastor && inputCode == membership.memberCode.toUpperCase())) {
          await _service.signOut();
          throw Exception(
            'Code de session incorrect, désactivé ou non attribué à votre compte.',
          );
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
        setState(() => _error = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _activateAccount() async {
    if (_selectedChurch == null) {
      setState(() => _error = 'Appuyez d\'abord sur la loupe verte pour sélectionner votre Église (ex: M001).');
      return;
    }
    if (_activateEmailCtrl.text.trim().isEmpty || _activatePasswordCtrl.text.length < 6) {
      setState(() => _error = 'Saisissez votre e-mail et choisissez un mot de passe d\'au moins 6 caractères.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final email = _activateEmailCtrl.text.trim();
      final password = _activatePasswordCtrl.text;

      try {
        await _service.signUp(email, password);
      } catch (_) {}
      await _service.signIn(email, password);

      final claimRes = await Supabase.instance.client.rpc(
        'claim_member_account',
        params: {'p_church': _selectedChurch!.id},
      );

      final memberCode = (claimRes is Map ? claimRes['member_code'] : '')?.toString() ?? '';

      if (!mounted) return;
      showAppSnack(
        context,
        'Compte activé ! Matricule : $memberCode. Connectez-vous maintenant.',
      );
      setState(() {
        _emailCtrl.text = email;
        _passwordCtrl.text = password;
        _screenMode = 'login';
      });
    } catch (e) {
      try {
        await _service.signOut();
      } catch (_) {}
      if (mounted) {
        setState(() => _error = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createChurch() async {
    if (_newChurchNameCtrl.text.trim().isEmpty ||
        _newChurchCodeCtrl.text.trim().isEmpty ||
        _newChurchInitialsCtrl.text.trim().isEmpty ||
        _newEmailCtrl.text.trim().isEmpty ||
        _newPasswordCtrl.text.length < 6) {
      setState(() => _error = 'Complétez tous les champs (mot de passe de 6 caractères minimum).');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      try {
        await _service.signUp(_newEmailCtrl.text, _newPasswordCtrl.text);
      } catch (_) {}
      await _service.signIn(_newEmailCtrl.text, _newPasswordCtrl.text);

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
      final myResps = await _service.fetchMyResponsibilities(membership.id);
      await _cacheChurch(church);

      final generatedSessionCode = (res['session_code'] ?? '').toString();
      final generatedMemberCode = (res['member_code'] ?? membership.memberCode).toString();
      final generatedChurchCode = (res['code'] ?? church.code).toString();

      ResponsibilitySessionModel? pastorResp;
      for (final r in myResps) {
        if (r.sessionCode.toUpperCase() == generatedSessionCode.toUpperCase() && r.active) {
          pastorResp = r;
          break;
        }
      }

      if (!mounted) return;
      ChurchThemeScope.of(context).applyChurch(church);

      setState(() {
        _selectedChurch = church;
        _churchCtrl.text = generatedChurchCode;
        _emailCtrl.text = _newEmailCtrl.text.trim();
        _sessionCodeCtrl.text = generatedSessionCode;
        _sessionMode = 'responsibility';
        _createdChurchCode = generatedChurchCode;
        _createdMemberCode = generatedMemberCode;
        _createdSessionCode = generatedSessionCode;
        _createdSession = ActiveSessionContext(
          church: church,
          currentMember: membership,
          sessionMode: 'responsibility',
          activeResponsibility: pastorResp,
          myResponsibilities: myResps,
        );
        _screenMode = 'created';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyValue(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      showAppSnack(context, '$label copié : $value');
    }
  }

  Widget _passwordToggleIcon(bool isObscured, VoidCallback onToggle) {
    return IconButton(
      tooltip: isObscured ? 'Afficher le mot de passe' : 'Masquer le mot de passe',
      icon: Icon(
        isObscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
      onPressed: onToggle,
    );
  }

  Widget _codeTile(String label, String value, Color accent) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copier',
            onPressed: () => _copyValue(label, value),
            icon: Icon(Icons.copy_rounded, color: accent),
          ),
        ],
      ),
    );
  }

  Widget _churchSearchSection(ChurchThemeController theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
      ],
    );
  }

  @override
  void dispose() {
    _churchCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _sessionCodeCtrl.dispose();
    _activateEmailCtrl.dispose();
    _activatePasswordCtrl.dispose();
    _newChurchNameCtrl.dispose();
    _newChurchCodeCtrl.dispose();
    _newChurchInitialsCtrl.dispose();
    _newChurchCellTermCtrl.dispose();
    _newPastorNameCtrl.dispose();
    _newEmailCtrl.dispose();
    _newPasswordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ChurchThemeScope.of(context);
    final configured = _service.isConfigured;

    final subtitle = _screenMode == 'create'
        ? 'Fiche de création de l\'Église et du compte pasteur'
        : _screenMode == 'created'
            ? 'Notez bien vos identifiants ci-dessous'
            : _screenMode == 'activate'
                ? 'Activez votre accès avec votre e-mail enregistré'
                : 'Connectez-vous à votre espace sécurisé';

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
                          'Serveur non configuré dans cette version de l\'application.',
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
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
                  ),
                  const SizedBox(height: 22),

                  if (_screenMode == 'login') ...[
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
                    _churchSearchSection(theme),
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
                      obscureText: _obscureLoginPassword,
                      decoration: InputDecoration(
                        labelText: 'Mot de passe sécurisé',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: _passwordToggleIcon(
                          _obscureLoginPassword,
                          () => setState(() => _obscureLoginPassword = !_obscureLoginPassword),
                        ),
                      ),
                    ),
                    if (_sessionMode == 'responsibility') ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _sessionCodeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Code session responsabilité (ex: EEMD-DEP-DTFM)',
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
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _activateEmailCtrl.text = _emailCtrl.text.trim();
                        _screenMode = 'activate';
                        _error = null;
                      }),
                      icon: const Icon(Icons.person_add_alt_outlined),
                      label: const Text('Première connexion ? Activer mon compte'),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _screenMode = 'create';
                        _error = null;
                      }),
                      icon: const Icon(Icons.add_business_outlined),
                      label: const Text('Je suis pasteur : créer mon Église'),
                    ),
                  ] else if (_screenMode == 'activate') ...[
                    _churchSearchSection(theme),
                    const SizedBox(height: 18),
                    const Text('2. Créer mon mot de passe', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _activateEmailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'E-mail enregistré par le pasteur / secrétaire',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _activatePasswordCtrl,
                      obscureText: _obscureActivatePassword,
                      decoration: InputDecoration(
                        labelText: 'Choisir un mot de passe (6+ caractères)',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: _passwordToggleIcon(
                          _obscureActivatePassword,
                          () => setState(() => _obscureActivatePassword = !_obscureActivatePassword),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _activateAccount,
                      child: _busy
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Activer mon compte'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _screenMode = 'login';
                        _error = null;
                      }),
                      child: const Text('Retour à la connexion'),
                    ),
                  ] else if (_screenMode == 'create') ...[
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
                            decoration: const InputDecoration(labelText: 'Code unique (ex: M001)'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _newChurchInitialsCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(labelText: 'Initiales (ex: EEMD)'),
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
                      controller: _newEmailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'E-mail du pasteur'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _newPasswordCtrl,
                      obscureText: _obscureNewPassword,
                      decoration: InputDecoration(
                        labelText: 'Mot de passe (6+ caractères)',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: _passwordToggleIcon(
                          _obscureNewPassword,
                          () => setState(() => _obscureNewPassword = !_obscureNewPassword),
                        ),
                      ),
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
                        _screenMode = 'login';
                        _error = null;
                      }),
                      child: const Text('J\'ai déjà créé mon Église : me connecter'),
                    ),
                  ] else ...[
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: Colors.green.shade200),
                      ),
                      color: Colors.green.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.check_circle, color: Colors.green.shade700),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Espace Église créé avec succès !',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _codeTile('Code de l\'Église', _createdChurchCode, theme.primary),
                            _codeTile('Matricule du pasteur (rôle 01)', _createdMemberCode, Colors.indigo),
                            if (_createdSessionCode.isNotEmpty)
                              _codeTile('Code session responsabilité (aléatoire)', _createdSessionCode, Colors.green.shade800),
                            const SizedBox(height: 6),
                            Text(
                              'Conservez votre code de session en lieu sûr : il vous permettra de vous reconnecter dans l\'onglet Responsabilité.',
                              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _createdSession == null
                          ? null
                          : () {
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(builder: (_) => HomeScreen(session: _createdSession!)),
                              );
                            },
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text('Accéder à ma session pasteur'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => setState(() {
                        _screenMode = 'login';
                        _error = null;
                      }),
                      child: const Text('Aller à la fiche de connexion'),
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
