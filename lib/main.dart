import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'utils/map_service.dart';
import 'widgets/contact_action_row.dart';

/// ĐƠN GIÁ CHỦ APP ĐIỀU CHỈNH (đồng / 1 km)
const int kPricePerKm = 8000;

/// URL FIREBASE REALTIME DATABASE (0đ/tháng) - dán URL của anh vào để chạy 100% dữ liệu thật
/// Ví dụ: 'https://xe-om-app-default-rtdb.asia-southeast1.firebasedatabase.app'
const String kFirebaseDatabaseUrl = 'https://xe-om-app-default-rtdb.asia-southeast1.firebasedatabase.app';

class UserProfile {
  final String name;
  final String phone;
  final String zalo;
  final String facebook;
  final bool isDriver;

  UserProfile({
    required this.name,
    required this.phone,
    required this.zalo,
    required this.facebook,
    required this.isDriver,
  });
}

class NearbyDriver {
  final String name;
  final String phone;
  final String zalo;
  final String facebook;
  final LatLng location;
  final bool isOnline;

  NearbyDriver({
    required this.name,
    required this.phone,
    required this.zalo,
    required this.facebook,
    required this.location,
    required this.isOnline,
  });

  factory NearbyDriver.fromJson(Map<String, dynamic> j) => NearbyDriver(
        name: (j['name'] ?? 'Tài xế').toString(),
        phone: (j['phone'] ?? '').toString(),
        zalo: (j['zalo'] ?? j['phone'] ?? '').toString(),
        facebook: (j['facebook'] ?? '').toString(),
        location: LatLng(
          ((j['lat'] ?? 10.3816) as num).toDouble(),
          ((j['lng'] ?? 105.4356) as num).toDouble(),
        ),
        isOnline: j['isOnline'] == true,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'phone': phone,
        'zalo': zalo,
        'facebook': facebook,
        'lat': location.latitude,
        'lng': location.longitude,
        'isOnline': isOnline,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      };
}

/// Khách hàng đang bật trạng thái "Vẫy xe" để tài xế thấy và gọi lại
class WavingPassenger {
  final String name;
  final String phone;
  final String zalo;
  final String facebook;
  final String pickupAddress;
  final String pickupNote;
  final String dropoffAddress;
  final int estimatedFare;
  final LatLng location;

  WavingPassenger({
    required this.name,
    required this.phone,
    required this.zalo,
    required this.facebook,
    required this.pickupAddress,
    this.pickupNote = '',
    required this.dropoffAddress,
    required this.estimatedFare,
    required this.location,
  });

  factory WavingPassenger.fromJson(Map<String, dynamic> j) => WavingPassenger(
        name: (j['name'] ?? 'Khách hàng').toString(),
        phone: (j['phone'] ?? '').toString(),
        zalo: (j['zalo'] ?? j['phone'] ?? '').toString(),
        facebook: (j['facebook'] ?? '').toString(),
        pickupAddress: (j['pickupAddress'] ?? '').toString(),
        pickupNote: (j['pickupNote'] ?? '').toString(),
        dropoffAddress: (j['dropoffAddress'] ?? '').toString(),
        estimatedFare: ((j['estimatedFare'] ?? 0) as num).toInt(),
        location: LatLng(
          ((j['lat'] ?? 10.3816) as num).toDouble(),
          ((j['lng'] ?? 105.4356) as num).toDouble(),
        ),
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'phone': phone,
        'zalo': zalo,
        'facebook': facebook,
        'pickupAddress': pickupAddress,
        'pickupNote': pickupNote,
        'dropoffAddress': dropoffAddress,
        'estimatedFare': estimatedFare,
        'lat': location.latitude,
        'lng': location.longitude,
        'isWaving': true,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      };
}

class LiveSyncService {
  static String get _base => kFirebaseDatabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  static bool get enabled => _base.isNotEmpty;

  static String _safeKey(String phone) =>
      phone.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');

  static Future<void> publishDriver(NearbyDriver driver) async {
    if (!enabled || driver.phone.isEmpty) return;
    try {
      final url = Uri.parse('$_base/drivers/${_safeKey(driver.phone)}.json');
      await http
          .put(url, body: jsonEncode(driver.toJson()))
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  static Future<void> removeDriver(String phone) async {
    if (!enabled || phone.isEmpty) return;
    try {
      final url = Uri.parse('$_base/drivers/${_safeKey(phone)}.json');
      await http.delete(url).timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  static Future<List<NearbyDriver>> fetchOnlineDrivers() async {
    if (!enabled) return [];
    try {
      final url = Uri.parse('$_base/drivers.json');
      final res = await http.get(url).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 && res.body != 'null') {
        final map = jsonDecode(res.body) as Map<String, dynamic>;
        return map.values
         .where((v) => v is Map)
         .map((v) => NearbyDriver.fromJson(Map<String, dynamic>.from(v as Map)))
            .where((d) => d.isOnline && d.phone.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> publishWavingPassenger(WavingPassenger p) async {
    if (!enabled || p.phone.isEmpty) return;
    try {
      final url = Uri.parse('$_base/passengers/${_safeKey(p.phone)}.json');
      await http
          .put(url, body: jsonEncode(p.toJson()))
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  static Future<void> removeWavingPassenger(String phone) async {
    if (!enabled || phone.isEmpty) return;
    try {
      final url = Uri.parse('$_base/passengers/${_safeKey(phone)}.json');
      await http.delete(url).timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  static Future<List<WavingPassenger>> fetchWavingPassengers() async {
    if (!enabled) return [];
    try {
      final url = Uri.parse('$_base/passengers.json');
      final res = await http.get(url).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 && res.body != 'null') {
        final map = jsonDecode(res.body) as Map<String, dynamic>;
        return map.values
         .where((v) => v is Map)
         .map((v) => WavingPassenger.fromJson(Map<String, dynamic>.from(v as Map)))
            .where((p) => p.phone.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MobileAds.instance.initialize();
  runApp(const XeOmApp());
}

class XeOmApp extends StatefulWidget {
  const XeOmApp({super.key});

  @override
  State<XeOmApp> createState() => _XeOmAppState();
}

class _XeOmAppState extends State<XeOmApp> {
  UserProfile? _profile;
  bool _loadingProfile = true;

  @override
  void initState() {
    super.initState();
    _loadSavedProfile();
  }

  Future<void> _loadSavedProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final phone = prefs.getString('user_phone');
    if (phone != null && phone.isNotEmpty) {
      _profile = UserProfile(
        name: prefs.getString('user_name') ?? 'Khách hàng',
        phone: phone,
        zalo: prefs.getString('user_zalo') ?? phone,
        facebook: prefs.getString('user_facebook') ?? '',
        isDriver: prefs.getBool('user_is_driver') ?? false,
      );
    }
    if (mounted) {
      setState(() => _loadingProfile = false);
    }
  }

  Future<void> _saveProfile(UserProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_name', profile.name);
    await prefs.setString('user_phone', profile.phone);
    await prefs.setString('user_zalo', profile.zalo);
    await prefs.setString('user_facebook', profile.facebook);
    await prefs.setBool('user_is_driver', profile.isDriver);
    if (mounted) {
      setState(() => _profile = profile);
    }
  }

  Future<void> _logout() async {
    final currentPhone = _profile?.phone ?? '';
    await LiveSyncService.removeDriver(currentPhone);
    await LiveSyncService.removeWavingPassenger(currentPhone);
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (mounted) {
      setState(() => _profile = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Xe Ôm',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFF57C00),
          primary: const Color(0xFFF57C00),
        ),
        useMaterial3: true,
      ),
      home: _loadingProfile
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : (_profile == null
              ? LoginScreen(onSaved: _saveProfile)
              : XeOmMainScreen(
                  profile: _profile!,
                  onUpdateProfile: _saveProfile,
                  onLogout: _logout,
                )),
    );
  }
}

class LoginScreen extends StatefulWidget {
  final Future<void> Function(UserProfile profile) onSaved;

  const LoginScreen({super.key, required this.onSaved});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _zaloCtrl = TextEditingController();
  final _fbCtrl = TextEditingController();
  bool _isDriver = false;

  void _submit() {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (name.isEmpty || phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập Họ tên và Số điện thoại để tiếp tục'),
        ),
      );
      return;
    }
    widget.onSaved(
      UserProfile(
        name: name,
        phone: phone,
        zalo: _zaloCtrl.text.trim().isEmpty ? phone : _zaloCtrl.text.trim(),
        facebook: _fbCtrl.text.trim(),
        isDriver: _isDriver,
      ),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _zaloCtrl.dispose();
    _fbCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Đăng nhập Xe Ôm'),
        backgroundColor: const Color(0xFFF57C00),
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.two_wheeler,
              size: 72,
              color: Color(0xFFF57C00),
            ),
            const SizedBox(height: 8),
            const Text(
              'Nhập thông tin để sử dụng ứng dụng',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              'Chọn đúng vai trò Khách hàng hoặc Tài xế để app hiển thị đúng bản đồ.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Họ và tên *',
                prefixIcon: Icon(Icons.person),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại *',
                prefixIcon: Icon(Icons.phone),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _zaloCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số Zalo (bỏ trống nếu trùng SĐT)',
                prefixIcon: Icon(Icons.chat),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fbCtrl,
              decoration: const InputDecoration(
                labelText: 'Link hoặc tên Facebook (tùy chọn)',
                prefixIcon: Icon(Icons.facebook),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              value: _isDriver,
              onChanged: (val) => setState(() => _isDriver = val),
              title: const Text('Tôi là Tài xế (xem khách đang vẫy)'),
              subtitle: Text(
                _isDriver
                    ? 'Đang chọn: Giao diện Tài xế nhận khách'
                    : 'Đang chọn: Giao diện Khách hàng tìm/vẫy xe',
              ),
              activeColor: const Color(0xFFF57C00),
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF57C00),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'ĐĂNG NHẬP & BẮT ĐẦU',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class XeOmMainScreen extends StatefulWidget {
  final UserProfile profile;
  final Future<void> Function(UserProfile profile) onUpdateProfile;
  final Future<void> Function() onLogout;

  const XeOmMainScreen({
    super.key,
    required this.profile,
    required this.onUpdateProfile,
    required this.onLogout,
  });

  @override
  State<XeOmMainScreen> createState() => _XeOmMainScreenState();
}

class _XeOmMainScreenState extends State<XeOmMainScreen> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      _HomeBookingTab(userProfile: widget.profile),
      const _CenterInfoTab(
        title: 'Chuyến đi',
        subtitle: 'Lịch sử các chuyến đi gần đây.',
        icon: Icons.history,
      ),
      _AccountTab(
        profile: widget.profile,
        onUpdateProfile: widget.onUpdateProfile,
        onLogout: widget.onLogout,
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      body: pages[_selectedTab],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedTab,
        onTap: (index) => setState(() => _selectedTab = index),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFFF57C00),
        unselectedItemColor: Colors.grey.shade600,
        selectedFontSize: 12,
        unselectedFontSize: 12,
        items: [
          BottomNavigationBarItem(
            icon: Icon(widget.profile.isDriver
                ? Icons.two_wheeler
                : Icons.home_outlined),
            activeIcon: Icon(
                widget.profile.isDriver ? Icons.two_wheeler : Icons.home),
            label: widget.profile.isDriver ? 'Nhận khách' : 'Trang chủ',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.access_time),
            activeIcon: Icon(Icons.access_time_filled),
            label: 'Chuyến đi',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person),
            label: 'Tài khoản',
          ),
        ],
      ),
    );
  }
}

class _HomeBookingTab extends StatefulWidget {
  final UserProfile userProfile;

  const _HomeBookingTab({required this.userProfile});

  @override
  State<_HomeBookingTab> createState() => _HomeBookingTabState();
}

class _HomeBookingTabState extends State<_HomeBookingTab> {
  final MapController _mapController = MapController();
  final TextEditingController _pickupNoteCtrl = TextEditingController();

  LatLng _pickupLatLng = const LatLng(10.3816, 105.4356);
  LatLng? _dropoffLatLng;
  List<LatLng> _routePoints = [];

  String _pickupText = 'Đang lấy vị trí hiện tại...';
  String _dropoffText = '';
  double _distanceKm = 0;
  int _estimatedFare = 0;
  bool _isCalculating = false;

  // Trạng thái dành cho Khách: đang vẫy xe chờ tài xế gọi lại
  bool _isWaving = false;

  // Trạng thái dành cho Tài xế: đang bật nhận chuyến
  bool _driverOnline = true;

  List<NearbyDriver> _onlineDrivers = [];
  List<WavingPassenger> _wavingPassengers = [];
  Timer? _syncTimer;

  // AdMob Banner Test ID chính thức của Google - đổi sang ID thật khi lên store
  static const String _testBannerAdUnitId =
      'ca-app-pub-3940256099942544/6300978111';
  BannerAd? _bannerAd;
  bool _isBannerLoaded = false;

  bool get _isDriverMode => widget.userProfile.isDriver;

  @override
  void initState() {
    super.initState();
    if (!LiveSyncService.enabled) {
      _initSampleData(_pickupLatLng);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _locateUser();
        _loadBannerAd();
        _startLiveSync();
      }
    });
  }

  /// Dữ liệu mẫu chỉ dùng khi chưa cấu hình Firebase Database URL
  void _initSampleData(LatLng center) {
    _onlineDrivers = [
      NearbyDriver(
        name: 'Tài xế Minh',
        phone: '0901234567',
        zalo: '0901234567',
        facebook: 'zalo.me',
        location: LatLng(center.latitude + 0.0018, center.longitude + 0.0015),
        isOnline: true,
      ),
      NearbyDriver(
        name: 'Tài xế Hùng',
        phone: '0912345678',
        zalo: '0912345678',
        facebook: 'zalo.me',
        location: LatLng(center.latitude - 0.0022, center.longitude + 0.0024),
        isOnline: true,
      ),
    ];

    _wavingPassengers = [
      WavingPassenger(
        name: 'Chị Lan (đang vẫy xe)',
        phone: '0987654321',
        zalo: '0987654321',
        facebook: '',
        pickupAddress: 'Gần chợ Vĩnh Tuy',
        pickupNote: 'Kế sạp trái cây đầu đường',
        dropoffAddress: 'Ngã ba cầu',
        estimatedFare: 24000,
        location: LatLng(center.latitude + 0.0021, center.longitude - 0.0012),
      ),
      WavingPassenger(
        name: 'Chú Ba (đang vẫy xe)',
        phone: '0977112233',
        zalo: '0977112233',
        facebook: '',
        pickupAddress: 'Đầu lộ nhỏ gần trạm y tế',
        pickupNote: 'Nhà có mái tôn xanh',
        dropoffAddress: 'Chưa nhập điểm đến (trao đổi qua ĐT)',
        estimatedFare: 0,
        location: LatLng(center.latitude - 0.0015, center.longitude - 0.0020),
      ),
    ];
  }

  void _startLiveSync() {
    _syncTimer?.cancel();
    _syncOnce();
    _syncTimer = Timer.periodic(const Duration(seconds: 6), (_) => _syncOnce());
  }

  Future<void> _syncOnce() async {
    if (!mounted) return;
    if (!LiveSyncService.enabled) return;

    if (_isDriverMode) {
      if (_driverOnline) {
        await LiveSyncService.publishDriver(
          NearbyDriver(
            name: widget.userProfile.name,
            phone: widget.userProfile.phone,
            zalo: widget.userProfile.zalo,
            facebook: widget.userProfile.facebook,
            location: _pickupLatLng,
            isOnline: true,
          ),
        );
      } else {
        await LiveSyncService.removeDriver(widget.userProfile.phone);
      }
      final passengers = await LiveSyncService.fetchWavingPassengers();
      if (mounted) {
        setState(() => _wavingPassengers = passengers);
      }
    } else {
      if (_isWaving) {
        await _publishCurrentWave();
      }
      final drivers = await LiveSyncService.fetchOnlineDrivers();
      if (mounted) {
        setState(() => _onlineDrivers = drivers);
      }
    }
  }

  Future<void> _publishCurrentWave() async {
    await LiveSyncService.publishWavingPassenger(
      WavingPassenger(
        name: widget.userProfile.name,
        phone: widget.userProfile.phone,
        zalo: widget.userProfile.zalo,
        facebook: widget.userProfile.facebook,
        pickupAddress: _pickupText,
        pickupNote: _pickupNoteCtrl.text.trim(),
        dropoffAddress:
            _dropoffText.isEmpty ? 'Trao đổi trực tiếp qua ĐT' : _dropoffText,
        estimatedFare: _estimatedFare,
        location: _pickupLatLng,
      ),
    );
  }

  double _metersBetween(LatLng a, LatLng b) {
    const d = Distance();
    return d.as(LengthUnit.Meter, a, b);
  }

  void _loadBannerAd() {
    final banner = BannerAd(
      adUnitId: _testBannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _bannerAd = ad as BannerAd;
            _isBannerLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (mounted) {
            setState(() {
              _bannerAd = null;
              _isBannerLoaded = false;
            });
          }
        },
      ),
    );
    banner.load();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _pickupNoteCtrl.dispose();
    _bannerAd?.dispose();
    super.dispose();
  }

  Future<void> _locateUser() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled || !mounted) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!mounted ||
          permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() => _pickupText = 'Chưa cấp quyền vị trí');
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;

      final point = LatLng(pos.latitude, pos.longitude);
      final fallbackAddr =
          'Vị trí của bạn (${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)})';

      setState(() {
        _pickupLatLng = point;
        _pickupText = fallbackAddr;
        if (!LiveSyncService.enabled) {
          _initSampleData(point);
        }
      });
      _mapController.move(point, 15.5);

      try {
        final addr = await MapService.reverseGeocode(point)
            .timeout(const Duration(seconds: 6));
        if (mounted && addr.trim().isNotEmpty) {
          setState(() => _pickupText = addr.trim());
        }
      } catch (_) {
        // Giữ nguyên fallbackAddr để không bị kẹt ở chữ "Đang lấy vị trí hiện tại..."
      }
  Future<void> _recalculateFare() async {
    if (_dropoffLatLng == null) return;
    setState(() => _isCalculating = true);
    final estimate = await MapService.calculateRoute(
      _pickupLatLng,
      _dropoffLatLng!,
    );
    if (!mounted) return;
    final fare = (estimate.distanceKm * kPricePerKm).round();
    setState(() {
      _distanceKm = estimate.distanceKm;
      _estimatedFare = fare;
      _routePoints = estimate.polylinePoints;
      _isCalculating = false;
    });
  }

  String _formatVnd(int amount) {
    final s = amount.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return '${buf.toString()}đ';
  }

  Future<void> _openPlaceSearch({required bool isPickup}) async {
    final selected = await showModalBottomSheet<PlaceResult>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => _PlaceSearchSheet(
        title: isPickup ? 'Tìm điểm đón' : 'Tìm điểm đến',
      ),
    );

    if (selected != null && mounted) {
      setState(() {
        if (isPickup) {
          _pickupLatLng = selected.location;
          _pickupText = selected.displayName;
        } else {
          _dropoffLatLng = selected.location;
          _dropoffText = selected.displayName;
        }
      });
      _mapController.move(selected.location, 15.2);
      await _recalculateFare();
    }
  }

  /// Khách bấm vào icon xe máy của TÀI XẾ GẦN ĐÓ trên bản đồ
  void _showDriverDetailSheet(NearbyDriver driver) {
    final distMeters = _metersBetween(_pickupLatLng, driver.location).round();
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFF57C00),
                  child: Icon(Icons.two_wheeler, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        driver.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Cách bạn khoảng $distMeters m • Đang bật app',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.green.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('SĐT tài xế: ${driver.phone}'),
            if (_distanceKm > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Chuyến của bạn: ${_distanceKm.toStringAsFixed(2)} km • Dự kiến ${_formatVnd(_estimatedFare)}',
                  style: const TextStyle(
                    color: Color(0xFFE65100),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            ContactActionRow(
              phone: driver.phone,
              zalo: driver.zalo,
              facebook: driver.facebook,
            ),
          ],
        ),
      ),
    );
  }

  /// Tài xế bấm vào icon KHÁCH ĐANG VẪY trên bản đồ
  void _showPassengerDetailSheet(WavingPassenger passenger) {
    final distMeters =
        _metersBetween(_pickupLatLng, passenger.location).round();
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Colors.green,
                  child: Icon(Icons.front_hand, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        passenger.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Cách bạn khoảng $distMeters m',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.green.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Điểm đón: ${passenger.pickupAddress}'),
            if (passenger.pickupNote.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Ghi chú điểm đón: ${passenger.pickupNote}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1565C0),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Điểm đến: ${passenger.dropoffAddress}'),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('SĐT khách: ${passenger.phone}'),
            ),
            if (passenger.estimatedFare > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Giá dự kiến: ${_formatVnd(passenger.estimatedFare)}',
                  style: const TextStyle(
                    color: Color(0xFFE65100),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            const Text(
              'Bấm gọi lại để xác nhận đón khách:',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ContactActionRow(
              phone: passenger.phone,
              zalo: passenger.zalo,
              facebook: passenger.facebook,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleWave() async {
    final nextState = !_isWaving;
    setState(() => _isWaving = nextState);
    if (nextState) {
      await _publishCurrentWave();
    } else {
      await LiveSyncService.removeWavingPassenger(widget.userProfile.phone);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextState
              ? 'Đã bật VẪY XE! Tài xế gần bạn sẽ thấy và gọi lại ngay.'
              : 'Đã hủy trạng thái vẫy xe.',
        ),
        backgroundColor: nextState ? Colors.green.shade700 : Colors.grey.shade800,
      ),
    );
  }

  Future<void> _toggleDriverOnline(bool val) async {
    setState(() => _driverOnline = val);
    if (val) {
      await LiveSyncService.publishDriver(
        NearbyDriver(
          name: widget.userProfile.name,
          phone: widget.userProfile.phone,
          zalo: widget.userProfile.zalo,
          facebook: widget.userProfile.facebook,
          location: _pickupLatLng,
          isOnline: true,
        ),
      );
    } else {
      await LiveSyncService.removeDriver(widget.userProfile.phone);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Thanh tiêu đề cam phía trên
        Container(
          color: const Color(0xFFF57C00),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(width: 40),
                  Text(
                    _isDriverMode ? 'Xe Ôm • Tài xế' : 'Xe Ôm',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Icon(
                    Icons.two_wheeler,
                    color: Colors.white,
                    size: 32,
                  ),
                ],
              ),
            ),
          ),
        ),

        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _pickupLatLng,
                    initialZoom: 15.2,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.vip.xeom',
                    ),
                    if (!_isDriverMode && _routePoints.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _routePoints,
                            strokeWidth: 4.5,
                            color: const Color(0xFF1565C0),
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        // Vị trí của chính người đang mở app
                        Marker(
                          point: _pickupLatLng,
                          width: 48,
                          height: 48,
                          child: Icon(
                            _isDriverMode
                                ? Icons.navigation
                                : (_isWaving
                                    ? Icons.front_hand
                                    : Icons.location_on),
                            color: _isDriverMode
                                ? const Color(0xFF1565C0)
                                : (_isWaving
                                    ? Colors.blue.shade700
                                    : Colors.green),
                            size: 38,
                          ),
                        ),
                        if (!_isDriverMode && _dropoffLatLng != null)
                          Marker(
                            point: _dropoffLatLng!,
                            width: 40,
                            height: 40,
                            child: const Icon(
                              Icons.location_on,
                              color: Colors.redAccent,
                              size: 38,
                            ),
                          ),

                        // LUỒNG KHÁCH: Hiện icon xe máy của TÀI XẾ GẦN ĐÓ (bấm vào để xem & gọi)
                        if (!_isDriverMode)
                          ..._onlineDrivers
                              .where((d) => d.phone != widget.userProfile.phone)
                              .map(
                                (driver) => Marker(
                                  point: driver.location,
                                  width: 48,
                                  height: 48,
                                  child: GestureDetector(
                                    onTap: () => _showDriverDetailSheet(driver),
                                    child: Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF57C00),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2.5,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black26,
                                            blurRadius: 5,
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.two_wheeler,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                        // LUỒNG TÀI XẾ: Hiện icon người vẫy xe của KHÁCH ĐANG VẪY (bấm vào để gọi khách)
                        if (_isDriverMode && _driverOnline)
                          ..._wavingPassengers
                              .where((p) => p.phone != widget.userProfile.phone)
                              .map(
                                (passenger) => Marker(
                                  point: passenger.location,
                                  width: 52,
                                  height: 52,
                                  child: GestureDetector(
                                    onTap: () =>
                                        _showPassengerDetailSheet(passenger),
                                    child: Container(
                                      padding: const EdgeInsets.all(7),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade600,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2.5,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black26,
                                            blurRadius: 5,
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.front_hand,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ],
                    ),
                  ],
                ),
              ),

              Positioned(
                top: 14,
                left: 14,
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  elevation: 3,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _locateUser,
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.my_location,
                        color: Colors.black87,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),

              // Bảng điều khiển phía dưới khác nhau rõ rệt theo vai trò
              Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isDriverMode)
                        _buildDriverPanel()
                      else
                        _buildPassengerPanel(),
                      if (_isBannerLoaded && _bannerAd != null)
                        Container(
                          margin: const EdgeInsets.only(top: 6),
                          width: _bannerAd!.size.width.toDouble(),
                          height: _bannerAd!.size.height.toDouble(),
                          child: AdWidget(ad: _bannerAd!),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Panel dưới cho LUỒNG TÀI XẾ
  Widget _buildDriverPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.front_hand, color: Colors.green, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _driverOnline
                      ? 'Đang bật nhận khách • Có ${_wavingPassengers.length} khách đang vẫy'
                      : 'Bạn đang tắt nhận khách',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Switch(
                value: _driverOnline,
                activeColor: Colors.green,
                onChanged: _toggleDriverOnline,
              ),
            ],
          ),
          const Divider(height: 12),
          Text(
            'Chạm vào biểu tượng bàn tay màu xanh trên bản đồ để xem vị trí và gọi lại cho khách.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 8),
          if (_driverOnline)
            ..._wavingPassengers.map(
              (p) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.green,
                  child: Icon(Icons.front_hand, color: Colors.white, size: 16),
                ),
                title: Text(
                  p.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Đón: ${p.pickupAddress}${p.pickupNote.isNotEmpty ? " (${p.pickupNote})" : ""} • ${_metersBetween(_pickupLatLng, p.location).round()} m',
                ),
                trailing: const Icon(Icons.phone, color: Color(0xFFF57C00)),
                onTap: () => _showPassengerDetailSheet(p),
              ),
            ),
        ],
      ),
    );
  }

  /// Panel dưới cho LUỒNG KHÁCH HÀNG
  Widget _buildPassengerPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _openPlaceSearch(isPickup: true),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.location_on, color: Colors.green, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Điểm đón',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        Text(
                          _pickupText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.search, color: Colors.grey.shade600),
                ],
              ),
            ),
          ),

          // Ô ghi chú mờ dưới vị trí đón: không bắt buộc nhập
          Padding(
            padding: const EdgeInsets.only(left: 40, right: 4, top: 2, bottom: 4),
            child: TextField(
              controller: _pickupNoteCtrl,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Gần quán / nhà / cổng... (không bắt buộc)',
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
            ),
          ),

          const Divider(height: 12),
          InkWell(
            onTap: () => _openPlaceSearch(isPickup: false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on,
                    color: Colors.redAccent,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Điểm đến (có thể bỏ trống nếu chỉ vẫy xe)',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        Text(
                          _dropoffText.isEmpty
                              ? 'Bạn muốn đi đâu?'
                              : _dropoffText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: _dropoffText.isEmpty
                                ? FontWeight.normal
                                : FontWeight.w600,
                            color: _dropoffText.isEmpty
                                ? Colors.grey.shade500
                                : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.search, color: Colors.grey.shade600),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Giá dự kiến (${_formatVnd(kPricePerKm)}/km)',
                style: const TextStyle(fontSize: 13),
              ),
              _isCalculating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _estimatedFare > 0
                          ? _formatVnd(_estimatedFare)
                          : 'Bấm vẫy hoặc chọn điểm đến',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFF5722),
                      ),
                    ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _toggleWave,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    _isWaving ? Colors.green.shade700 : const Color(0xFFFF7A00),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(
                _isWaving ? Icons.check_circle : Icons.front_hand,
                size: 24,
              ),
              label: Text(
                _isWaving
                    ? 'ĐANG VẪY XE (CHỜ TÀI XẾ GỌI)'
                    : 'VẪY XE NGAY (TÀI XẾ SẼ GỌI)',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceSearchSheet extends StatefulWidget {
  final String title;

  const _PlaceSearchSheet({required this.title});

  @override
  State<_PlaceSearchSheet> createState() => _PlaceSearchSheetState();
}

class _PlaceSearchSheetState extends State<_PlaceSearchSheet> {
  final _ctrl = TextEditingController();
  List<PlaceResult> _results = [];
  bool _searching = false;

  Future<void> _search() async {
    setState(() => _searching = true);
    final list = await MapService.searchPlaces(_ctrl.text);
    if (mounted) {
      setState(() {
        _results = list;
        _searching = false;
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: const InputDecoration(
                    hintText: 'Nhập tên đường, xã/phường, địa danh...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _search,
                icon: const Icon(Icons.search),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFF57C00),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_searching) const LinearProgressIndicator(),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _results.length,
              itemBuilder: (ctx, i) {
                final item = _results[i];
                return ListTile(
                  leading: const Icon(Icons.place, color: Color(0xFFF57C00)),
                  title: Text(
                    item.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(ctx, item),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountTab extends StatelessWidget {
  final UserProfile profile;
  final Future<void> Function(UserProfile profile) onUpdateProfile;
  final Future<void> Function() onLogout;

  const _AccountTab({
    required this.profile,
    required this.onUpdateProfile,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tài khoản'),
        backgroundColor: const Color(0xFFF57C00),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: profile.isDriver
                    ? Colors.green
                    : const Color(0xFFF57C00),
                child: Icon(
                  profile.isDriver ? Icons.two_wheeler : Icons.person,
                  color: Colors.white,
                ),
              ),
              title: Text(
                profile.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'SĐT: ${profile.phone}\nZalo: ${profile.zalo}\nVai trò: ${profile.isDriver ? "Tài xế (xem khách đang vẫy)" : "Khách hàng (tìm & vẫy xe)"}',
              ),
              isThreeLine: true,
            ),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            value: profile.isDriver,
            activeColor: Colors.green,
            title: const Text('Chuyển nhanh sang chế độ Tài xế'),
            subtitle: const Text('Bật để xem khách đang vẫy quanh bạn'),
            onChanged: (val) => onUpdateProfile(
              UserProfile(
                name: profile.name,
                phone: profile.phone,
                zalo: profile.zalo,
                facebook: profile.facebook,
                isDriver: val,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
            label: const Text('Đăng xuất / Xóa dữ liệu'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _CenterInfoTab extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const _CenterInfoTab({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        backgroundColor: const Color(0xFFF57C00),
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 54, color: const Color(0xFFF57C00)),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
