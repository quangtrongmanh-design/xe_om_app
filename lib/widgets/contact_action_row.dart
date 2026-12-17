import 'package:flutter/material.dart';
import '../utils/contact_helper.dart';

class ContactActionRow extends StatelessWidget {
  final String phone;
  final String zalo;
  final String facebook;

  const ContactActionRow({
    super.key,
    required this.phone,
    this.zalo = '',
    this.facebook = '',
  });

  @override
  Widget build(BuildContext context) {
    final zaloTarget = zalo.trim().isNotEmpty ? zalo : phone;

    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => ContactHelper.callPhone(context, phone),
            icon: const Icon(Icons.call, size: 18),
            label: const Text('Gọi ĐT'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => ContactHelper.openZalo(context, zaloTarget),
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: const Text('Zalo'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => ContactHelper.openFacebook(context, facebook),
            icon: const Icon(Icons.facebook, size: 18),
            label: const Text('Facebook'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1877F2),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
      ],
    );
  }
}
