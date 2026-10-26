import 'package:flutter/material.dart';

import '../auth/app_router.dart';
import '../auth/session.dart';
import '../widgets/widgets.dart';

class SetupProfileScreen extends StatefulWidget {
  // 'client' or 'worker'
  final String role;

  const SetupProfileScreen({super.key, required this.role});

  @override
  State<SetupProfileScreen> createState() => _SetupProfileScreenState();
}

class _SetupProfileScreenState extends State<SetupProfileScreen> {
  final nameController = TextEditingController();
  final cityController = TextEditingController();
  final bioController = TextEditingController();

  final skills = ['Design', 'Writing', 'Delivery', 'Tutoring', 'Repairs', 'Data Entry'];
  final workOptions = ['Remote', 'On-site', 'Both'];

  final Set<String> selectedSkills = {};
  String workPreference = 'Both';

  String? nameError;
  String? cityError;
  bool skillsError = false;

  void saveProfile() {
    final name = nameController.text.trim();
    final city = cityController.text.trim();

    setState(() {
      nameError = name.isEmpty ? 'Full name is required' : null;
      cityError = city.isEmpty ? 'City / Area is required' : null;
      skillsError = widget.role == 'worker' && selectedSkills.isEmpty;
    });

    if (nameError != null || cityError != null || skillsError) return;

    // Firebase save will go here
    UserSession.saveProfile(
      name: name,
      city: city,
      bio: bioController.text.trim(),
      skills: widget.role == 'worker' ? selectedSkills : null,
      workPreference: workPreference,
      role: widget.role,
    );
    _goHome();
  }

  void skip() {
    // "Skip for Now" still has to land on the right home for this role.
    UserSession.saveProfile(role: widget.role);
    _goHome();
  }

  void _goHome() {
    // Clears the whole back stack (welcome, login, create account), so Back
    // from the home screen can never return to those screens.
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => homeScreenForRole(widget.role)),
          (route) => false,
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    cityController.dispose();
    bioController.dispose();
    super.dispose();
  }

  Widget chip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? kLightGreen : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? kGreen : kBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: selected ? kGreen : kDark,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Set Up Your Profile',
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Stack(
                    children: [
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: kLightGreen,
                          shape: BoxShape.circle,
                          border: Border.all(color: kGreen),
                        ),
                        child:
                        const Icon(Icons.person_outline, size: 40, color: kGreen),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(
                            color: kGreen,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.photo_camera_outlined,
                              size: 14, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                AppTextField(
                  label: 'Full Name',
                  hint: 'Ayesha Khan',
                  controller: nameController,
                  errorText: nameError,
                  onlyAlphabets: true,
                  onChanged: (_) => setState(() => nameError = null),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'City / Area',
                  hint: 'Sahiwal',
                  controller: cityController,
                  errorText: cityError,
                  onChanged: (_) => setState(() => cityError = null),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Short Bio',
                  hint: 'Tell people about yourself',
                  controller: bioController,
                ),
                if (widget.role == 'worker') ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Skills',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: skills.map((s) {
                      return chip(s, selectedSkills.contains(s), () {
                        setState(() {
                          if (!selectedSkills.add(s)) selectedSkills.remove(s);
                          skillsError = false;
                        });
                      });
                    }).toList(),
                  ),
                  if (skillsError)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Select at least one skill',
                        style:
                        TextStyle(fontSize: 11, color: Color(0xFFD64545)),
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'Work preference',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: workOptions.map((w) {
                      return chip(w, workPreference == w,
                              () => setState(() => workPreference = w));
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kBorder),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.shield_outlined, size: 16, color: kGreen),
                        SizedBox(width: 8),
                        Text('Verification',
                            style: TextStyle(fontSize: 12, color: kDark)),
                        Spacer(),
                        Text('Not verified',
                            style: TextStyle(fontSize: 11, color: kGrey)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                PrimaryButton(text: 'Save Profile', onPressed: saveProfile),
                const SizedBox(height: 12),
                Center(
                  child: GestureDetector(
                    onTap: skip,
                    child: const Text(
                      'Skip for Now',
                      style: TextStyle(fontSize: 12, color: kGrey),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}