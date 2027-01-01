import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/chat_screen.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'my_job_screen.dart';
import 'send_offer_screen.dart';

class MyOffersScreen extends StatefulWidget {
  const MyOffersScreen({super.key});

  @override
  State<MyOffersScreen> createState() => _MyOffersScreenState();
}

class _MyOffersScreenState extends State<MyOffersScreen> {
  final filters = ['All', 'Pending', 'Accepted', 'Rejected', 'Withdrawn'];
  String filter = 'All';
  bool _loading = true;
  String? _error;
  bool _busy = false;
  List<Map<String, String>> _offers = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (UserSession.isWorker && !UserSession.canAccessWorkerPortal) {
      setState(() {
        _offers = const [];
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await DatabaseService.instance.getMyOffers();
      if (!mounted) return;
      setState(() {
        _offers = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your offers. Please try again.';
        _loading = false;
      });
    }
  }

  int _countFor(String status) {
    if (status == 'All') return _offers.length;
    return _offers.where((o) => (o['status'] ?? '') == status).length;
  }

  List<Map<String, String>> get visible {
    if (filter == 'All') return _offers;
    return _offers.where((o) => (o['status'] ?? '') == filter).toList();
  }

  Future<void> _edit(Map<String, String> offer) async {
    if (_busy) return;
    final offerId = (offer['id'] ?? offer['offerId'] ?? '').toString().trim();
    if (offerId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Offer ID missing. Refresh and try again.')),
      );
      return;
    }
    final formResult = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(
        builder: (_) => SendOfferScreen(
          task: {
            'title': offer['taskTitle'] ?? 'Task',
            'price': offer['price'] ?? '',
          },
          initialPrice: offer['price'] ?? '',
          initialMessage: offer['message'] ?? '',
          screenTitle: 'Edit Offer',
          submitLabel: 'Save Changes',
        ),
      ),
    );
    if (formResult == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.updateOffer(
        offerId: offerId,
        price: formResult['price'] ?? '',
        message: formResult['message'] ?? '',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (res['message'] ?? (res['ok'] == true ? 'Offer updated.' : 'Could not update offer.')).toString(),
          ),
        ),
      );
      if (res['ok'] == true) {
        await _load();
        appState.markChanged();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdraw(Map<String, String> offer) async {
    if (_busy) return;
    final offerId = (offer['id'] ?? offer['offerId'] ?? '').toString();
    if (offerId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Offer ID missing. Refresh and try again.')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Withdraw offer?'),
        content: Text('Withdraw your offer for "${offer['taskTitle'] ?? 'this task'}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Withdraw')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.withdrawOffer(offerId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((res['message'] ?? (res['ok'] == true ? 'Offer withdrawn.' : 'Could not withdraw offer.')).toString())));
      await _load();
      appState.markChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _summaryPill(String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kBorder),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color)),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: kGrey)),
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
        appBar: kaamAppBar('My Offers'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Worker admin approval is required before managing offers.',
              textAlign: TextAlign.center,
              style: TextStyle(color: kGrey),
            ),
          ),
        ),
      );
    }

    final items = visible;
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('My Offers'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _summaryPill('${_offers.length}', 'Sent', kDark),
                      const SizedBox(width: 6),
                      _summaryPill('${_countFor('Pending')}', 'Pending', const Color(0xFFC77700)),
                      const SizedBox(width: 6),
                      _summaryPill('${_countFor('Accepted')}', 'Accepted', kGreen),
                      const SizedBox(width: 6),
                      _summaryPill('${_countFor('Rejected')}', 'Rejected', const Color(0xFFD64545)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: filters.map((f) {
                      final count = _countFor(f);
                      return SelectChip(
                        label: count > 0 ? '$f ($count)' : f,
                        selected: filter == f,
                        onTap: () => setState(() => filter = f),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()))
                  else if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 30),
                      child: Center(child: Column(children: [
                        Text(_error!, style: TextStyle(color: kGrey)),
                        const SizedBox(height: 10),
                        SmallButton(text: 'Retry', filled: true, onPressed: _load),
                      ])),
                    )
                  else if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(child: Text('No offers found.', style: TextStyle(fontSize: 13, color: kGrey))),
                    )
                  else
                    ...items.map((o) {
                      final status = (o['status'] ?? 'Pending').toString();
                      final title = (o['taskTitle'] ?? '').toString().trim();
                      final ownerId = (o['taskOwnerId'] ?? '').trim();
                      final missingTask = title.isEmpty;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(missingTask ? 'Task (unavailable)' : title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark))),
                            const SizedBox(width: 8),
                            StatusBadge(status: status),
                          ]),
                          const SizedBox(height: 6),
                          Text('Your offer: Rs. ${(o['price'] ?? '').toString()}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                          if ((o['message'] ?? '').toString().trim().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text((o['message'] ?? '').toString(), style: TextStyle(fontSize: 12, color: kGrey)),
                            ),
                          if (missingTask)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text('Task details are unavailable or were deleted.', style: TextStyle(fontSize: 12, color: kGrey)),
                            ),
                          if (status == 'Pending')
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  SmallButton(text: 'Edit', onPressed: _busy ? null : () => _edit(o)),
                                  const SizedBox(width: 8),
                                  SmallButton(text: 'Withdraw', onPressed: _busy ? null : () => _withdraw(o)),
                                ],
                              ),
                            )
                          else if (status == 'Accepted')
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (ownerId.isNotEmpty)
                                    SmallButton(
                                      text: 'Open Chat',
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ChatScreen(
                                            name: 'Client',
                                            subtitle: title,
                                            otherUserId: ownerId,
                                          ),
                                        ),
                                      ),
                                    ),
                                  SmallButton(
                                    text: 'View Job',
                                    filled: true,
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const MyJobsScreen(initialFilter: 'Active')),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ]),
                      );
                    }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
