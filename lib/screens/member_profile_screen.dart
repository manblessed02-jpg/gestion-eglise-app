import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/constants.dart';
import '../core/theme_provider.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';
import 'branding_settings_screen.dart';

class MemberProfileScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const MemberProfileScreen({super.key, required this.session});

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  final _service = SupabaseService();
  final _picker = ImagePicker();

  static const List<Color> _primaryPalette = [
    Color(0xFF0F766E),
    Color(0xFF1D4ED8),
    Color(0xFF7C3AED),
    Color(0xFFBE123C),
    Color(0xFF15803D),
    Color(0xFF9A3412),
    Color(0xFF334155),
  ];

  static const List<Color> _accentPalette = [
    Color(0xFFF59E0B),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFFEC4899),
    Color(0xFF6366F1),
    Color(0xFFEF4444),
  ];

  static const List<Color> _bgPalette = [
    Color(0xFFF8FAFC),
    Color(0xFFF0FDF4),
    Color(0xFFEFF6FF),
    Color(0xFFFAF5FF),
    Color(0xFFFFFBEB),
    Color(0xFFFFF1F2),
  ];

  late final TextEditingController _phoneCtrl;
  late final TextEditingController _quarterCtrl;
  late final TextEditingController _communeCtrl;
  late final TextEditingController _professionCtrl;
  late bool _consent;
  String? _photoUrl;
  String? _bannerUrl;
  bool _saving = false;
  bool _themeLoaded = false;

  String get _sessionKey =>
      '${widget.session.church.id}_${widget.session.currentMember.memberCode}';

  @override
  void initState() {
    super.initState();
    final m = widget.session.currentMember;
    _phoneCtrl = TextEditingController(text: m.phone ?? '');
    _quarterCtrl = TextEditingController(text: m.addressQuarter ?? '');
    _communeCtrl = TextEditingController(text: m.commune ?? '');
    _professionCtrl = TextEditingController(text: m.profession ?? '');
    _consent = m.consentOptionalData;
    _photoUrl = m.photoUrl;
    _bannerUrl = widget.session.church.bannerUrl;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_themeLoaded) {
      _themeLoaded = true;
      final ctrl = ChurchThemeScope.of(context);
      ctrl.loadSessionTheme(_sessionKey).then((_) {
        if (!mounted) return;
        setState(() {
          if (ctrl.sessionBannerUrl != null &&
              ctrl.sessionBannerUrl!.isNotEmpty) {
            _bannerUrl = ctrl.sessionBannerUrl;
          }
        });
      });
    }
  }

  Future<void> _pickPhoto() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 600,
      imageQuality: 85,
    );
    if (file == null) return;
    setState(() => _saving = true);
    try {
      final bytes = await file.readAsBytes();
      final folder = widget.session.isPastor ? 'pastors' : 'members';
      final url = await _service.uploadChurchAsset(
        churchId: widget.session.church.id,
        folder: folder,
        fileName: '${widget.session.currentMember.id}.jpg',
        bytes: bytes,
      );
      await _service.updateMemberProfile(
        widget.session.currentMember.id,
        {'photo_url': url},
      );
      setState(() => _photoUrl = url);
      if (mounted) showAppSnack(context, 'Photo personnelle mise à jour.');
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Impossible de mettre à jour la photo.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removePhoto() async {
    setState(() => _saving = true);
    try {
      await _service.updateMemberProfile(
        widget.session.currentMember.id,
        {'photo_url': null},
      );
      setState(() => _photoUrl = null);
      if (mounted) showAppSnack(context, 'Photo personnelle retirée.');
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Impossible de retirer la photo.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickBanner() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 85,
    );
    if (file == null) return;
    setState(() => _saving = true);
    try {
      final bytes = await file.readAsBytes();
      final url = await _service.uploadChurchAsset(
        churchId: widget.session.church.id,
        folder: 'banners',
        fileName: 'session_${widget.session.currentMember.id}.jpg',
        bytes: bytes,
      );
      if (!mounted) return;
      await ChurchThemeScope.of(context).saveSessionBanner(
        sessionKey: _sessionKey,
        bannerUrl: url,
      );
      setState(() => _bannerUrl = url);
      showAppSnack(context, 'Bannière personnelle mise à jour.');
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Impossible de mettre à jour la bannière.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeBanner() async {
    await ChurchThemeScope.of(context).saveSessionBanner(
      sessionKey: _sessionKey,
      bannerUrl: null,
    );
    if (mounted) {
      setState(() => _bannerUrl = null);
      showAppSnack(context, 'Bannière personnelle retirée.');
    }
  }

  Future<void> _applySessionColor({
    Color? primary,
    Color? accent,
    Color? background,
  }) async {
    final ctrl = ChurchThemeScope.of(context);
    await ctrl.saveSessionColors(
      sessionKey: _sessionKey,
      primary: primary ?? ctrl.primary,
      accent: accent ?? ctrl.accent,
      background: background ?? ctrl.background,
    );
  }

  Future<void> _resetColors() async {
    await ChurchThemeScope.of(context).clearSessionColors(
      _sessionKey,
      widget.session.church,
    );
    if (mounted) {
      showAppSnack(
        context,
        'Couleurs de l\'église rétablies pour cette session.',
      );
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _service.updateMemberProfile(widget.session.currentMember.id, {
        'phone': _phoneCtrl.text.trim(),
        'address_quarter': _quarterCtrl.text.trim(),
        'commune': _communeCtrl.text.trim(),
        'profession': _professionCtrl.text.trim(),
        'consent_optional_data': _consent,
      });
      if (mounted) showAppSnack(context, 'Fiche personnelle enregistrée.');
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Impossible d\'enregistrer la fiche.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildColorRow({
    required String label,
    required List<Color> colors,
    required Color selected,
    required ValueChanged<Color> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: colors.map((c) {
            final isActive = c.toARGB32() == selected.toARGB32();
            return InkWell(
              onTap: () => onSelected(c),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isActive ? Colors.black87 : Colors.grey.shade300,
                    width: isActive ? 2.5 : 1,
                  ),
                ),
                child: isActive
                    ? Icon(
                        Icons.check,
                        size: 18,
                        color: c.computeLuminance() > 0.6
                            ? Colors.black87
                            : Colors.white,
                      )
                    : null,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _quarterCtrl.dispose();
    _communeCtrl.dispose();
    _professionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.session.currentMember;
    final themeCtrl = ChurchThemeScope.of(context);
    final primary = themeCtrl.primary;
    final hasBanner = _bannerUrl != null && _bannerUrl!.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          height: 148,
          decoration: BoxDecoration(
            color: primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(18),
            image: hasBanner
                ? DecorationImage(
                    image: NetworkImage(_bannerUrl!),
                    fit: BoxFit.cover,
                  )
                : null,
          ),
          child: Stack(
            children: [
              Positioned(
                top: 10,
                left: 10,
                child: ChurchLogoAvatar(
                  logoUrl: widget.session.church.logoUrl,
                  initials: widget.session.church.initials,
                  color: primary,
                  radius: 20,
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        tooltip: 'Modifier ma bannière',
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.wallpaper,
                          size: 17,
                          color: Colors.white,
                        ),
                        onPressed: _saving ? null : _pickBanner,
                      ),
                    ),
                    if (hasBanner) ...[
                      const SizedBox(width: 6),
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: Colors.black54,
                        child: IconButton(
                          tooltip: 'Supprimer ma bannière',
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 17,
                            color: Colors.white,
                          ),
                          onPressed: _saving ? null : _removeBanner,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 42,
                        backgroundColor: Colors.white,
                        child: CircleAvatar(
                          radius: 39,
                          backgroundImage:
                              (_photoUrl != null && _photoUrl!.isNotEmpty)
                                  ? NetworkImage(_photoUrl!)
                                  : null,
                          child: (_photoUrl == null || _photoUrl!.isEmpty)
                              ? const Icon(Icons.person, size: 40)
                              : null,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: CircleAvatar(
                          radius: 15,
                          backgroundColor: primary,
                          child: IconButton(
                            tooltip: 'Modifier ma photo',
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.camera_alt,
                              size: 15,
                              color: Colors.white,
                            ),
                            onPressed: _saving ? null : _pickPhoto,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_photoUrl != null && _photoUrl!.isNotEmpty)
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              onPressed: _saving ? null : _removePhoto,
              icon: const Icon(Icons.delete_outline, size: 16),
              label: const Text('Retirer ma photo'),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          m.fullName,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        Text(
          '${m.memberCode} • ${RoleCodes.label(m.roleCode)}',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade600),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.palette_outlined, color: primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Personnaliser ma session',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Ces couleurs et cette bannière sont propres à votre session.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                _buildColorRow(
                  label: 'Couleur principale',
                  colors: _primaryPalette,
                  selected: themeCtrl.primary,
                  onSelected: (c) => _applySessionColor(primary: c),
                ),
                const SizedBox(height: 12),
                _buildColorRow(
                  label: 'Couleur d\'accent',
                  colors: _accentPalette,
                  selected: themeCtrl.accent,
                  onSelected: (c) => _applySessionColor(accent: c),
                ),
                const SizedBox(height: 12),
                _buildColorRow(
                  label: 'Arrière-plan',
                  colors: _bgPalette,
                  selected: themeCtrl.background,
                  onSelected: (c) => _applySessionColor(background: c),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _resetColors,
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: const Text('Rétablir les couleurs de l\'église'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (widget.session.isPastor)
          Card(
            child: ListTile(
              leading: ChurchLogoAvatar(
                logoUrl: widget.session.church.logoUrl,
                initials: widget.session.church.initials,
                color: primary,
                radius: 20,
              ),
              title: const Text(
                'Logo & identité de l\'église',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Réservé au pasteur'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      BrandingSettingsScreen(session: widget.session),
                ),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Le logo de l\'église est géré uniquement par le pasteur.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
        const SizedBox(height: 12),
        if (widget.session.myResponsibilities.isNotEmpty) ...[
          const Text(
            'Mes responsabilités actives',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...widget.session.myResponsibilities.map(
            (r) => Card(
              child: ListTile(
                leading: Icon(ResponsibilityTypes.icon(r.responsibilityType)),
                title: Text(r.title),
                subtitle: Text('Code session : ${r.sessionCode}'),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        const Text(
          'Compléter ma fiche',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Téléphone'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _quarterCtrl,
          decoration: const InputDecoration(labelText: 'Quartier / Adresse'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _communeCtrl,
          decoration: const InputDecoration(labelText: 'Commune'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _professionCtrl,
          decoration: const InputDecoration(labelText: 'Fonction ou métier'),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Je consens à partager mes informations facultatives avec mon Église',
          ),
          value: _consent,
          onChanged: (v) => setState(() => _consent = v ?? false),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Mettre à jour ma fiche'),
        ),
      ],
    );
  }
}
