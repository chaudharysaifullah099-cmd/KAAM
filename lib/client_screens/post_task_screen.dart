import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'location_picker_screen.dart';
import 'sample_data.dart';

class PostTaskScreen extends StatefulWidget {
  final Map<String, String>? initialTask;
  const PostTaskScreen({super.key, this.initialTask});

  @override
  State<PostTaskScreen> createState() => _PostTaskScreenState();
}

class _PostTaskScreenState extends State<PostTaskScreen> {
  final titleController = TextEditingController();
  final descriptionController = TextEditingController();
  final budgetController = TextEditingController();
  final locationController = TextEditingController();

  final categories = [
    'Website Development',
    'Mobile App Development',
    'Graphic Designing',
    'UI/UX Designing',
    'Home Cleaning',
    'Digital Marketing',
    'Design',
    'IT Support',
    'Writing',
    'Tutoring',
    'Other',
  ];
  final workTypes = ['Remote', 'On-site'];

  String? category;
  String workType = 'Remote';
  DateTime? deadline;
  double? selectedLat;
  double? selectedLng;

  String? titleError;
  String? categoryError;
  String? descriptionError;
  String? budgetError;
  String? locationError;
  String? deadlineError;

  @override
  void initState() {
    super.initState();
    final t = widget.initialTask;
    if (t != null) {
      titleController.text = t['title'] ?? '';
      descriptionController.text = t['description'] ?? '';
      budgetController.text = (t['budget'] ?? t['info'] ?? '').replaceAll(RegExp(r'[^0-9]'), '');
      locationController.text = t['location'] ?? '';
      category = t['category'];
      workType = t['workType'] ?? (t['location'] == 'Remote' ? 'Remote' : 'On-site');
      selectedLat = double.tryParse((t['lat'] ?? '').trim());
      selectedLng = double.tryParse((t['lng'] ?? '').trim());
    }
  }

  @override
  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    budgetController.dispose();
    locationController.dispose();
    super.dispose();
  }

  String formatDate(DateTime d) {
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    return '$day/$month/${d.year}';
  }

  Future<void> pickDeadline() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: deadline ?? today.add(const Duration(days: 1)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (date != null) {
      setState(() {
        deadline = date;
        deadlineError = null;
      });
    }
  }

  Future<void> _openLocationPicker() async {
    final res = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLocation: locationController.text.trim(),
          initialLat: selectedLat,
          initialLng: selectedLng,
        ),
      ),
    );
    if (!mounted || res == null) return;
    setState(() {
      locationController.text = res['location'] ?? '';
      selectedLat = double.tryParse((res['lat'] ?? '').trim());
      selectedLng = double.tryParse((res['lng'] ?? '').trim());
      locationError = null;
    });
  }

  void postTask() {
    final title = titleController.text.trim();
    final description = descriptionController.text.trim();
    final budget = budgetController.text.trim();
    final location = locationController.text.trim();
    final budgetValue = int.tryParse(budget);

    setState(() {
      titleError = title.isEmpty ? 'Task title is required' : null;
      categoryError = category == null ? 'Select a category' : null;

      if (description.isEmpty) {
        descriptionError = 'Description is required';
      } else if (description.length < 10) {
        descriptionError = 'Describe the task in a few more words';
      } else {
        descriptionError = null;
      }

      if (budget.isEmpty) {
        budgetError = 'Budget is required';
      } else if (budgetValue == null || budgetValue <= 0) {
        budgetError = 'Enter a valid amount';
      } else {
        budgetError = null;
      }

      locationError =
      workType == 'On-site' && location.isEmpty ? 'Location is required' : null;
      // For edits, allow keeping existing deadline if not changed.
      deadlineError = (deadline == null && widget.initialTask?['deadline'] == null)
          ? 'Select a deadline'
          : null;
    });

    final hasError = [
      titleError,
      categoryError,
      descriptionError,
      budgetError,
      locationError,
      deadlineError,
    ].any((e) => e != null);
    if (hasError) return;

    if (context.mounted) {
      showAppToast(context, widget.initialTask == null ? 'Task posted successfully' : 'Task updated successfully');
    }
    if (!context.mounted) return;
    Navigator.pop(context, <String, String>{
      'title': title,
      'category': category!,
      'description': description,
      'budget': formatAmount(budgetValue!),
      'workType': workType,
      'location': workType == 'Remote' ? 'Remote' : location,
      'deadline': deadline != null ? formatDate(deadline!) : (widget.initialTask?['deadline'] ?? ''),
      if (workType == 'On-site' && selectedLat != null && selectedLng != null) ...{
        'lat': selectedLat!.toStringAsFixed(6),
        'lng': selectedLng!.toStringAsFixed(6),
      },
    });
  }

  Widget label(String text) {
    return Text(
      text,
      style: TextStyle(
          fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
    );
  }

  Widget errorLabel(String? text) {
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11, color: Color(0xFFD64545)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final isEdit = widget.initialTask != null;
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar(isEdit ? 'Edit Task' : 'Post a Task'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppTextField(
                  label: 'Task Title',
                  hint: 'e.g. Design a restaurant menu',
                  controller: titleController,
                  errorText: titleError,
                  onChanged: (_) => setState(() => titleError = null),
                ),
                const SizedBox(height: 16),
                label('Category'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: categories.map((c) {
                    return SelectChip(
                      label: c,
                      selected: category == c,
                      onTap: () => setState(() {
                        category = c;
                        categoryError = null;
                      }),
                    );
                  }).toList(),
                ),
                errorLabel(categoryError),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Description',
                  hint: 'Explain what you need done',
                  controller: descriptionController,
                  maxLines: 4,
                  errorText: descriptionError,
                  onChanged: (_) => setState(() => descriptionError = null),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Budget (Rs)',
                  hint: 'e.g. 4000',
                  controller: budgetController,
                  keyboardType: TextInputType.number,
                  errorText: budgetError,
                  onChanged: (_) => setState(() => budgetError = null),
                ),
                const SizedBox(height: 16),
                label('Work type'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: workTypes.map((w) {
                    return SelectChip(
                      label: w,
                      selected: workType == w,
                      onTap: () => setState(() {
                        workType = w;
                        locationError = null;
                      }),
                    );
                  }).toList(),
                ),
                if (workType == 'On-site') ...[
                  const SizedBox(height: 16),
                  AppTextField(
                    label: 'Location',
                    hint: 'City or area',
                    controller: locationController,
                    errorText: locationError,
                    onChanged: (_) => setState(() => locationError = null),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          (selectedLat != null && selectedLng != null)
                              ? 'Pinned: , '
                              : 'No map pin selected yet',
                          style: TextStyle(fontSize: 11, color: (selectedLat != null) ? kGreen : kGrey),
                        ),
                      ),
                      SmallButton(
                        text: selectedLat != null ? 'Change Pin' : 'Pick on Map',
                        onPressed: _openLocationPicker,
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                label('Deadline'),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: pickDeadline,
                  child: Container(
                    width: double.infinity,
                    padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: deadlineError == null
                            ? kBorder
                            : const Color(0xFFD64545),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            deadline == null
                                ? 'Select a date'
                                : formatDate(deadline!),
                            style: TextStyle(
                              fontSize: 13,
                              color: deadline == null ? kGrey : kDark,
                            ),
                          ),
                        ),
                        Icon(Icons.calendar_today_outlined,
                            size: 18, color: kGrey),
                      ],
                    ),
                  ),
                ),
                errorLabel(deadlineError),
                const SizedBox(height: 24),
                PrimaryButton(text: isEdit ? 'Save Changes' : 'Post Task', onPressed: postTask),
              ],
            ),
          ),
        ),
      ),
    );
  }
}