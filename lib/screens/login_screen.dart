import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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

  // Connexion unique par code
  final _accessCodeCtrl = TextEditingController();

  // Création d'une nouvelle Église (Pasteur)
  final _newChurchNameCtrl = TextEditingController();
  final _newChurchCodeCtrl = TextEditingController();
  final _newChurchInitialsCtrl = TextEditingController();
  final _newChurchCellTermCtrl = TextEditingController(text: 'Cellule');
  final _newPastorNameCtrl = TextEditingController();
  final _newEmailCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  String _newTitheMode = 'nominatif';
  bool _obscureNewPassword = true;

  // 'login' | 'create' | 'created'
  String _screenMode = 'login';
  bool _busy = false;
  ChurchModel? _selectedChurch;
  String? _error;

  // Fiche récapitulative après création
  ActiveSessionContext? _createdSession;
  String _createdChurchCode = '';
  String _createdMemberCode = '';
  String _createdSessionCode = '';

  @override
  void initState() {
    super.initState();
    _loadCachedData();
  }

  Future<void> _loadCachedData() async {
    final cachedChurch = await LocalCacheService.getLastChurch();
    final lastCode = await LocalCacheService.getLastAccessCode();
    if (!mounted) return;
    if (lastCode != null && lastCode.isNotEmpty) {
      _accessCodeCtrl.text = lastCode;
    }
    if (cachedChurch != null) {
      final church = ChurchModel.fromMap(cachedChurch);
      setState(() => _selectedChurch = church);
      ChurchThemeScope.of(context).applyChurch(church);
    }
  }

  String _friendlyError(Object e) {
    if (e is PostgrestException) {
      final msg = e.message;
      final lower = msg.toLowerCase();
      if (e.code == '23505' || lower.contains('churches_code_key')) {
        return 'Ce code d\'Église existe déjà. Connectez-vous avec votre code pasteur ou choisissez un autre code (ex. M002).';
      }
      return msg.isNotEmpty
          ? msg
          : 'Impossible d\'effectuer cette opération. Vérifiez votre saisie et réessayez.';
    }
    if (e is AuthException) {
      final lower = e.message.toLowerCase();
      if (lower.contains('invalid login credentials') || lower.contains('invalid_credentials')) {
        return 'E-mail ou mot de passe incorrect. Vérifiez votre saisie avec l\'œil.';
      }
      if (lower.contains('email not confirmed')) {
        return 'Votre e-mail n\'est pas encore confirmé. Ouvrez le lien reçu par e-mail.';
      }
      if (lower.contains('password should be at least') || lower.contains('weak_password')) {
        return 'Le mot de passe doit contenir au moins 6 caractères.';
      }
      if (lower.contains('anonymous')) {
        return 'Activez « Allow anonymous sign-ins » dans les paramètres Supabase.';
      }
      return 'Impossible de valider votre compte. Vérifiez vos informations.';
    }
    final raw = e.toString().replaceFirst('Exception: ', '');
    final lower = raw.toLowerCase();
    if (lower.contains('socketfailed') ||
        lower.contains('failed host lookup') ||
        lower.contains('clientexception')) {
      return 'Pas de connexion Internet. Vérifiez votre réseau et réessayez.';
    }
    return raw;
  }

  Future<void> _loginWithCode() async {
    final code = _accessCodeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _error = 'Saisissez votre code d\'accès personnel ou de responsabilité.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (Supabase.instance.client.auth.currentUser == null) {
        await Supabase.instance.client.auth.signInAnonymously();
      }

      final res = await Supabase.instance.client.rpc(
        'login_with_access_code',
        params: {'p_code': code},
      );

      if (res is! Map) {
        throw Exception('Code d\'accès invalide ou désactivé.');
      }

      final churchMap = JsonMap.from(res['church'] as Map);
      final memberMap = JsonMap.from(res['member'] as Map);
      final respRaw = res['responsibility'];
      final respMap = respRaw is Map ? JsonMap.from(respRaw) : null;
      final sessionMode = (res['session_mode'] ?? 'member').toString();

      final church = ChurchModel.fromMap(churchMap);
      final member = MembershipModel.fromMap(memberMap);
      final resp = respMap != null ? ResponsibilitySessionModel.fromMap(respMap) : null;

      await LocalCacheService.saveLastChurch(churchMap);
      await LocalCacheService.saveLastAccessCode(code);

      if (!mounted) return;
      ChurchThemeScope.of(context).applyChurch(church);

      final session = ActiveSessionContext(
        church: church,
        currentMember: member,
        sessionMode: sessionMode,
        activeResponsibility: resp,
        myResponsibilities: resp != null ? [resp] : const [],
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

      final generatedSessionCode = (res['session_code'] ?? '').toString();
      final generatedMemberCode = (res['member_code'] ?? membership.memberCode).toString();
      final generatedChurchCode = (res['code'] ?? church.code).toString();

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
      await LocalCacheService.saveLastAccessCode(
        generatedSessionCode.isNotEmpty ? generatedSessionCode : generatedMemberCode,
      );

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
        _accessCodeCtrl.text =
            generatedSessionCode.isNotEmpty ? generatedSessionCode : generatedMemberCode;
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

  @override
  void dispose() {
    _accessCodeCtrl.dispose();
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
            ? 'Conservez précieusement vos codes d\'accès'
            : 'Entrez votre code unique pour ouvrir votre session';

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
                      radius: 42,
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
                  const SizedBox(height: 24),

                  if (_screenMode == 'login') ...[
                    Card(
                      elevation: 0,
                      color: theme.primary.withValues(alpha: 0.05),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: theme.primary.withValues(alpha: 0.16)),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Pasteur : M001-PAS-XXXX\nResponsabilité : M001-DEP-XXXX\nResponsable (perso) : M001-03-XXXX\nMembre : M001-05-XXXX',
                          style: TextStyle(fontSize: 12.5, height: 1.45),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _accessCodeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Votre code d\'accès unique',
                        hintText: 'Ex: M001-PAS-WD3V',
                        prefixIcon: Icon(Icons.key_outlined),
                      ),
                      onSubmitted: (_) => _busy ? null : _loginWithCode(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _busy ? null : _loginWithCode,
                      icon: _busy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.login),
                      label: const Text('Ouvrir ma session'),
                    ),
                    const SizedBox(height: 14),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _screenMode = 'create';
                        _error = null;
                      }),
                      icon: const Icon(Icons.add_business_outlined),
                      label: const Text('Je suis pasteur : créer mon Église'),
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
                      decoration: const InputDecoration(labelText: 'Terme pour les cellules (ex: Famille)'),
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
                        labelText: 'Mot de passe de création (6+ caractères)',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _obscureNewPassword ? 'Afficher' : 'Masquer',
                          icon: Icon(
                            _obscureNewPassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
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
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Créer mon espace Église'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _screenMode = 'login';
                        _error = null;
                      }),
                      child: const Text('J\'ai déjà un code : me connecter'),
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
                              _codeTile(
                                'Code session admin pasteur (seul accès)',
                                _createdSessionCode,
                                Colors.green.shade800,
                              ),
                            const SizedBox(height: 6),
                            Text(
                              'Copiez et gardez ce code en lieu sûr : il sera votre seul moyen d\'ouvrir votre session pasteur.',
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
                      child: const Text('Aller à l\'écran de connexion'),
                    ),
                  ],
                  const SizedBox(height: 28),
                  Text(
                    'Conçu par le Pasteur DOUKROU JEAN-VICTORIA',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
