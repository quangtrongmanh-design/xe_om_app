import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'widgets/contact_action_row.dart';

void main() {
  runApp(const XeOmApp());
}

class XeOmApp extends StatelessWidget {
  const XeOmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Xe Om',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const XeOmHomeScreen(),
    );
  }
}

class XeOmHomeScreen extends StatefulWidget {
  const XeOmHomeScreen({super.key});

  @override
  State<XeOmHomeScreen> createState() => _XeOmHomeScreenState();
}

class _XeOmHomeScreenState extends State<XeOmHomeScreen> {
  final MapController _mapController = MapController();
  LatLng _currentLatLng = const LatLng(10.3816, 105.4356);
  String _statusText = 'Đang lấy vị trí hiện tại...';

  // Dữ liệu tài xế mẫu để test nhanh cụm nút liên hệ
  final String _driverName = 'Anh Tư Xe Ôm';
  final String _driverPhone = '0837877447';
  final String _driverZalo = '0819914199';
  final String _driverFacebook = 'zalo.me';

  @override
  void initState() {
    super.initState();
    _fetchLocation();
  }

  Future<void> _fetchLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _statusText = 'Vui lòng bật GPS để định vị chính xác');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() => _statusText = 'Chưa cấp quyền vị trí (đang dùng vị trí mẫu)');
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final nextPoint = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _currentLatLng = nextPoint;
        _statusText =
            'Vị trí: ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
      });
      _mapController.move(nextPoint, 15.5);
    } catch (_) {
      setState(() => _statusText = 'Không lấy được GPS (đang dùng vị trí mẫu)');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('XE ÔM - KHÔNG HOA HỒNG'),
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _fetchLocation,
            icon: const Icon(Icons.my_location),
            tooltip: 'Cập nhật vị trí',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _currentLatLng,
                initialZoom: 15.0,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.vip.xeom',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _currentLatLng,
                      width: 48,
                      height: 48,
                      child: const Icon(
                        Icons.location_pin,
                        color: Colors.red,
                        size: 44,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _statusText,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Tài xế gần bạn: $_driverName',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      '0đ hoa hồng',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.green,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'SĐT: $_driverPhone • Zalo: $_driverZalo',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                ContactActionRow(
                  phone: _driverPhone,
                  zalo: _driverZalo,
                  facebook: _driverFacebook,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
