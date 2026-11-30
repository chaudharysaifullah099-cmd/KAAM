import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final nameController = TextEditingController(text: currentName);
  late final cityController = TextEditingController(text: UserSession.city);
  late final bioController = TextEditingController(text: UserSession.bio);

  String? nameError;
  String? cityError;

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
    });

    if (nameError != null || cityError != null) return;

    UserSession.saveProfile(name: name, city: city, bio: bioController.text.trim());
    DatabaseService.instance.saveProfile();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Profile updated')));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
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
                  maxLines: 3,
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