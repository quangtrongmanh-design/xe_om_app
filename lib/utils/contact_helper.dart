import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class ContactHelper {
  static Future<void> callPhone(BuildContext context, String phoneNumber) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleanPhone.isEmpty) {
      _showSnack(context, 'Chua co so dien thoai');
      return;
    }
    final Uri uri = Uri(scheme: 'tel', path: cleanPhone);
    if (!await launchUrl(uri)) {
      if (context.mounted) _showSnack(context, 'Khong mo duoc trinh goi dien');
    }
  }

  static Future<void> openZalo(BuildContext context, String phoneOrId) async {
    final cleanTarget = phoneOrId.trim().replaceAll(RegExp(r'\s+'), '');
    if (cleanTarget.isEmpty) {
      _showSnack(context, 'Chua co thong tin Zalo');
      return;
    }
    final Uri uri = Uri.parse('https://zalo.me/$cleanTarget');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) _showSnack(context, 'Khong mo duoc Zalo');
    }
  }

  static Future<void> openFacebook(BuildContext context, String fbLinkOrUsername) async {
    String raw = fbLinkOrUsername.trim();
    if (raw.isEmpty) {
      _showSnack(context, 'Chua co link hoac ten Facebook');
      return;
    }
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      raw = 'https://www.facebook.com/$raw';
    }
    final Uri uri = Uri.parse(raw);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) _showSnack(context, 'Khong mo duoc Facebook');
    }
  }

  static void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
