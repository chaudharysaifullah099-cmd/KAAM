import 'package:flutter/material.dart';

import '../client_screens/sample_data.dart' show formatAmount;
import '../widgets/widgets.dart';

class SendOfferScreen extends StatefulWidget {
  final Map<String, String> task;

  const SendOfferScreen({super.key, required this.task});

  @override
  State<SendOfferScreen> createState() => _SendOfferScreenState();
}

class _SendOfferScreenState extends State<SendOfferScreen> {
  late final priceController = TextEditingController(
    text: widget.task['price']!.replaceAll(',', ''),
  );
  final messageController = TextEditingController();

  String? priceError;
  String? messageError;

  @override
  void dispose() {
    priceController.dispose();
    messageController.dispose();
    super.dispose();
  }

  void submit() {
    final priceText = priceController.text.trim();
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
        messageError = 'Write a few more words';
      } else {
        messageError = null;
      }
    });

    if (priceError != null || messageError != null) return;

    // Firebase save will go here
    Navigator.pop(context, <String, String>{
      'price': formatAmount(price!),
      'message': message,
    });
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Send Offer'),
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
                        widget.task['title']!,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: kDark),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Client budget: Rs. ${widget.task['price']}',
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
                  hint: 'Tell them why you are a good fit',
                  controller: messageController,
                  maxLines: 4,
                  errorText: messageError,
                  onChanged: (_) => setState(() => messageError = null),
                ),
                const SizedBox(height: 24),
                PrimaryButton(text: 'Send Offer', onPressed: submit),
              ],
            ),
          ),
        ),
      ),
    );
  }
}