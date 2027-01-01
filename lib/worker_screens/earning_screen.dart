import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/sample_data.dart' show formatAmount;
import '../database/database_service.dart';
import '../widgets/widgets.dart';

class EarningsScreen extends StatefulWidget {
  final int initialTab;

  const EarningsScreen({super.key, this.initialTab = 0});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 3, vsync: this, initialIndex: widget.initialTab);

  bool _loading = true;
  bool _submittingWithdrawal = false;
  String? _error;
  List<Map<String, String>> _earnings = const [];
  int _completedJobsCount = 0;

  static const _methods = [
    ('jazzcash', 'JazzCash'),
    ('easypaisa', 'Easypaisa'),
    ('bank_transfer', 'Bank Transfer'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (UserSession.isWorker && !UserSession.canAccessWorkerPortal) {
      setState(() {
        _earnings = const [];
        _completedJobsCount = 0;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        DatabaseService.instance.getMyEarnings(),
        DatabaseService.instance.getMyJobs(),
      ]);
      final items = results[0];
      final jobs = results[1];
      final completed = jobs
          .where((j) =>
              (j['status'] ?? '').trim().toLowerCase().replaceAll(' ', '') ==
              'completed')
          .length;
      if (!mounted) return;
      setState(() {
        _earnings = items;
        _completedJobsCount = completed;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load earnings. Please try again.';
      });
    }
  }

  double _amountValue(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'rs\.?', caseSensitive: false), '').replaceAll(',', '').trim();
    return double.tryParse(cleaned) ?? 0.0;
  }

  String _statusLabel(String raw) {
    final s = raw.trim().toLowerCase();
    if (s == 'paid' || s == 'verified' || s == 'released') return 'Verified';
    if (s == 'pending' || s == 'unverified' || s == 'processing') return 'Pending verification';
    if (s.isEmpty) return 'Pending verification';
    return raw.trim();
  }

  bool _isVerified(String raw) {
    final s = raw.trim().toLowerCase();
    return s == 'paid' || s == 'verified' || s == 'released';
  }

  String _methodLabel(String raw) {
    for (final m in _methods) {
      if (m.$1 == raw.toLowerCase()) return m.$2;
    }
    return raw.isEmpty ? 'Transfer' : raw;
  }

  String _formatDate(dynamic v) {
    if (v is! num || v <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(v.toInt()).toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  double get _verifiedTotal => _earnings
      .where((e) => _isVerified(e['status'] ?? ''))
      .fold<double>(0, (sum, e) => sum + _amountValue(e['amount'] ?? ''));

  double get _pendingTotal => _earnings
      .where((e) => !_isVerified(e['status'] ?? ''))
      .fold<double>(0, (sum, e) => sum + _amountValue(e['amount'] ?? ''));

  double _reservedWithdrawals(List<Map<String, dynamic>> withdrawals) {
    double sum = 0;
    for (final w in withdrawals) {
      final s = (w['status'] ?? 'pending').toString().toLowerCase();
      if (const ['pending', 'reviewing', 'approved', 'paid'].contains(s)) {
        final raw = w['amountValue'];
        sum += raw is num ? raw.toDouble() : _amountValue((w['amount'] ?? '').toString());
      }
    }
    return sum;
  }

  double _paidWithdrawals(List<Map<String, dynamic>> withdrawals) {
    double sum = 0;
    for (final w in withdrawals) {
      final s = (w['status'] ?? '').toString().toLowerCase();
      if (s == 'paid') {
        final raw = w['amountValue'];
        sum += raw is num ? raw.toDouble() : _amountValue((w['amount'] ?? '').toString());
      }
    }
    return sum;
  }

  Future<void> _openWithdrawDialog(double availableBalance) async {
    if (_submittingWithdrawal) return;
    if (availableBalance <= 0) {
      showAppToast(context, 'No verified available balance to withdraw yet.');
      return;
    }

    final amountCtrl = TextEditingController();
    final titleCtrl = TextEditingController(text: UserSession.name);
    final numberCtrl = TextEditingController();
    String selectedMethod = 'jazzcash';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Request Withdrawal'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Available verified balance: Rs. ${formatAmount(availableBalance.floor())}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kGreen),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Amount (Rs.)',
                    hintText: 'e.g. 1000',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedMethod,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Payout Method',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _methods
                      .map((m) => DropdownMenuItem(value: m.$1, child: Text(m.$2, style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedMethod = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Account Title',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: numberCtrl,
                  decoration: InputDecoration(
                    labelText: selectedMethod == 'bank_transfer' ? 'Account Number / IBAN' : 'Mobile Wallet Number',
                    hintText: selectedMethod == 'bank_transfer' ? 'PK00...' : '03001234567',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Requests are verified by Admin before payout is released. Balance is calculated strictly from genuine verified earnings.',
                  style: TextStyle(fontSize: 11, color: kGrey, height: 1.35),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit Request')),
          ],
        ),
      ),
    );

    final amount = amountCtrl.text.replaceAll(',', '').trim();
    final title = titleCtrl.text.trim();
    final number = numberCtrl.text.trim();
    amountCtrl.dispose();
    titleCtrl.dispose();
    numberCtrl.dispose();

    if (ok != true || !mounted) return;
    final parsed = double.tryParse(amount);
    if (parsed == null || parsed <= 0) {
      showAppToast(context, 'Enter a valid withdrawal amount.');
      return;
    }
    if (parsed > availableBalance) {
      showAppToast(context, 'Amount exceeds available verified balance.');
      return;
    }
    if (title.isEmpty || number.length < 6) {
      showAppToast(context, 'Enter valid account title and number.');
      return;
    }

    setState(() => _submittingWithdrawal = true);
    try {
      final res = await DatabaseService.instance.requestWithdrawal(
        amount: amount,
        method: selectedMethod,
        accountTitle: title,
        accountNumber: number,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (res['message'] ?? (res['ok'] == true ? 'Withdrawal requested.' : 'Could not submit withdrawal.')).toString(),
          ),
        ),
      );
      if (res['ok'] == true) {
        _tabController.animateTo(2);
      }
    } finally {
      if (mounted) setState(() => _submittingWithdrawal = false);
    }
  }

  Widget _statusChip(String status) {
    final s = status.trim().toLowerCase();
    Color bg = const Color(0xFFFFF1DC);
    Color fg = const Color(0xFFC77700);
    if (s == 'paid' || s == 'verified' || s == 'released' || s == 'approved') {
      bg = kLightGreen;
      fg = kGreen;
    } else if (s == 'rejected') {
      bg = const Color(0xFFFDECEC);
      fg = const Color(0xFFD64545);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        s.isEmpty ? 'Pending' : status[0].toUpperCase() + status.substring(1),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }

  Widget _miniStat(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark)),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: kGrey)),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(double availableBalance, double paidOut) {
    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ResponsiveWrapper(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF132F3F),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Total Verified Earnings', style: TextStyle(fontSize: 12, color: Colors.white70)),
                    const SizedBox(height: 4),
                    Text(
                      'Rs. ${formatAmount(_verifiedTotal.round())}',
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Available balance: Rs. ${formatAmount(availableBalance.round())}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF2EC48A), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _miniStat('Rs. ${formatAmount(_pendingTotal.round())}', 'Pending Payments'),
                  const SizedBox(width: 8),
                  _miniStat('$_completedJobsCount', 'Completed Jobs'),
                  const SizedBox(width: 8),
                  _miniStat('Rs. ${formatAmount(paidOut.round())}', 'Withdrawn'),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Only real verified payment records update your earnings and wallet balance.',
                style: TextStyle(fontSize: 11, color: kGrey, height: 1.4),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                text: _submittingWithdrawal ? 'Submitting...' : 'Request Withdrawal',
                onPressed: _submittingWithdrawal ? null : () => _openWithdrawDialog(availableBalance),
              ),
              const SizedBox(height: 20),
              Text('Earnings History', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark)),
              const SizedBox(height: 10),
              if (_loading)
                const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Column(children: [
                      Text(_error!, style: TextStyle(color: kGrey)),
                      const SizedBox(height: 10),
                      SmallButton(text: 'Retry', filled: true, onPressed: _load),
                    ]),
                  ),
                )
              else if (_earnings.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kBorder),
                    color: kCard,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('No verified payments yet.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark)),
                    const SizedBox(height: 6),
                    Text(
                      'Completed jobs do not auto-fabricate earnings. When a client payment is verified by the trusted backend workflow, it appears here.',
                      style: TextStyle(fontSize: 12, color: kGrey, height: 1.45),
                    ),
                  ]),
                )
              else
                ..._earnings.map((e) {
                  final title = (e['title'] ?? 'Task payment').trim();
                  final date = (e['date'] ?? '').trim();
                  final amount = (e['amount'] ?? '').trim();
                  final status = (e['status'] ?? '').trim();
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kCard,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title.isEmpty ? 'Task payment' : title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kDark)),
                            const SizedBox(height: 2),
                            Text(date.isEmpty ? 'Date not available' : date, style: TextStyle(fontSize: 11, color: kGrey)),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(
                            amount.isEmpty ? 'Rs. 0' : (amount.toLowerCase().contains('rs') ? amount : 'Rs. $amount'),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kDark),
                          ),
                          const SizedBox(height: 4),
                          _statusChip(_statusLabel(status)),
                        ]),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWalletTab(double availableBalance, List<Map<String, dynamic>> withdrawals) {
    final txns = <Map<String, dynamic>>[];
    for (final e in _earnings) {
      final verified = _isVerified(e['status'] ?? '');
      txns.add({
        'type': 'credit',
        'title': (e['title'] ?? 'Task payment').trim(),
        'amount': _amountValue(e['amount'] ?? ''),
        'status': _statusLabel(e['status'] ?? ''),
        'date': (e['date'] ?? '').trim(),
        'verified': verified,
      });
    }
    for (final w in withdrawals) {
      final raw = w['amountValue'];
      txns.add({
        'type': 'debit',
        'title': 'Withdrawal · ${_methodLabel((w['method'] ?? '').toString())}',
        'amount': raw is num ? raw.toDouble() : _amountValue((w['amount'] ?? '').toString()),
        'status': (w['payoutStatus'] ?? w['status'] ?? 'pending').toString(),
        'date': _formatDate(w['createdAt']),
        'verified': (w['status'] ?? '').toString().toLowerCase() == 'paid',
      });
    }

    return SingleChildScrollView(
      child: ResponsiveWrapper(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Available Balance', style: TextStyle(fontSize: 12, color: kGrey)),
                      const SizedBox(height: 4),
                      Text(
                        'Rs. ${formatAmount(availableBalance.round())}',
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: kGreen),
                      ),
                    ]),
                  ),
                  SmallButton(
                    text: 'Withdraw',
                    filled: true,
                    onPressed: _submittingWithdrawal ? null : () => _openWithdrawDialog(availableBalance),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('Transaction History', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark)),
            const SizedBox(height: 10),
            if (txns.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                child: Text('No wallet transactions yet.', style: TextStyle(fontSize: 13, color: kGrey)),
              )
            else
              ...txns.map((t) {
                final isCredit = t['type'] == 'credit';
                final amt = (t['amount'] as double).round();
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isCredit ? kLightGreen : const Color(0xFFFDECEC),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isCredit ? Icons.arrow_downward : Icons.arrow_upward,
                          size: 18,
                          color: isCredit ? kGreen : const Color(0xFFD64545),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kDark)),
                          Text((t['date'] as String).isEmpty ? 'Pending' : t['date'] as String, style: TextStyle(fontSize: 11, color: kGrey)),
                        ]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(
                          '${isCredit ? '+' : '-'} Rs. ${formatAmount(amt)}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isCredit ? kGreen : const Color(0xFFD64545),
                          ),
                        ),
                        const SizedBox(height: 3),
                        _statusChip(t['status'] as String),
                      ]),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildWithdrawalsTab(double availableBalance, List<Map<String, dynamic>> withdrawals) {
    return SingleChildScrollView(
      child: ResponsiveWrapper(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PrimaryButton(
              text: _submittingWithdrawal ? 'Submitting...' : 'New Withdrawal Request',
              onPressed: _submittingWithdrawal ? null : () => _openWithdrawDialog(availableBalance),
            ),
            const SizedBox(height: 8),
            Text(
              'Available balance: Rs. ${formatAmount(availableBalance.round())}',
              style: TextStyle(fontSize: 12, color: kGrey),
            ),
            const SizedBox(height: 16),
            Text('Payout Requests', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark)),
            const SizedBox(height: 10),
            if (withdrawals.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                child: Text(
                  'No withdrawal requests yet. Once you have verified earnings, request a payout via JazzCash, Easypaisa, or Bank Transfer.',
                  style: TextStyle(fontSize: 12, color: kGrey, height: 1.4),
                ),
              )
            else
              ...withdrawals.map((w) {
                final amount = (w['amount'] ?? '0').toString();
                final method = _methodLabel((w['method'] ?? '').toString());
                final status = (w['payoutStatus'] ?? w['status'] ?? 'pending').toString();
                final acctTitle = (w['accountTitle'] ?? '').toString();
                final acctNum = (w['accountNumber'] ?? '').toString();
                final payoutRef = (w['payoutRef'] ?? '').toString().trim();
                final resolution = (w['resolution'] ?? '').toString().trim();
                final date = _formatDate(w['createdAt']);
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Rs. $amount',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark),
                            ),
                          ),
                          _statusChip(status),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('$method · $acctTitle ($acctNum)', style: TextStyle(fontSize: 12, color: kGrey)),
                      if (date.isNotEmpty)
                        Text('Requested: $date', style: TextStyle(fontSize: 11, color: kGrey)),
                      if (payoutRef.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('Payout Ref: $payoutRef', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kGreen)),
                        ),
                      if (resolution.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('Note: $resolution', style: TextStyle(fontSize: 11, color: kDark)),
                        ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    if (UserSession.isWorker && !UserSession.canAccessWorkerPortal) {
      return Scaffold(
        backgroundColor: kSurface,
        appBar: kaamAppBar('Earnings & Wallet'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Worker admin approval is required before accessing earnings and wallet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: kGrey),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: kSurface,
      appBar: AppBar(
        backgroundColor: kSurface,
        foregroundColor: kDark,
        elevation: 0,
        title: Text('Earnings & Wallet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        bottom: TabBar(
          controller: _tabController,
          labelColor: kGreen,
          unselectedLabelColor: kGrey,
          indicatorColor: kGreen,
          tabs: const [
            Tab(text: 'Earnings'),
            Tab(text: 'Wallet'),
            Tab(text: 'Withdrawals'),
          ],
        ),
      ),
      body: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: DatabaseService.instance.watchMyWithdrawals(),
          builder: (context, wSnap) {
            final withdrawals = wSnap.data ?? const <Map<String, dynamic>>[];
            final reserved = _reservedWithdrawals(withdrawals);
            final paidOut = _paidWithdrawals(withdrawals);
            final availableBalance = (_verifiedTotal - reserved).clamp(0.0, double.infinity);

            return TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(availableBalance, paidOut),
                _buildWalletTab(availableBalance, withdrawals),
                _buildWithdrawalsTab(availableBalance, withdrawals),
              ],
            );
          },
        ),
      ),
    );
  }
}
