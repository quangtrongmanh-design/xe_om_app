import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MobileAds.instance.initialize();
  runApp(const XeOmApp());
}

enum UserRole { customer, driver }

class XeOmApp extends StatelessWidget {
  const XeOmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Xe Ôm Gần Đây',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const AuthRegisterScreen(),
    );
  }
}

class DriverItem {
  final String id;
  final String name;
  final String phone;
  final String licensePlate;
  final String vehicleDesc;
  final double lat;
  final double lng;
  final bool isOnline;
  final bool isApproved;
  double distanceKm;

  DriverItem({
    required this.id,
    required this.name,
    required this.phone,
    required this.licensePlate,
    required this.vehicleDesc,
    required this.lat,
    required this.lng,
    this.isOnline = true,
    this.isApproved = true,
    this.distanceKm = 0,
  });
}

class AdHelper {
  // ID test chính thức của Google AdMob
  static String get bannerAdUnitId => 'ca-app-pub-3940256099942544/6300978111';
  static String get interstitialAdUnitId =>
      'ca-app-pub-3940256099942544/1033173712';
}

class LocationService {
  static Future<Position?> getCurrentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return null;
    }

    if (permission == LocationPermission.deniedForever) return null;

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
  }

  static double calculateDistanceKm(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) {
    final meters =
        Geolocator.distanceBetween(startLat, startLng, endLat, endLng);
    return meters / 1000.0;
  }

  static double estimateRoadKm(
    double startLat,
    double startLng,
    double endLat,
    double endLng, {
    double roadFactor = 1.25,
  }) {
    return calculateDistanceKm(startLat, startLng, endLat, endLng) * roadFactor;
  }
}

class CallService {
  static Future<bool> callPhoneNumber(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return false;

    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}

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
      setState(() => onPicked(File(picked.path)));
    }
  }

  Future<void> _captureDocPhoto(void Function(File file) onPicked) async {
    final XFile? picked = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 70,
      preferredCameraDevice: CameraDevice.rear,
    );
    if (picked != null) {
      setState(() => onPicked(File(picked.path)));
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
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('VÀO BẢN ĐỒ'),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeMapScreen extends StatefulWidget {
  final String userPhone;
  final UserRole role;

  const HomeMapScreen({
    super.key,
    required this.userPhone,
    required this.role,
  });

  @override
  State<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends State<HomeMapScreen> {
  final MapController _mapController = MapController();

  LatLng _currentPos = const LatLng(10.3500, 105.0500);
  LatLng? _destinationPos;
  bool _loadingPos = true;
  bool _driverOnline = true;

  BannerAd? _bannerAd;
  bool _isBannerReady = false;
  InterstitialAd? _interstitialAd;
  int _callCountForAd = 0;

  final List<DriverItem> _allDrivers = [
    DriverItem(
      id: 'd1',
      name: 'Anh Ba Xe Ôm',
      phone: '0900000001',
      licensePlate: '67-B1 456.78',
      vehicleDesc: 'Wave RSX',
      lat: 10.3525,
      lng: 105.0518,
    ),
    DriverItem(
      id: 'd2',
      name: 'Chú Sáu',
      phone: '0900000002',
      licensePlate: '67-C1 789.10',
      vehicleDesc: 'Sirius',
      lat: 10.3470,
      lng: 105.0480,
    ),
    DriverItem(
      id: 'd3',
      name: 'Tài Xế Tư',
      phone: '0900000003',
      licensePlate: '67-K1 222.33',
      vehicleDesc: 'Future',
      lat: 10.3580,
      lng: 105.0560,
    ),
  ];

  List<DriverItem> get _nearbyDrivers {
    final list = _allDrivers.where((d) => d.isApproved && d.isOnline).map((d) {
      d.distanceKm = LocationService.calculateDistanceKm(
        _currentPos.latitude,
        _currentPos.longitude,
        d.lat,
        d.lng,
      );
      return d;
    }).toList();

    list.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return list;
  }

  @override
  void initState() {
    super.initState();
    _initLocation();
    _loadBannerAd();
    _loadInterstitialAd();
  }

  Future<void> _initLocation() async {
    setState(() => _loadingPos = true);
    final pos = await LocationService.getCurrentPosition();
    if (pos != null && mounted) {
      setState(() {
        _currentPos = LatLng(pos.latitude, pos.longitude);
        _loadingPos = false;
      });
      _mapController.move(_currentPos, 15.5);
    } else if (mounted) {
      setState(() => _loadingPos = false);
    }
  }

  void _loadBannerAd() {
    final banner = BannerAd(
      adUnitId: AdHelper.bannerAdUnitId,
      request: const AdRequest(),
      size: AdSize.banner,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted) {
            setState(() {
              _bannerAd = ad as BannerAd;
              _isBannerReady = true;
            });
          }
        },
        onAdFailedToLoad: (ad, err) => ad.dispose(),
      ),
    );
    banner.load();
  }

  void _loadInterstitialAd() {
    InterstitialAd.load(
      adUnitId: AdHelper.interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitialAd = ad,
        onAdFailedToLoad: (_) => _interstitialAd = null,
      ),
    );
  }

  Future<void> _onCallDriver(DriverItem driver) async {
    final ok = await CallService.callPhoneNumber(driver.phone);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không mở được cuộc gọi tới ${driver.phone}')),
      );
      return;
    }

    _callCountForAd++;
    if (_callCountForAd % 2 == 0 && _interstitialAd != null) {
      _interstitialAd!.fullScreenContentCallback = FullScreenContentCallback(
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          _interstitialAd = null;
          _loadInterstitialAd();
        },
        onAdFailedToShowFullScreenContent: (ad, _) {
          ad.dispose();
          _interstitialAd = null;
          _loadInterstitialAd();
        },
      );
      _interstitialAd!.show();
    }
  }

  void _showDriverSheet(DriverItem driver) {
    double? tripEstKm;
    if (_destinationPos != null) {
      tripEstKm = LocationService.estimateRoadKm(
        _currentPos.latitude,
        _currentPos.longitude,
        _destinationPos!.latitude,
        _destinationPos!.longitude,
      );
    }

    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${driver.name} • ${driver.licensePlate}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Xe: ${driver.vehicleDesc} • Cách bạn ~${driver.distanceKm.toStringAsFixed(1)} km',
            ),
            if (tripEstKm != null)
              Text('Quãng đường đi ước tính: ~${tripEstKm.toStringAsFixed(1)} km'),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _onCallDriver(driver);
              },
              icon: const Icon(Icons.call),
              label: Text('GỌI NGAY (${driver.phone})'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    _interstitialAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDriver = widget.role == UserRole.driver;
    final nearest = _nearbyDrivers.isNotEmpty ? _nearbyDrivers.first : null;
    final tripEstKm = _destinationPos != null
        ? LocationService.estimateRoadKm(
            _currentPos.latitude,
            _currentPos.longitude,
            _destinationPos!.latitude,
            _destinationPos!.longitude,
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isDriver
              ? 'Tài xế (${widget.userPhone})'
              : 'Khách (${widget.userPhone})',
        ),
        actions: [
          if (isDriver)
            Row(
              children: [
                Text(_driverOnline ? 'Rảnh' : 'Nghỉ'),
                Switch(
                  value: _driverOnline,
                  onChanged: (v) => setState(() => _driverOnline = v),
                ),
              ],
            ),
          IconButton(
            onPressed: _initLocation,
            icon: const Icon(Icons.my_location),
            tooltip: 'Cập nhật vị trí',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _currentPos,
                    initialZoom: 15.5,
                    onTap: (_, point) => setState(() => _destinationPos = point),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.vip.xeom',
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _currentPos,
                          width: 44,
                          height: 44,
                          child: const Icon(
                            Icons.person_pin_circle,
                            color: Colors.blue,
                            size: 38,
                          ),
                        ),
                        if (_destinationPos != null)
                          Marker(
                            point: _destinationPos!,
                            width: 44,
                            height: 44,
                            child: const Icon(
                              Icons.flag,
                              color: Colors.orange,
                              size: 34,
                            ),
                          ),
                        ..._nearbyDrivers.map(
                          (d) => Marker(
                            point: LatLng(d.lat, d.lng),
                            width: 46,
                            height: 46,
                            child: GestureDetector(
                              onTap: () => _showDriverSheet(d),
                              child: const Icon(
                                Icons.two_wheeler,
                                color: Colors.red,
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (_loadingPos)
                  const Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(10),
                        child: Text('Đang lấy vị trí GPS...'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(blurRadius: 6, color: Colors.black12)],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _destinationPos == null
                      ? 'Chạm lên bản đồ để chọn điểm đến (ước tính km)'
                      : 'Quãng đường đi ước tính: ~${tripEstKm!.toStringAsFixed(1)} km',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                if (nearest != null)
                  ElevatedButton.icon(
                    onPressed: () => _onCallDriver(nearest),
                    icon: const Icon(Icons.call),
                    label: Text(
                      'GỌI XE GẦN NHẤT: ${nearest.name} (~${nearest.distanceKm.toStringAsFixed(1)} km)',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  )
                else
                  const Text('Hiện chưa có tài xế nào bật sẵn sàng gần đây.'),
              ],
            ),
          ),
          if (_isBannerReady && _bannerAd != null)
            SizedBox(
              width: _bannerAd!.size.width.toDouble(),
              height: _bannerAd!.size.height.toDouble(),
              child: AdWidget(ad: _bannerAd!),
            ),
        ],
      ),
    );
  }
}
