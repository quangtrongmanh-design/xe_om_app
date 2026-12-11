import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'home_map_screen.dart';

enum UserRole { customer, driver }

class AuthRegisterScreen extends StatefulWidget {
  const AuthRegisterScreen({super.key});

  @override
  State<AuthRegisterScreen> createState() => _AuthRegisterScreenState();
}

class _AuthRegisterScreenState extends State<AuthRegisterScreen> {
  final _phoneCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _plateCtrl = TextEditingController();
  final _vehicleCtrl = TextEditingController(text: 'Xe máy phổ thông');
  final _picker = ImagePicker();

  UserRole _role = UserRole.customer;
  File? _facePhoto;
  File? _cccdFrontPhoto;
  File? _cccdBackPhoto;
  File? _vehiclePhoto;

  Future<void> _capturePhoto(void Function(File file) onPicked) async {
    final XFile? picked = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 65,
      preferredCameraDevice: CameraDevice.front,
    );
    if (picked != null) {
      setState(() {
        onPicked(File(picked.path));
      });
    }
  }

  Future<void> _captureDocPhoto(void Function(File file) onPicked) async {
    final XFile? picked = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 70,
      preferredCameraDevice: CameraDevice.rear,
    );
    if (picked != null) {
      setState(() {
        onPicked(File(picked.path));
      });
    }
  }

  void _submit() {
    final phone = _phoneCtrl.text.trim();
    if (phone.length < 9) {
      _showMsg('Vui lòng nhập số điện thoại hợp lệ.');
      return;
    }
    if (_facePhoto == null) {
      _showMsg('Vui lòng chụp ảnh khuôn mặt để định danh.');
      return;
    }
    if (_role == UserRole.driver) {
      if (_cccdFrontPhoto == null || _cccdBackPhoto == null) {
        _showMsg('Tài xế cần chụp đủ CCCD mặt trước và mặt sau.');
        return;
      }
      if (_vehiclePhoto == null || _plateCtrl.text.trim().isEmpty) {
        _showMsg('Tài xế cần chụp ảnh xe và nhập biển số xe.');
        return;
      }
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => HomeMapScreen(
          userPhone: phone,
          role: _role,
        ),
      ),
    );
  }

  void _showMsg(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _photoTile({
    required String label,
    required File? file,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 26,
        backgroundImage: file != null ? FileImage(file) : null,
        child: file == null ? const Icon(Icons.camera_alt) : null,
      ),
      title: Text(label),
      subtitle: Text(file != null ? 'Đã chụp ảnh' : 'Chưa có ảnh'),
      trailing: OutlinedButton(
        onPressed: onTap,
        child: Text(file != null ? 'Chụp lại' : 'Chụp ảnh'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDriver = _role == UserRole.driver;

    return Scaffold(
      appBar: AppBar(title: const Text('Đăng nhập & Định danh')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<UserRole>(
              segments: const [
                ButtonSegment(
                  value: UserRole.customer,
                  label: Text('Khách đi xe'),
                  icon: Icon(Icons.person),
                ),
                ButtonSegment(
                  value: UserRole.driver,
                  label: Text('Tài xế'),
                  icon: Icon(Icons.two_wheeler),
                ),
              ],
              selected: {_role},
              onSelectionChanged: (val) => setState(() => _role = val.first),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.phone),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên hiển thị (tùy chọn)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.badge),
              ),
            ),
            const SizedBox(height: 12),
            _photoTile(
              label: 'Ảnh khuôn mặt (bắt buộc)',
              file: _facePhoto,
              onTap: () => _capturePhoto((f) => _facePhoto = f),
            ),
            if (isDriver) ...[
              const Divider(height: 24),
              const Text(
                'Hồ sơ Tài xế (CCCD & Phương tiện)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              _photoTile(
                label: 'CCCD mặt trước',
                file: _cccdFrontPhoto,
                onTap: () => _captureDocPhoto((f) => _cccdFrontPhoto = f),
              ),
              _photoTile(
                label: 'CCCD mặt sau',
                file: _cccdBackPhoto,
                onTap: () => _captureDocPhoto((f) => _cccdBackPhoto = f),
              ),
              _photoTile(
                label: 'Ảnh xe máy',
                file: _vehiclePhoto,
                onTap: () => _captureDocPhoto((f) => _vehiclePhoto = f),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _plateCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Biển số xe (VD: 67-B1 123.45)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _vehicleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Loại xe',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              child: const Text('VÀO BẢN ĐỒ'),
            ),
          ],
        ),
      ),
    );
  }
}
