import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../auth/session.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';

class WorkerPortfolioScreen extends StatefulWidget {
  const WorkerPortfolioScreen({super.key});

  @override
  State<WorkerPortfolioScreen> createState() => _WorkerPortfolioScreenState();
}

class _WorkerPortfolioScreenState extends State<WorkerPortfolioScreen> {
  final _picker = ImagePicker();
  bool _uploading = false;
  late final List<Map<String, String>> _items =
      UserSession.portfolioItems.map((e) => Map<String, String>.from(e)).toList();

  static const _categories = [
    'Design',
    'IT Support',
    'Writing',
    'Tutoring',
    'Home Services',
    'Repairs',
    'Video Editing',
    'Other',
  ];

  void _syncAndSave() {
    UserSession.saveProfile(portfolioItems: _items);
    DatabaseService.instance.saveProfile();
    appState.markChanged();
  }

  Future<void> _addSample() async {
    if (_uploading) return;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedCat = _categories.first;
    XFile? picked;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Portfolio Sample'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: () async {
                    final f = await _picker.pickImage(
                      source: ImageSource.gallery,
                      maxWidth: 1600,
                      maxHeight: 1600,
                      imageQuality: 80,
                    );
                    if (f != null) {
                      setDialogState(() => picked = f);
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    height: 120,
                    decoration: BoxDecoration(
                      color: kLightGreen,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kGreen.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          picked == null ? Icons.add_photo_alternate_outlined : Icons.check_circle,
                          size: 30,
                          color: kGreen,
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            picked == null ? 'Tap to select work picture' : picked!.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kGreen),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title (required)',
                    hintText: 'e.g. Modern Café Logo',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedCat,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedCat = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                    hintText: 'Describe what you delivered',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Upload')),
          ],
        ),
      ),
    );

    final title = titleCtrl.text.trim();
    final desc = descCtrl.text.trim();
    titleCtrl.dispose();
    descCtrl.dispose();

    if (confirmed != true || !mounted) return;
    if (picked == null) {
      showAppToast(context, 'Please select a picture for your work sample.');
      return;
    }
    if (title.isEmpty) {
      showAppToast(context, 'Please enter a title for your work sample.');
      return;
    }

    setState(() => _uploading = true);
    try {
      final bytes = await picked!.readAsBytes();
      final parts = picked!.name.split('.');
      final ext = parts.length > 1 ? parts.last.toLowerCase() : 'jpg';
      final contentType = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      final url = await DatabaseService.instance.uploadPortfolioImage(
        bytes: bytes,
        fileExtension: ext,
        contentType: contentType,
      );
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        showAppToast(context, 'Could not upload picture. Please try again.');
        return;
      }
      final entry = <String, String>{
        'id': 'pf_${DateTime.now().millisecondsSinceEpoch}',
        'title': title,
        'description': desc,
        'category': selectedCat,
        'imageUrl': url,
        'uploadedAt': DateTime.now().millisecondsSinceEpoch.toString(),
      };
      setState(() => _items.insert(0, entry));
      _syncAndSave();
      showAppToast(context, 'Portfolio sample added.');
    } catch (e) {
      if (mounted) showAppToast(context, 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteSample(int index) async {
    final item = _items[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove sample?'),
        content: Text('Remove "${item['title'] ?? 'this sample'}" from your portfolio?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: Color(0xFFD64545))),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _items.removeAt(index));
    _syncAndSave();
    showAppToast(context, 'Sample removed.');
  }

  void _previewImage(String url, String title) {
    if (url.trim().isEmpty) return;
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
                    child: Text('Could not load image', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 48,
              top: 12,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
              ),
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

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Portfolio', actions: [
        IconButton(
          tooltip: 'Add work sample',
          onPressed: _uploading ? null : _addSample,
          icon: const Icon(Icons.add_photo_alternate_outlined, color: kGreen),
        ),
      ]),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Showcase your best previous work to win more offers.',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 14),
                if (_uploading) ...[
                  const LinearProgressIndicator(color: kGreen),
                  const SizedBox(height: 12),
                ],
                PrimaryButton(
                  text: _uploading ? 'Uploading...' : 'Add Work Sample',
                  onPressed: _uploading ? null : _addSample,
                ),
                const SizedBox(height: 20),
                if (_items.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: kCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: kBorder),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.collections_outlined, size: 42, color: kGrey),
                        const SizedBox(height: 10),
                        Text(
                          'No work samples yet',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kDark),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Upload photos of completed projects to build trust with clients.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: kGrey),
                        ),
                      ],
                    ),
                  )
                else
                  ...List.generate(_items.length, (i) {
                    final item = _items[i];
                    final url = (item['imageUrl'] ?? '').trim();
                    final title = (item['title'] ?? 'Work sample').trim();
                    final cat = (item['category'] ?? '').trim();
                    final desc = (item['description'] ?? '').trim();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (url.isNotEmpty)
                            GestureDetector(
                              onTap: () => _previewImage(url, title),
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: Image.network(
                                  url,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    color: kLightGreen,
                                    alignment: Alignment.center,
                                    child: Icon(Icons.broken_image_outlined, color: kGrey),
                                  ),
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        title,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: kDark,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove sample',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _deleteSample(i),
                                      icon: const Icon(Icons.delete_outline, size: 18, color: Color(0xFFD64545)),
                                    ),
                                  ],
                                ),
                                if (cat.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: kLightGreen,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      cat,
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kGreen),
                                    ),
                                  ),
                                ],
                                if (desc.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(desc, style: TextStyle(fontSize: 12, color: kGrey, height: 1.4)),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
