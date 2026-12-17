import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../core/constants.dart';
import '../models/models.dart';
import '../services/pdf_service.dart';
import '../services/supabase_service.dart';
import '../widgets/common_widgets.dart';

class FinancesScreen extends StatefulWidget {
  final ActiveSessionContext session;
  const FinancesScreen({super.key, required this.session});

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  final _service = SupabaseService();
  final _picker = ImagePicker();
  List<FinancialTransactionModel> _txs = [];
  List<MembershipModel> _members = [];
  bool _loading = true;
  bool _sendingReport = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        _service
            .fetchTransactions(widget.session.church.id)
            .timeout(const Duration(seconds: 10)),
        _service
            .fetchMembers(widget.session.church.id)
            .timeout(const Duration(seconds: 10)),
      ]);
      if (!mounted) return;
      setState(() {
        _txs = res[0] as List<FinancialTransactionModel>;
        _members = res[1] as List<MembershipModel>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      showAppSnack(context, 'Impossible de charger les finances.', isError: true);
    }
  }

  double get _income =>
      _txs.where((t) => t.txType == 'income').fold(0, (a, b) => a + b.amount);
  double get _expense =>
      _txs.where((t) => t.txType == 'expense').fold(0, (a, b) => a + b.amount);

  Future<void> _sendFinanceReportOneClick() async {
    final fmt = NumberFormat('#,##0', 'fr_FR');
    final balance = _income - _expense;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Envoyer le rapport au pasteur ?'),
        content: Text(
          'Bilan du $today :\n'
          '• Opérations : ${_txs.length}\n'
          '• Entrées : ${fmt.format(_income)} F\n'
          '• Sorties : ${fmt.format(_expense)} F\n'
          '• Solde : ${fmt.format(balance)} F',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.send, size: 18),
            label: const Text('Valider & envoyer'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    setState(() => _sendingReport = true);
    try {
      await _service.submitReport(
        churchId: widget.session.church.id,
        reportType: 'finance',
        reportDate: today,
        subject: 'Rapport financier du $today',
        location: widget.session.church.name,
        participantsCount: _txs.length,
        summary:
            'Total entrées : ${fmt.format(_income)} F\n'
            'Total sorties : ${fmt.format(_expense)} F\n'
            'Solde actuel : ${fmt.format(balance)} F\n'
            'Nombre d\'opérations enregistrées : ${_txs.length}',
        observations:
            'Transmis en 1 clic par ${widget.session.currentMember.fullName}.',
      );
      if (mounted) {
        showAppSnack(context, 'Rapport financier envoyé au pasteur.');
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Impossible d\'envoyer le rapport.', isError: true);
      }
    } finally {
      if (mounted) setState(() => _sendingReport = false);
    }
  }

  Future<void> _addTransaction() async {
    String txType = 'income';
    String category = 'offrandes';
    String? memberId;
    String? receiptUrl;
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final isAnonChurch = widget.session.church.isAnonymousTithe;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cats = txType == 'income'
              ? FinanceCategories.income
              : FinanceCategories.expense;
          if (!cats.any((c) => c['value'] == category)) {
            category = cats.first['value']!;
          }
          return AlertDialog(
            title: const Text('Nouvelle opération financière'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'income', label: Text('Entrée')),
                      ButtonSegment(value: 'expense', label: Text('Sortie')),
                    ],
                    selected: {txType},
                    onSelectionChanged: (s) => setLocal(() => txType = s.first),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Catégorie'),
                    items: cats
                        .map((c) => DropdownMenuItem(
                              value: c['value'],
                              child: Text(c['label']!),
                            ))
                        .toList(),
                    onChanged: (v) => setLocal(() => category = v ?? category),
                  ),
                  const SizedBox(height: 8),
                  if (category == 'dimes' && isAnonChurch)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Mode anonyme actif : aucun nom de membre ne sera associé.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  if (category == 'dimes' && !isAnonChurch && _members.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: memberId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Membre (dîme nominative)',
                      ),
                      items: _members
                          .map((m) => DropdownMenuItem(
                                value: m.id,
                                child: Text('${m.fullName} (${m.memberCode})'),
                              ))
                          .toList(),
                      onChanged: (v) => setLocal(() => memberId = v),
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Montant (XOF) *'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.receipt_long),
                    label: Text(
                      receiptUrl != null ? 'Justificatif ajouté' : 'Photo du justificatif',
                    ),
                    onPressed: () async {
                      final file = await _picker.pickImage(
                        source: ImageSource.gallery,
                        maxWidth: 1000,
                        imageQuality: 80,
                      );
                      if (file == null) return;
                      final bytes = await file.readAsBytes();
                      final url = await _service.uploadChurchAsset(
                        churchId: widget.session.church.id,
                        folder: 'receipts',
                        fileName: 'rec_${DateTime.now().millisecondsSinceEpoch}.jpg',
                        bytes: bytes,
                      );
                      setLocal(() => receiptUrl = url);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Enregistrer'),
              ),
            ],
          );
        },
      ),
    );

    final amount =
        double.tryParse(amountCtrl.text.replaceAll(',', '.').trim()) ?? 0;
    if (ok == true && amount > 0) {
      try {
        await _service.addTransaction(
          churchId: widget.session.church.id,
          txType: txType,
          category: category,
          amount: amount,
          txDate: DateFormat('yyyy-MM-dd').format(DateTime.now()),
          description: descCtrl.text,
          receiptUrl: receiptUrl,
          memberMembershipId:
              (category == 'dimes' && !isAnonChurch) ? memberId : null,
          isAnonymousTithe: (category == 'dimes' && isAnonChurch),
        );
        if (mounted) showAppSnack(context, 'Opération enregistrée.');
        _load();
      } catch (_) {
        if (mounted) {
          showAppSnack(
            context,
            'Impossible d\'enregistrer l\'opération.',
            isError: true,
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0', 'fr_FR');
    final balance = _income - _expense;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trésorerie & Finances'),
        actions: [
          if (widget.session.canExportPdf)
            IconButton(
              tooltip: 'Exporter bilan PDF',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () => PdfService.shareFinanceReport(
                church: widget.session.church,
                transactions: _txs,
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _miniKpi(
                        'Entrées',
                        '${fmt.format(_income)} F',
                        Colors.green.shade700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _miniKpi(
                        'Sorties',
                        '${fmt.format(_expense)} F',
                        Colors.red.shade700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _miniKpi(
                        'Solde',
                        '${fmt.format(balance)} F',
                        Colors.teal.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (!widget.session.isPastor)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FilledButton.icon(
                      onPressed: _sendingReport ? null : _sendFinanceReportOneClick,
                      icon: _sendingReport
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send),
                      label: const Text('Envoyer le rapport au pasteur (1 clic)'),
                    ),
                  ),
                Text(
                  'Mode des dîmes : ${widget.session.church.isAnonymousTithe ? "Anonyme (aucun suivi individuel)" : "Nominatif"}',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 12),
                if (_txs.isEmpty)
                  const EmptyStateView(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Aucune opération',
                    subtitle: 'Saisissez les entrées et sorties autorisées.',
                  )
                else
                  ..._txs.map((tx) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor:
                                (tx.txType == 'income' ? Colors.green : Colors.red)
                                    .withValues(alpha: 0.12),
                            child: Icon(
                              tx.txType == 'income'
                                  ? Icons.arrow_downward
                                  : Icons.arrow_upward,
                              color: tx.txType == 'income'
                                  ? Colors.green.shade700
                                  : Colors.red.shade700,
                            ),
                          ),
                          title: Text(
                            FinanceCategories.label(tx.category),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${tx.txDate} • ${tx.description ?? (tx.isAnonymousTithe ? 'Anonyme' : '')}',
                          ),
                          trailing: Text(
                            '${tx.txType == 'income' ? '+' : '-'}${fmt.format(tx.amount)} F',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: tx.txType == 'income'
                                  ? Colors.green.shade700
                                  : Colors.red.shade700,
                            ),
                          ),
                        ),
                      )),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addTransaction,
        icon: const Icon(Icons.add),
        label: const Text('Saisir'),
      ),
    );
  }

  Widget _miniKpi(String label, String value, Color color) => Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
}
