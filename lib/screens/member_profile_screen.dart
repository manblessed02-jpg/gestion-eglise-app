import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/constants.dart';
import '../models/models.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class MemberProfileScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const MemberProfileScreen({super.key, required this.session});

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  final _service = SupabaseService();
  final _picker = ImagePicker();

  late final TextEditingController _phoneCtrl;
  late final TextEditingController _quarterCtrl;
  late final TextEditingController _communeCtrl;
  late final TextEditingController _professionCtrl;
  late bool _consent;
  String? _photoUrl;
  bool _saving = false;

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
  }

  Future<void> _pickPhoto() async {
    final file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 85);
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
      await _service.updateMemberProfile(widget.session.currentMember.id, {'photo_url': url});
      setState(() => _photoUrl = url);
      if (mounted) showAppSnack(context, 'Photo personnelle mise à jour.');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Erreur : $e', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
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
    } catch (e) {
      if (mounted) showAppSnack(context, 'Erreur : $e', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: Stack(
            children: [
              CircleAvatar(
                radius: 44,
                backgroundImage: (_photoUrl != null && _photoUrl!.isNotEmpty) ? NetworkImage(_photoUrl!) : null,
                child: (_photoUrl == null || _photoUrl!.isEmpty) ? const Icon(Icons.person, size: 44) : null,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: CircleAvatar(
                  radius: 16,
                  child: IconButton(
                    icon: const Icon(Icons.camera_alt, size: 16),
                    onPressed: _saving ? null : _pickPhoto,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(m.fullName, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        Text(
          '${m.memberCode} • ${RoleCodes.label(m.roleCode)}',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade600),
        ),
        const SizedBox(height: 16),
        if (widget.session.myResponsibilities.isNotEmpty) ...[
          const Text('Mes responsabilités actives', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...widget.session.myResponsibilities.map((r) => Card(
                child: ListTile(
                  leading: Icon(ResponsibilityTypes.icon(r.responsibilityType)),
                  title: Text(r.title),
                  subtitle: Text('Code session : ${r.sessionCode}'),
                ),
              )),
          const SizedBox(height: 14),
        ],
        const Text('Compléter ma fiche', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Téléphone')),
        const SizedBox(height: 10),
        TextField(controller: _quarterCtrl, decoration: const InputDecoration(labelText: 'Quartier / Adresse')),
        const SizedBox(height: 10),
        TextField(controller: _communeCtrl, decoration: const InputDecoration(labelText: 'Commune')),
        const SizedBox(height: 10),
        TextField(controller: _professionCtrl, decoration: const InputDecoration(labelText: 'Fonction ou métier')),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Je consens à partager mes informations facultatives avec mon Église'),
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
