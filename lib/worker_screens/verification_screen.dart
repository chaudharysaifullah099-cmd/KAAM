import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../auth/session.dart';
import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'worker_edit_profile_screen.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _picker = ImagePicker();
  bool _loading = true;
  bool _requesting = false;
  String? _uploadingDocType;
  String? _error;
  Map<String, dynamic>? _profile;

  static const _docSlots = [
    ('id_front', 'CNIC / ID Front', 'Clear photo of the front side of your CNIC or ID', true),
    ('id_back', 'CNIC / ID Back', 'Clear photo of the back side of your CNIC or ID', true),
    ('selfie', 'Selfie with ID', 'Optional selfie holding your ID for faster approval', false),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) {
        throw StateError('You must be signed in.');
      }
      final snap = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      await DatabaseService.instance.syncCurrentUser();
      if (!mounted) return;
      setState(() {
        _profile = snap.data() ?? <String, dynamic>{};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _status() {
    final p = _profile ?? const {};
    final raw = (p['workerApprovalStatus'] ?? p['verificationStatus'] ?? 'not_requested').toString().trim().toLowerCase();
    if (raw.isEmpty) return 'not_requested';
    return raw;
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'approved':
      case 'verified':
        return 'Verified';
      case 'pending':
        return 'Pending admin review';
      case 'rejected':
        return 'Rejected';
      case 'not_requested':
      case 'unverified':
        return 'Not requested';
      default:
        return s;
    }
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'approved':
      case 'verified':
        return kGreen;
      case 'pending':
        return const Color(0xFFC77700);
      case 'rejected':
        return const Color(0xFFD64545);
      default:
        return kGrey;
    }
  }

  List<Map<String, String>> _docsList() {
    final raw = _profile?['verificationDocs'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v.toString())))
          .toList();
    }
    return UserSession.verificationDocs.map((e) => Map<String, String>.from(e)).toList();
  }

  Map<String, String>? _docForType(String docType) {
    for (final d in _docsList()) {
      if ((d['type'] ?? '').toLowerCase() == docType.toLowerCase()) return d;
    }
    return null;
  }

  bool _isProfileComplete() {
    final p = _profile ?? const {};
    final name = (p['name'] ?? UserSession.name).toString().trim();
    final city = (p['city'] ?? UserSession.city).toString().trim();
    final skills = p['skills'];
    final hasSkills = (skills is List && skills.isNotEmpty) || UserSession.skills.isNotEmpty;
    return name.isNotEmpty && city.isNotEmpty && hasSkills;
  }

  Future<void> _uploadDoc(String docType, String label, ImageSource source) async {
    if (_uploadingDocType != null) return;
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => _uploadingDocType = docType);
    try {
      final bytes = await picked.readAsBytes();
      final parts = picked.name.split('.');
      final ext = parts.length > 1 ? parts.last.toLowerCase() : 'jpg';
      final contentType = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      final url = await DatabaseService.instance.uploadVerificationDoc(
        docType: docType,
        bytes: bytes,
        fileExtension: ext,
        contentType: contentType,
      );
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        showAppToast(context, 'Could not upload document.');
        return;
      }
      final updated = _docsList()..removeWhere((d) => (d['type'] ?? '') == docType);
      updated.add({
        'type': docType,
        'label': label,
        'url': url,
        'uploadedAt': DateTime.now().millisecondsSinceEpoch.toString(),
      });
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'verificationDocs': updated,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      }
      UserSession.saveProfile(verificationDocs: updated);
      if (!mounted) return;
      showAppToast(context, '$label uploaded.');
      await _load();
    } catch (e) {
      if (mounted) showAppToast(context, 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploadingDocType = null);
    }
  }

  void _chooseDocSource(String docType, String label) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: kGreen),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _uploadDoc(docType, label, ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: kGreen),
              title: const Text('Take a Photo'),
              onTap: () {
                Navigator.pop(ctx);
                _uploadDoc(docType, label, ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _previewDoc(String url, String label) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Could not preview document', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              top: 12,
              child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _requestVerification() async {
    if (_requesting) return;
    setState(() => _requesting = true);
    try {
      final res = await DatabaseService.instance.requestWorkerVerification();
      if (!mounted) return;
      final ok = res['ok'] == true;
      final msg = (res['message'] ?? (ok ? 'Verification request submitted.' : 'Could not submit request.')).toString();
      showAppToast(context, msg);
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Could not submit request: $e');
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final status = _status();
    final reason = (_profile?['workerApprovalReason'] ?? _profile?['rejectionReason'] ?? '').toString().trim();
    final accountStatus = (_profile?['accountStatus'] ?? UserSession.accountStatus).toString().trim().toLowerCase();
    final isSuspended = const ['suspended', 'deleted', 'blocked', 'inactive', 'disabled'].contains(accountStatus);
    final isWorker = (_profile?['role'] ?? UserSession.role).toString().toLowerCase() == 'worker';
    final profileComplete = _isProfileComplete();
    final isApproved = status == 'approved' || status == 'verified';

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Verification', actions: [
        IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
      ]),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ResponsiveWrapper(
            child: _loading
                ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('Could not load verification status.\n$_error', textAlign: TextAlign.center, style: TextStyle(color: kGrey)),
                            const SizedBox(height: 10),
                            OutlinedButton(onPressed: _load, child: const Text('Retry')),
                          ]),
                        ),
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: kCard,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: kBorder),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Worker account verification',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark),
                                    ),
                                  ),
                                  if (isApproved) const VerifiedBadge(),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text('Admin reviews worker accounts before they can browse tasks, submit offers, or accept jobs. Upload your identity documents and submit a request when ready.', style: TextStyle(fontSize: 13, color: kGrey, height: 1.4)),
                              const SizedBox(height: 14),
                              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
                                Text('Status: ', style: TextStyle(fontSize: 13, color: kDark, fontWeight: FontWeight.w600)),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: _statusColor(status).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(_statusLabel(status), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _statusColor(status))),
                                ),
                              ]),
                              if (isSuspended) ...[
                                const SizedBox(height: 12),
                                Text(
                                  'Your account is currently suspended. Verification requests are disabled while suspended.',
                                  style: const TextStyle(fontSize: 12, color: Color(0xFFD64545), height: 1.4),
                                ),
                              ] else if (reason.isNotEmpty && status == 'rejected') ...[
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFDECEC),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFF2CACA)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Rejection reason:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFD64545))),
                                      const SizedBox(height: 2),
                                      Text(reason, style: TextStyle(fontSize: 12, color: kDark, height: 1.4)),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              if (!isWorker)
                                Text('Only worker accounts can request worker verification.', style: TextStyle(fontSize: 12, color: kGrey))
                              else if (isSuspended)
                                const SizedBox.shrink()
                              else if (!profileComplete) ...[
                                Text(
                                  'Please complete your profile (name, city, and at least one skill) before requesting verification.',
                                  style: TextStyle(fontSize: 12, color: kGrey, height: 1.4),
                                ),
                                const SizedBox(height: 12),
                                PrimaryButton(
                                  text: 'Complete Profile',
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const WorkerEditProfileScreen()),
                                  ).then((_) {
                                    if (mounted) _load();
                                  }),
                                ),
                              ] else if (isApproved)
                                Text('Your account is verified. You now have a Verified Badge and full access to the Worker Portal.', style: TextStyle(fontSize: 12, color: kGreen))
                              else if (status == 'pending')
                                Text('Your request is pending admin review. You will be notified when it is reviewed.', style: TextStyle(fontSize: 12, color: kGrey))
                              else
                                PrimaryButton(
                                  text: _requesting
                                      ? 'Submitting...'
                                      : (status == 'rejected' ? 'Request re-review' : 'Request verification'),
                                  onPressed: _requesting ? null : _requestVerification,
                                ),
                            ]),
                          ),
                          if (isWorker) ...[
                            const SizedBox(height: 16),
                            Text('Identity Documents', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark)),
                            const SizedBox(height: 4),
                            Text('Documents are stored privately and visible only to you and authorized admins.', style: TextStyle(fontSize: 12, color: kGrey)),
                            const SizedBox(height: 10),
                            ..._docSlots.map((slot) {
                              final (docType, label, hint, requiredDoc) = slot;
                              final existing = _docForType(docType);
                              final url = (existing?['url'] ?? '').trim();
                              final isUploadingThis = _uploadingDocType == docType;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: kCard,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: url.isNotEmpty ? kGreen.withValues(alpha: 0.4) : kBorder),
                                ),
                                child: Row(
                                  children: [
                                    if (url.isNotEmpty)
                                      GestureDetector(
                                        onTap: () => _previewDoc(url, label),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: Image.network(
                                            url,
                                            width: 52,
                                            height: 52,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => Container(
                                              width: 52,
                                              height: 52,
                                              color: kLightGreen,
                                              child: const Icon(Icons.description_outlined, color: kGreen),
                                            ),
                                          ),
                                        ),
                                      )
                                    else
                                      Container(
                                        width: 52,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          color: kLightGreen,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Icon(Icons.badge_outlined, color: kGreen),
                                      ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  label,
                                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kDark),
                                                ),
                                              ),
                                              if (requiredDoc && url.isEmpty) ...[
                                                const SizedBox(width: 4),
                                                const Text('*', style: TextStyle(color: Color(0xFFD64545), fontWeight: FontWeight.w700)),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            url.isNotEmpty ? 'Uploaded · Tap image to preview' : hint,
                                            style: TextStyle(fontSize: 11, color: url.isNotEmpty ? kGreen : kGrey),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SmallButton(
                                      text: isUploadingThis ? '...' : (url.isNotEmpty ? 'Replace' : 'Upload'),
                                      filled: url.isEmpty,
                                      onPressed: (isSuspended || _uploadingDocType != null)
                                          ? null
                                          : () => _chooseDocSource(docType, label),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}
