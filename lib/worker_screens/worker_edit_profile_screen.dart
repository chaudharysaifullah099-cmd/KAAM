import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../widgets/widgets.dart';
import 'worker_sample_data.dart';

class WorkerEditProfileScreen extends StatefulWidget {
  const WorkerEditProfileScreen({super.key});

  @override
  State<WorkerEditProfileScreen> createState() =>
      _WorkerEditProfileScreenState();
}

class _WorkerEditProfileScreenState extends State<WorkerEditProfileScreen> {
  late final nameController = TextEditingController(text: workerName);
  final cityController = TextEditingController();
  final bioController = TextEditingController();

  final allSkills = [
    'Design',
    'Writing',
    'Delivery',
    'Tutoring',
    'Repairs',
    'Data Entry',
  ];
  final workOptions = ['Remote', 'On-site', 'Both'];

  late final Set<String> selectedSkills = workerSkills.toSet();
  String workPreference = 'Both';

  String? nameError;
  String? cityError;
  bool skillsError = false;

  @override
  void dispose() {
    nameController.dispose();
    cityController.dispose();
    bioController.dispose();
    super.dispose();
  }

  void save() {
    final name = nameController.text.trim();
    final city = cityController.text.trim();

    setState(() {
      nameError = name.isEmpty ? 'Full name is required' : null;
      cityError = city.isEmpty ? 'City / Area is required' : null;
      skillsError = selectedSkills.isEmpty;
    });

    if (nameError != null || cityError != null || skillsError) return;

    // Firebase save will go here
    UserSession.saveProfile(
      name: name,
      city: city,
      bio: bioController.text.trim(),
      skills: selectedSkills,
      workPreference: workPreference,
      role: 'worker',
    );

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Profile updated')));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    // Skills that are in the profile but not in the list above.
    final skillOptions = {...allSkills, ...selectedSkills}.toList();

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Edit Profile'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppTextField(
                  label: 'Full Name',
                  hint: 'Ayesha Khan',
                  controller: nameController,
                  errorText: nameError,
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
                  maxLines: 3,
                ),
                const SizedBox(height: 16),
                Text(
                  'Skills',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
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
                      fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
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