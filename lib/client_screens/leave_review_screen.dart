import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';

class LeaveReviewScreen extends StatefulWidget {
  final String taskTitle;
  final String workerName;

  const LeaveReviewScreen({
    super.key,
    required this.taskTitle,
    required this.workerName,
  });

  @override
  State<LeaveReviewScreen> createState() => _LeaveReviewScreenState();
}

class _LeaveReviewScreenState extends State<LeaveReviewScreen> {
  final commentController = TextEditingController();
  int rating = 0;
  bool ratingError = false;

  @override
  void dispose() {
    commentController.dispose();
    super.dispose();
  }

  void submit() {
    if (rating == 0) {
      setState(() => ratingError = true);
      return;
    }

    final review = <String, String>{
      'name': widget.workerName,
      'task': widget.taskTitle,
      'text': commentController.text.trim().isEmpty
          ? 'Great work, thank you!'
          : commentController.text.trim(),
      'rating': '$rating',
    };
    appState.reviews.add(review);
    DatabaseService.instance.addReview(review);
    DatabaseService.instance.updateTask(widget.taskTitle, {
      'action': 'Reviewed',
    });
    for (final task in myTasks) {
      if (task['title'] == widget.taskTitle) task['action'] = 'Reviewed';
    }
    appState.markChanged();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(const SnackBar(content: Text('Review submitted')));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Leave a Review'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: kGreen,
                      child: Text(
                        initialsOf(widget.workerName),
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.workerName,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: kDark),
                          ),
                          Text(
                            widget.taskTitle,
                            style: TextStyle(fontSize: 12, color: kGrey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'How was your experience?',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 12),
                Row(
                  children: List.generate(5, (i) {
                    return GestureDetector(
                      onTap: () => setState(() {
                        rating = i + 1;
                        ratingError = false;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          i < rating ? Icons.star : Icons.star_border,
                          size: 36,
                          color: const Color(0xFFF5A623),
                        ),
                      ),
                    );
                  }),
                ),
                if (ratingError)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Please select a rating',
                      style: TextStyle(fontSize: 11, color: Color(0xFFD64545)),
                    ),
                  ),
                const SizedBox(height: 20),
                AppTextField(
                  label: 'Comment (optional)',
                  hint: 'Write a few words about the work',
                  controller: commentController,
                  maxLines: 4,
                ),
                const SizedBox(height: 24),
                PrimaryButton(text: 'Submit Review', onPressed: submit),
              ],
            ),
          ),
        ),
      ),
    );
  }
}