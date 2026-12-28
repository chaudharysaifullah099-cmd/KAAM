import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';

class LeaveReviewScreen extends StatefulWidget {
  final String taskTitle;
  final String workerName;
  final String workerId;
  final String jobId;
  final String taskId;

  const LeaveReviewScreen({
    super.key,
    required this.taskTitle,
    required this.workerName,
    this.workerId = '',
    this.jobId = '',
    this.taskId = '',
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

  Future<void> submit() async {
    if (rating < 1 || rating > 5) {
      setState(() => ratingError = true);
      return;
    }
    if (widget.workerId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot submit review: worker identity is missing for this job.')),
      );
      return;
    }

    final jobId = widget.jobId.isNotEmpty ? widget.jobId : (widget.taskId.isNotEmpty ? 'job_${widget.taskId}' : '');
    if (jobId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot submit review: completed job reference is missing.')),
      );
      return;
    }

    final review = <String, String>{
      'name': widget.workerName,
      'task': widget.taskTitle,
      'text': commentController.text.trim().isEmpty
          ? 'Great work, thank you!'
          : commentController.text.trim(),
      'rating': '$rating',
      'reviewedUserId': widget.workerId,
      'jobId': jobId,
      'taskId': widget.taskId,
      'taskTitle': widget.taskTitle,
    };

    final result = await DatabaseService.instance.addReview(review);
    if (!mounted) return;
    if (result['ok'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((result['message'] ?? 'Could not submit review.').toString())),
      );
      return;
    }

    appState.reviews.add({
      'name': widget.workerName,
      'task': widget.taskTitle,
      'text': review['text'] ?? '',
      'rating': '$rating',
    });
    if (widget.taskId.isNotEmpty) {
      DatabaseService.instance.updateTaskById(widget.taskId, {'action': 'Reviewed'});
    } else {
      DatabaseService.instance.updateTask(widget.taskTitle, {'action': 'Reviewed'});
    }
    for (final task in myTasks) {
      final same = (widget.taskId.isNotEmpty && (task['docId'] == widget.taskId || task['taskId'] == widget.taskId))
          || task['title'] == widget.taskTitle;
      if (same) task['action'] = 'Reviewed';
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: kDark),
                          ),
                          Text(
                            widget.taskTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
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
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: List.generate(5, (i) {
                    return GestureDetector(
                      onTap: () => setState(() {
                        rating = i + 1;
                        ratingError = false;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 2),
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