import 'package:flutter/material.dart';

import '../client_screens/sample_data.dart' show formatAmount;
import '../widgets/widgets.dart';

class SendOfferScreen extends StatefulWidget {
  final Map<String, String> task;
  final String? initialPrice;
  final String? initialMessage;
  final String screenTitle;
  final String submitLabel;

  const SendOfferScreen({
    super.key,
    required this.task,
    this.initialPrice,
    this.initialMessage,
    this.screenTitle = 'Send Offer',
    this.submitLabel = 'Send Offer',
  });

  @override
  State<SendOfferScreen> createState() => _SendOfferScreenState();
}

class _SendOfferScreenState extends State<SendOfferScreen> {
  String get _taskPriceRaw {
    final p = (widget.task['price'] ?? '').trim();
    if (p.isNotEmpty) return p;
    return (widget.task['budget'] ?? '').trim();
  }

  String get _cleanPrice => _taskPriceRaw
      .replaceFirst(RegExp(r'^rs\.?\s*', caseSensitive: false), '')
      .replaceAll(',', '')
      .trim();

  late final priceController = TextEditingController(
    text: (widget.initialPrice ?? _cleanPrice).replaceAll(',', '').trim(),
  );
  late final messageController = TextEditingController(
    text: widget.initialMessage ?? '',
  );

  String? priceError;
  String? messageError;

  @override
  void dispose() {
    priceController.dispose();
    messageController.dispose();
    super.dispose();
  }

  void submit() {
    final priceText = priceController.text.replaceAll(',', '').trim();
    final price = int.tryParse(priceText);
    final message = messageController.text.trim();

    setState(() {
      if (priceText.isEmpty) {
        priceError = 'Price is required';
      } else if (price == null || price <= 0) {
        priceError = 'Enter a valid amount';
      } else {
        priceError = null;
      }

      if (message.isEmpty) {
        messageError = 'Write a short message';
      } else if (message.length < 10) {
        messageError = 'Write at least 10 characters';
      } else {
        messageError = null;
      }
    });

    if (priceError != null || messageError != null) return;

    Navigator.pop(context, <String, String>{
      'price': formatAmount(price!),
      'message': message,
    });
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final title = (widget.task['title'] ?? widget.task['taskTitle'] ?? 'Task').trim();
    final budgetDisplay =
        _cleanPrice.isEmpty ? 'Budget TBD' : 'Client budget: Rs. $_cleanPrice';

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar(widget.screenTitle),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: kLightGreen,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? 'Task' : title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        budgetDisplay,
                        style: TextStyle(fontSize: 12, color: kGrey),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                AppTextField(
                  label: 'Your price (Rs)',
                  hint: 'e.g. 2000',
                  controller: priceController,
                  keyboardType: TextInputType.number,
                  errorText: priceError,
                  onChanged: (_) => setState(() => priceError = null),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Message to the client',
                  hint: 'Tell them why you are a good fit (min 10 characters)',
                  controller: messageController,
                  maxLines: 4,
                  errorText: messageError,
                  onChanged: (_) => setState(() => messageError = null),
                ),
                const SizedBox(height: 24),
                PrimaryButton(text: widget.submitLabel, onPressed: submit),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
