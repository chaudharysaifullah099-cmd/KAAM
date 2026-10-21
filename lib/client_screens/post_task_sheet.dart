import 'package:flutter/material.dart';

import '../widgets/widgets.dart';

class PostTaskSheet extends StatefulWidget {
  const PostTaskSheet({super.key});

  @override
  State<PostTaskSheet> createState() => _PostTaskSheetState();
}

class _PostTaskSheetState extends State<PostTaskSheet> {
  static const categories = [
    'Design',
    'IT Support',
    'Writing',
    'Tutoring',
    'Delivery',
    'Other',
  ];

  final titleController = TextEditingController();
  final detailController = TextEditingController();
  final budgetController = TextEditingController();

  String? selectedCategory;
  String? customCategory;
  String? titleError;
  String? categoryError;

  @override
  void dispose() {
    titleController.dispose();
    detailController.dispose();
    budgetController.dispose();
    super.dispose();
  }

  Future<void> _pickOther() async {
    final value = await showOtherInputDialog(
      context,
      title: 'Other work',
      hint: 'e.g. Plumbing, Photography',
    );
    if (value == null || value.isEmpty) return;

    setState(() {
      customCategory = value;
      selectedCategory = value;
      categoryError = null;
    });
  }

  void _post() {
    final title = titleController.text.trim();

    setState(() {
      titleError = title.isEmpty ? 'Tell us what the task is' : null;
      categoryError = selectedCategory == null ? 'Pick a category' : null;
    });

    if (titleError != null || categoryError != null) return;

    Navigator.pop(context, {
      'title': title,
      'category': selectedCategory!,
      'budget': budgetController.text.trim(),
      'detail': detailController.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final chips = <String>[
      ...categories.where((c) => c != 'Other'),
      ?customCategory,
      'Other',
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Post a Task',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: kDark),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: const Icon(Icons.close, size: 20, color: kGrey),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Task Title',
                  hint: 'e.g. Restaurant menu design',
                  controller: titleController,
                  errorText: titleError,
                  onChanged: (_) => setState(() => titleError = null),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Category',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: kDark),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: chips.map((c) {
                    final isOther = c == 'Other';
                    return SelectChip(
                      label: c,
                      selected: selectedCategory == c,
                      onTap: () {
                        if (isOther) {
                          _pickOther();
                        } else {
                          setState(() {
                            selectedCategory = c;
                            categoryError = null;
                          });
                        }
                      },
                    );
                  }).toList(),
                ),
                if (categoryError != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Pick a category',
                      style:
                          TextStyle(fontSize: 11, color: Color(0xFFD64545)),
                    ),
                  ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Budget (Rs.)',
                  hint: 'e.g. 4000',
                  controller: budgetController,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Details',
                  hint: 'What exactly needs to be done?',
                  controller: detailController,
                ),
                const SizedBox(height: 20),
                PrimaryButton(text: 'Post Task', onPressed: _post),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
