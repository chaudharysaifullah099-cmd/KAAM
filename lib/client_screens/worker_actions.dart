import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';

/// Loads saved and blocked worker lists from backend into [appState] caches.
Future<void> syncWorkerPreferences() async {
  try {
    final saved = await DatabaseService.instance.getSavedWorkers();
    final blocked = await DatabaseService.instance.getBlockedWorkers();
    if (saved.isNotEmpty || appState.savedWorkersCache.isEmpty) {
      appState.savedWorkersCache
        ..clear()
        ..addAll(saved);
      appState.savedWorkerKeys
        ..clear()
        ..addAll(saved.map(workerKeyOf).where((k) => k.isNotEmpty));
    }
    if (blocked.isNotEmpty || appState.blockedWorkersCache.isEmpty) {
      appState.blockedWorkersCache
        ..clear()
        ..addAll(blocked);
      appState.blockedWorkerKeys
        ..clear()
        ..addAll(blocked.map(workerKeyOf).where((k) => k.isNotEmpty));
    }
    appState.markChanged();
  } catch (_) {
    // Keep existing in-memory state on offline / no-op backends.
  }
}

bool isWorkerSavedLocal(Map<String, String> worker) {
  final key = workerKeyOf(worker);
  return key.isNotEmpty && appState.savedWorkerKeys.contains(key);
}

bool isWorkerBlockedLocal(Map<String, String> worker) {
  final key = workerKeyOf(worker);
  return key.isNotEmpty && appState.blockedWorkerKeys.contains(key);
}

Future<bool> toggleSaveWorker(BuildContext context, Map<String, String> worker) async {
  final key = workerKeyOf(worker);
  if (key.isEmpty) return false;
  final wasSaved = appState.savedWorkerKeys.contains(key);
  if (wasSaved) {
    appState.savedWorkerKeys.remove(key);
    appState.savedWorkersCache.removeWhere((w) => workerKeyOf(w) == key);
    appState.markChanged();
    await DatabaseService.instance.removeSavedWorker(key);
    if (context.mounted) showAppToast(context, '${worker['name'] ?? 'Worker'} removed from saved.');
    return false;
  } else {
    appState.savedWorkerKeys.add(key);
    appState.savedWorkersCache.removeWhere((w) => workerKeyOf(w) == key);
    appState.savedWorkersCache.insert(0, Map<String, String>.from(worker));
    appState.markChanged();
    await DatabaseService.instance.saveWorker(worker);
    if (context.mounted) showAppToast(context, '${worker['name'] ?? 'Worker'} saved.');
    return true;
  }
}

Future<void> showReportUserDialog(
  BuildContext context, {
  required String targetId,
  required String targetName,
}) async {
  if (targetId.trim().isEmpty) {
    showAppToast(context, 'Cannot report: user ID is missing for this account.');
    return;
  }
  const reasons = [
    'Suspicious or fake profile',
    'Spam or scam attempt',
    'Harassment or inappropriate behavior',
    'Misleading rates or skills',
    'Other',
  ];
  String selectedReason = reasons.first;
  final detailsCtrl = TextEditingController();
  final submitted = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Text('Report $targetName'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Select a reason:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: selectedReason,
                isExpanded: true,
                decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                items: reasons
                    .map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 13))))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedReason = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Details (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit Report')),
        ],
      ),
    ),
  );
  final details = detailsCtrl.text.trim();
  detailsCtrl.dispose();
  if (submitted != true || !context.mounted) return;
  final res = await DatabaseService.instance.createReport(
    targetType: 'user',
    targetId: targetId.trim(),
    reason: selectedReason,
    details: details,
  );
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        (res['message'] ?? (res['ok'] == true ? 'Report submitted.' : 'Could not submit report.')).toString(),
      ),
    ),
  );
}

Future<bool> toggleBlockWorker(BuildContext context, Map<String, String> worker) async {
  final key = workerKeyOf(worker);
  final name = worker['name'] ?? 'this worker';
  if (key.isEmpty) return false;
  final currentlyBlocked = appState.blockedWorkerKeys.contains(key);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(currentlyBlocked ? 'Unblock $name?' : 'Block $name?'),
      content: Text(
        currentlyBlocked
            ? '$name will appear in your search results again.'
            : '$name will be hidden from your worker discovery list.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            currentlyBlocked ? 'Unblock' : 'Block',
            style: TextStyle(color: currentlyBlocked ? kGreen : const Color(0xFFD64545)),
          ),
        ),
      ],
    ),
  );
  if (ok != true) return currentlyBlocked;
  if (currentlyBlocked) {
    appState.blockedWorkerKeys.remove(key);
    appState.blockedWorkersCache.removeWhere((w) => workerKeyOf(w) == key);
    appState.markChanged();
    await DatabaseService.instance.unblockWorker(key);
    if (context.mounted) showAppToast(context, '$name unblocked.');
    return false;
  } else {
    appState.blockedWorkerKeys.add(key);
    appState.blockedWorkersCache.removeWhere((w) => workerKeyOf(w) == key);
    appState.blockedWorkersCache.insert(0, Map<String, String>.from(worker));
    appState.markChanged();
    await DatabaseService.instance.blockWorker(worker);
    if (context.mounted) showAppToast(context, '$name blocked.');
    return true;
  }
}
