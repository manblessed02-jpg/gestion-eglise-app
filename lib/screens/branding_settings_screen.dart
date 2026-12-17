import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/constants.dart';
import '../core/theme_provider.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class BrandingSettingsScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const BrandingSettingsScreen({super.key, required this.session});

  @override
  State<BrandingSettingsScreen> createState() => _BrandingSettingsScreenState();
}

class _BrandingSettingsScreenState extends State<BrandingSettingsScreen> {
  final _service = SupabaseService();
  final _picker = ImagePicker();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _cellTermCtrl;
  late final TextEditingController _daysCtrl;
  late final TextEditingController _minPresencesCtrl;
  late final TextEditingController _windowCtrl;

  late Color _primary;
  late Color _accent;
  late Color _background;
  late Color _buttonColor;
  late Color _menuColor;
  late Color _iconColor;
  late Color _activeColor;
  late String _titheMode;
  late bool _requireValidation;
  late bool _usesCells;
  String? _logoUrl;
  bool _saving = false;

  static const List<Color> _palette = [
    Color(0xFF0F766E),
    Color(0xFF1E3A8A),
    Color(0xFF6D28D9),
    Color(0xFFB45309),
    Color(0xFFBE123C),
    Color(0xFF047857),
    Color(0xFF334155),
    Color(0xFFF59E0B),
    Color(0xFF10B981),
    Color(0xFF3B82F6),
    Color(0xFFF8FAFC),
    Color(0xFFFFFFFF),
  ];

  @override
  void initState() {
    super.initState();
    final c = widget.session.church;
    _usesCells = c.usesCells;
    _nameCtrl = TextEditingController(text: c.name);
    _cellTermCtrl = TextEditingController(text: c.usesCells ? c.cellTerm : 'Cellule');
    _daysCtrl = TextEditingController(text: c.regularityThresholdDays.toString());
    _minPresencesCtrl = TextEditingController(text: c.regularityMinPresences.toString());
    _windowCtrl = TextEditingController(text: c.regularityWindowMeetings.toString());

    _primary = parseHexColor(c.primaryColor, const Color(0xFF0F766E));
    _accent = parseHexColor(c.accentColor, const Color(0xFFF59E0B));
    _background = parseHexColor(c.backgroundColor, const Color(0xFFF8FAFC));
    _buttonColor = parseHexColor(c.buttonColor, _primary);
    _menuColor = parseHexColor(c.menuColor, Colors.white);
    _iconColor = parseHexColor(c.iconColor, _primary);
    _activeColor = parseHexColor(c.activeColor, _accent);
    _titheMode = c.titheMode;
    _requireValidation = c.requireReportValidation;
    _logoUrl = c.logoUrl;
  }

  void _preview() {
    ChurchThemeScope.of(context).applyPreview(
      primary: _primary,
      accent: _accent,
      background: _background,
      buttonColor: _buttonColor,
      menuColor: _menuColor,
      iconColor: _iconColor,
      activeColor: _activeColor,
    );
  }

  Future<void> _pickLogo() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );
    if (file == null) return;
    setState(() => _saving = true);
    try {
      final bytes = await file.readAsBytes();
      final ext = file.name.split('.').last.toLowerCase();
      final url = await _service.uploadChurchAsset(
        churchId: widget.session.church.id,
        folder: 'logos',
        fileName: 'church_logo.$ext',
        bytes: bytes,
        contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
      );
      setState(() => _logoUrl = url);
      if (mounted) showAppSnack(context, 'Logo téléversé. Pensez à enregistrer.');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Impossible d\'envoyer le logo.', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final term = !_usesCells
          ? 'Aucune'
          : (_cellTermCtrl.text.trim().isEmpty ? 'Cellule' : _cellTermCtrl.text.trim());
      await _service.updateChurchBranding(widget.session.church.id, {
        'name': _nameCtrl.text.trim(),
        'cell_term': term,
        'logo_url': _logoUrl,
        'primary_color': colorToHex(_primary),
        'accent_color': colorToHex(_accent),
        'background_color': colorToHex(_background),
        'button_color': colorToHex(_buttonColor),
        'menu_color': colorToHex(_menuColor),
        'icon_color': colorToHex(_iconColor),
        'active_color': colorToHex(_activeColor),
        'tithe_mode': _titheMode,
        'regularity_threshold_days': int.tryParse(_daysCtrl.text) ?? 60,
        'regularity_min_presences': int.tryParse(_minPresencesCtrl.text) ?? 4,
        'regularity_window_meetings': int.tryParse(_windowCtrl.text) ?? 8,
        'require_report_validation': _requireValidation,
      });
      _preview();
      if (mounted) {
        showAppSnack(context, 'Identité visuelle et paramètres enregistrés.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'Impossible d\'enregistrer les paramètres.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _colorRow(String label, Color selected, ValueChanged<Color> onPick) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _palette.map((col) {
              final active = col.toARGB32() == selected.toARGB32();
              return GestureDetector(
                onTap: () {
                  onPick(col);
                  _preview();
                },
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: col,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: active ? Colors.black : Colors.grey.shade400,
                      width: active ? 2.5 : 1,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _cellTermCtrl.dispose();
    _daysCtrl.dispose();
    _minPresencesCtrl.dispose();
    _windowCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Identité visuelle & Paramètres')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _primary,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                ChurchLogoAvatar(
                  logoUrl: _logoUrl,
                  initials: widget.session.church.initials,
                  color: _primary,
                  radius: 26,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _nameCtrl.text,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      const Text(
                        'Aperçu en direct de votre espace',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _pickLogo,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Choisir le logo'),
                ),
              ),
              const SizedBox(width: 8),
              if (_logoUrl != null && _logoUrl!.isNotEmpty)
                IconButton(
                  tooltip: 'Supprimer le logo',
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => setState(() => _logoUrl = null),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Nom de l\'Église'),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fonctionner avec des cellules / familles'),
            subtitle: Text(
              _usesCells
                  ? 'Actif : vous pouvez en créer autant que souhaité.'
                  : 'Désactivé : les menus liés aux cellules sont masqués.',
              style: const TextStyle(fontSize: 12),
            ),
            value: _usesCells,
            onChanged: (v) => setState(() => _usesCells = v),
          ),
          if (_usesCells) ...[
            const SizedBox(height: 6),
            TextField(
              controller: _cellTermCtrl,
              decoration: const InputDecoration(
                labelText: 'Nom utilisé (ex : Cellule, Famille, Groupe)',
              ),
            ),
          ],
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _titheMode,
            decoration: const InputDecoration(labelText: 'Mode de gestion des dîmes'),
            items: const [
              DropdownMenuItem(value: 'nominatif', child: Text('Nominatif (membre voit ses dîmes)')),
              DropdownMenuItem(value: 'anonyme', child: Text('Anonyme (aucun nom enregistré)')),
            ],
            onChanged: (v) => setState(() => _titheMode = v ?? 'nominatif'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Validation pastorale des rapports'),
            value: _requireValidation,
            onChanged: (v) => setState(() => _requireValidation = v),
          ),
          const SizedBox(height: 12),
          const Text(
            'Palette de couleurs de votre Église',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          _colorRow('Couleur principale', _primary, (c) => setState(() => _primary = c)),
          _colorRow('Couleur secondaire / accent', _accent, (c) => setState(() => _accent = c)),
          _colorRow('Couleur des boutons', _buttonColor, (c) => setState(() => _buttonColor = c)),
          _colorRow('Couleur des icônes', _iconColor, (c) => setState(() => _iconColor = c)),
          _colorRow('Éléments actifs', _activeColor, (c) => setState(() => _activeColor = c)),
          _colorRow('Arrière-plan', _background, (c) => setState(() => _background = c)),
          _colorRow('Barre de menus', _menuColor, (c) => setState(() => _menuColor = c)),
          const SizedBox(height: 10),
          const Text(
            'Seuil de régularité des nouveaux venus',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _daysCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Jours (ex: 60)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _minPresencesCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Min. présences'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _windowCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Sur X réunions'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Enregistrer l\'identité visuelle'),
          ),
        ],
      ),
    );
  }
}
