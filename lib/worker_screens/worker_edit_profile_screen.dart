import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../auth/session.dart';
import '../client_screens/location_helper.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';

class WorkerEditProfileScreen extends StatefulWidget {
  const WorkerEditProfileScreen({super.key});

  @override
  State<WorkerEditProfileScreen> createState() =>
      _WorkerEditProfileScreenState();
}

class _WorkerEditProfileScreenState extends State<WorkerEditProfileScreen> {
  final _picker = ImagePicker();

  late final nameController = TextEditingController(text: UserSession.name);
  late final cityController = TextEditingController(text: UserSession.city);
  late final bioController = TextEditingController(text: UserSession.bio);
  late final hourlyRateController = TextEditingController(text: UserSession.hourlyRate);

  static const allSkills = [
    'Design',
    'IT Support',
    'Writing',
    'Tutoring',
    'Video Editing',
    'Delivery',
    'Repairs',
    'Data Entry',
  ];
  static const allCategories = [
    'Design & Creative',
    'Technology',
    'Home Services',
    'Writing',
    'Tutoring',
    'Marketing',
    'Delivery',
    'Repairs',
  ];
  static const experienceOptions = [
    'Less than 1 year',
    '1–2 years',
    '3–5 years',
    '5+ years',
  ];
  static const workOptions = ['Remote', 'On-site', 'Both'];

  late final Set<String> selectedSkills = UserSession.skills.toSet();
  late final Set<String> selectedCategories = UserSession.serviceCategories.toSet();
  late String experience = UserSession.experience;
  late String workPreference = UserSession.workPreference;
  late String profileImageUrl = UserSession.profileImageUrl;
  double? _lat = UserSession.lat;
  double? _lng = UserSession.lng;
  bool _uploadingAvatar = false;
  bool _locating = false;

  String? nameError;
  String? cityError;
  bool skillsError = false;

  @override
  void dispose() {
    nameController.dispose();
    cityController.dispose();
    bioController.dispose();
    hourlyRateController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar(ImageSource source) async {
    if (_uploadingAvatar) return;
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 82,
    );
    if (picked == null || !mounted) return;
    setState(() => _uploadingAvatar = true);
    try {
      final bytes = await picked.readAsBytes();
      final parts = picked.name.split('.');
      final ext = parts.length > 1 ? parts.last.toLowerCase() : 'jpg';
      final contentType = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      final url = await DatabaseService.instance.uploadProfileImage(
        bytes: bytes,
        fileExtension: ext,
        contentType: contentType,
      );
      if (!mounted) return;
      if (url != null && url.isNotEmpty) {
        setState(() => profileImageUrl = url);
        showAppToast(context, 'Profile picture uploaded.');
      } else {
        showAppToast(context, 'Could not upload picture.');
      }
    } catch (e) {
      if (mounted) showAppToast(context, 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  void _showAvatarSheet() {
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
                _pickAvatar(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: kGreen),
              title: const Text('Take a Photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAvatar(ImageSource.camera);
              },
            ),
            if (profileImageUrl.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Color(0xFFD64545)),
                title: const Text('Remove Photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => profileImageUrl = '');
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final pos = await tryGetCurrentLatLng();
      if (!mounted) return;
      if (pos == null) {
        showAppToast(context, 'Location unavailable. Enter your city manually.');
        return;
      }
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        if (cityController.text.trim().isEmpty) {
          cityController.text = nearestCityName(pos);
          cityError = null;
        }
      });
      showAppToast(context, 'Location saved for nearby job discovery.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void save() {
    final name = nameController.text.trim();
    final city = cityController.text.trim();
    final rate = hourlyRateController.text.replaceAll(RegExp(r'[^0-9]'), '').trim();

    setState(() {
      nameError = name.isEmpty ? 'Full name is required' : null;
      cityError = city.isEmpty ? 'City / Area is required' : null;
      skillsError = selectedSkills.isEmpty;
    });

    if (nameError != null || cityError != null || skillsError) return;

    UserSession.saveProfile(
      name: name,
      city: city,
      bio: bioController.text.trim(),
      skills: selectedSkills,
      serviceCategories: selectedCategories,
      experience: experience,
      hourlyRate: rate,
      profileImageUrl: profileImageUrl,
      workPreference: workPreference,
      lat: _lat,
      lng: _lng,
      role: 'worker',
    );
    DatabaseService.instance.saveProfile();
    appState.markChanged();

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Profile updated')));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final skillOptions = {...allSkills, ...selectedSkills}.toList();
    final categoryOptions = {...allCategories, ...selectedCategories}.toList();

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Edit Profile'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _uploadingAvatar ? null : _showAvatarSheet,
                        child: Stack(
                          children: [
                            UserAvatar(
                              imageUrl: profileImageUrl,
                              initials: UserSession.initials,
                              radius: 42,
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: kDark,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: kSurface, width: 2),
                                ),
                                child: _uploadingAvatar
                                    ? const Padding(
                                        padding: EdgeInsets.all(6),
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.camera_alt_outlined, size: 14, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tap to update profile photo',
                        style: TextStyle(fontSize: 11, color: kGrey),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                AppTextField(
                  label: 'Full Name',
                  hint: 'Your full name',
                  controller: nameController,
                  errorText: nameError,
                  onChanged: (_) => setState(() => nameError = null),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'City / Area',
                  hint: 'e.g. Sahiwal',
                  controller: cityController,
                  errorText: cityError,
                  onChanged: (_) => setState(() => cityError = null),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _locating ? null : _useCurrentLocation,
                    icon: const Icon(Icons.my_location, size: 15),
                    label: Text(
                      _locating ? 'Getting location...' : (_lat != null ? 'Location pinned ✓' : 'Use GPS for nearby jobs'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                AppTextField(
                  label: 'Short Bio',
                  hint: 'Tell clients about your experience and work style',
                  controller: bioController,
                  maxLines: 3,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Hourly Rate (Rs, optional)',
                  hint: 'e.g. 1500',
                  controller: hourlyRateController,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 16),
                Text(
                  'Experience',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: experienceOptions.map((exp) {
                    return SelectChip(
                      label: exp,
                      selected: experience == exp,
                      onTap: () => setState(() => experience = exp),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Text(
                  'Service Categories',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: categoryOptions.map((c) {
                    return SelectChip(
                      label: c,
                      selected: selectedCategories.contains(c),
                      onTap: () => setState(() {
                        if (!selectedCategories.add(c)) selectedCategories.remove(c);
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Text(
                  'Skills',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: kDark,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: skillOptions.map((s) {
                    return SelectChip(
                      label: s,
                      selected: selectedSkills.contains(s),
                      onTap: () => setState(() {
                        if (!selectedSkills.add(s)) selectedSkills.remove(s);
                        skillsError = false;
                      }),
                    );
                  }).toList(),
                ),
                if (skillsError)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Select at least one skill',
                      style: TextStyle(fontSize: 11, color: Color(0xFFD64545)),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  'Work preference',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: kDark,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: workOptions.map((w) {
                    return SelectChip(
                      label: w,
                      selected: workPreference == w,
                      onTap: () => setState(() => workPreference = w),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
                PrimaryButton(text: 'Save Changes', onPressed: save),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
