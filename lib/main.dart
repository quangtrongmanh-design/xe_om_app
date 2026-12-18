import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'utils/map_service.dart';
import 'widgets/contact_action_row.dart';

/// ĐƠN GIÁ CHỦ APP ĐIỀU CHỈNH (đồng / 1 km)
const int kPricePerKm = 8000;

/// URL FIREBASE REALTIME DATABASE (0đ/tháng)
const String kFirebaseDatabaseUrl =
    'https://xe-om-app-default-rtdb.asia-southeast1.firebasedatabase.app';

const int kWaveDurationSeconds = 5 * 60;
const String kRideChannelId = 'xe_om_new_ride_v2';

final FlutterLocalNotificationsPlugin kLocalNotifications =
    FlutterLocalNotificationsPlugin();

bool _notificationsReady = false;

Future<void> _initNotifications() async {
  try {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    final ok = await kLocalNotifications
        .initialize(
          const InitializationSettings(android: androidInit),
        )
        .timeout(const Duration(seconds: 4));
    _notificationsReady = ok ?? true;

    final androidPlugin = kLocalNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    const channel = AndroidNotificationChannel(
      kRideChannelId,
      'Thông báo cuốc xe mới',
      description: 'Báo chuông và nổ thông báo khi có khách vẫy trong 7 km',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
    await androidPlugin
        ?.createNotificationChannel(channel)
        .timeout(const Duration(seconds: 4));

    await androidPlugin
        ?.requestNotificationsPermission()
        .timeout(const Duration(seconds: 4));
  } catch (_) {
    _notificationsReady = false;
  }
}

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
  final int updatedAt;

  NearbyDriver({
    required this.name,
    required this.phone,
    required this.zalo,
    required this.facebook,
    required this.location,
    required this.isOnline,
    this.updatedAt = 0,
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
        updatedAt: ((j['updatedAt'] ?? 0) as num).toInt(),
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
  final int updatedAt;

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
    this.updatedAt = 0,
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
        updatedAt: ((j['updatedAt'] ?? 0) as num).toInt(),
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
        'updatedAt': updatedAt == 0
            ? DateTime.now().millisecondsSinceEpoch
            : updatedAt,
      };
}

class LiveSyncService {
  static String get _base =>
      kFirebaseDatabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  static bool get enabled => _base.isNotEmpty;

  static String _safeKey(String phone) =>
      phone.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');

  static bool _isValidCoord(LatLng p) =>
      p.latitude.abs() > 0.0001 &&
      p.longitude.abs() > 0.0001 &&
      p.latitude.abs() <= 90 &&
      p.longitude.abs() <= 180;

  static Future<void> publishDriver(NearbyDriver driver) async {
    if (!enabled || driver.phone.isEmpty || !_isValidCoord(driver.location)) {
      return;
    }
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
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        const maxDriverAgeMs = 15 * 60 * 1000;
        final map = jsonDecode(res.body) as Map<String, dynamic>;
        return map.values
            .where((v) => v is Map)
            .map((v) =>
                NearbyDriver.fromJson(Map<String, dynamic>.from(v as Map)))
            .where((d) =>
                d.isOnline &&
                d.phone.isNotEmpty &&
                _isValidCoord(d.location) &&
                (d.updatedAt == 0 || (nowMs - d.updatedAt) <= maxDriverAgeMs))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> publishWavingPassenger(WavingPassenger p) async {
    if (!enabled || p.phone.isEmpty || !_isValidCoord(p.location)) return;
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
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        const maxWaveAgeMs = kWaveDurationSeconds * 1000;
        final map = jsonDecode(res.body) as Map<String, dynamic>;
        return map.values
            .where((v) => v is Map)
            .map((v) =>
                WavingPassenger.fromJson(Map<String, dynamic>.from(v as Map)))
            .where((p) =>
                p.phone.isNotEmpty &&
                _isValidCoord(p.location) &&
                p.updatedAt > 0 &&
                (nowMs - p.updatedAt) <= maxWaveAgeMs)
            .toList();
      }
    } catch (_) {}
    return [];
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const XeOmApp());

  unawaited(
    MobileAds.instance
        .initialize()
        .timeout(const Duration(seconds: 6))
        .catchError((_) => InitializationStatus({})),
  );
  unawaited(_initNotifications());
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
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 4));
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
    } catch (_) {}
    if (mounted) {
      setState(() => _loadingProfile = false);
    }
  }

  Future<void> _saveProfile(UserProfile profile) async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 4));
      await prefs.setString('user_name', profile.name);
      await prefs.setString('user_phone', profile.phone);
      await prefs.setString('user_zalo', profile.zalo);
      await prefs.setString('user_facebook', profile.facebook);
      await prefs.setBool('user_is_driver', profile.isDriver);
    } catch (_) {}
    if (mounted) {
      setState(() => _profile = profile);
    }
  }

  Future<void> _logout() async {
    final currentPhone = _profile?.phone ?? '';
    unawaited(LiveSyncService.removeDriver(currentPhone));
    unawaited(LiveSyncService.removeWavingPassenger(currentPhone));
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 4));
      await prefs.clear();
    } catch (_) {}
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
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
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
            const Icon(Icons.two_wheeler, size: 72, color: Color(0xFFF57C00)),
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
            activeIcon:
                Icon(widget.profile.isDriver ? Icons.two_wheeler : Icons.home),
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

  bool _isWaving = false;
  DateTime? _waveStartedAt;
  Timer? _waveExpireTimer;
  bool _driverOnline = true;

  List<NearbyDriver> _onlineDrivers = [];
  List<WavingPassenger> _wavingPassengers = [];
  final Set<String> _alertedPassengerPhones = {};
  WavingPassenger? _bubblePassenger;
  int? _bubbleDistMeters;
  Timer? _bubbleHideTimer;
  bool _isAlertDialogShowing = false;
  static const double _alertRadiusMeters = 7000;
  Timer? _syncTimer;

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
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    ];
  }

  void _startLiveSync() {
    _syncTimer?.cancel();
    _syncOnce();
    _syncTimer = Timer.periodic(const Duration(seconds: 6), (_) => _syncOnce());
  }

  Future<void> _syncOnce() async {
    if (!mounted || !LiveSyncService.enabled) return;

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
        final activePhones = passengers.map((e) => e.phone).toSet();
        _alertedPassengerPhones.removeWhere((ph) => !activePhones.contains(ph));

        if (_driverOnline) {
          for (final p in passengers) {
            if (_alertedPassengerPhones.contains(p.phone)) continue;
            final dist = _metersBetween(_pickupLatLng, p.location).round();
            if (dist <= _alertRadiusMeters) {
              _alertedPassengerPhones.add(p.phone);
              unawaited(_playTengTengAlert(p, dist));
            }
          }
        }
        setState(() => _wavingPassengers = passengers);
      }
    } else {
      if (_isWaving) {
        if (_isWaveExpired()) {
          await _expireWave();
        } else {
          await _publishCurrentWave();
        }
      }
      final drivers = await LiveSyncService.fetchOnlineDrivers();
      if (mounted) {
        setState(() => _onlineDrivers = drivers);
      }
    }
  }

  Future<void> _playTengTengAlert(WavingPassenger p, int distMeters) async {
    final kmText = distMeters >= 1000
        ? '${(distMeters / 1000).toStringAsFixed(1)} km'
        : '$distMeters m';

    try {
      if (!_notificationsReady) {
        await _initNotifications();
      }
      if (_notificationsReady) {
        const androidDetails = AndroidNotificationDetails(
          kRideChannelId,
          'Thông báo cuốc xe mới',
          channelDescription:
              'Báo chuông và nổ thông báo khi có khách vẫy trong 7 km',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          fullScreenIntent: true,
          category: AndroidNotificationCategory.call,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          ticker: 'Có khách mới vẫy xe!',
        );
        await kLocalNotifications.show(
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          'Có khách mới vẫy xe ($kmText)',
          '${p.name} •${p.pickupAddress}'
              '${p.pickupNote.isNotEmpty ? ' (${p.pickupNote})' : ''}',
          const NotificationDetails(android: androidDetails),
        );
      }
      for (int i = 0; i < 3; i++) {
        await SystemSound.play(SystemSoundType.alert);
        await HapticFeedback.vibrate();
        await Future.delayed(const Duration(milliseconds: 260));
      }
    } catch (_) {}

    if (!mounted) return;
    _bubbleHideTimer?.cancel();
    setState(() {
      _bubblePassenger = p;
      _bubbleDistMeters = distMeters;
    });
    _bubbleHideTimer = Timer(const Duration(seconds: 12), () {
      if (mounted) setState(() => _bubblePassenger = null);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFFF57C00),
        duration: const Duration(seconds: 6),
        content: Text('TENG TENG! Khách mới cách $kmText:${p.name}'),
        action: SnackBarAction(
          label: 'ĐÓN',
          textColor: Colors.white,
          onPressed: () => _showPassengerDetailSheet(p),
        ),
      ),
    );

    if (!_isAlertDialogShowing) {
      _isAlertDialogShowing = true;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.notifications_active, color: Color(0xFFF57C00)),
              SizedBox(width: 8),
              Expanded(child: Text('Có khách vẫy trong 7 km!')),
            ],
          ),
          content: Text(
            '${p.name} • Cách $kmText\nĐiểm đón: ${p.pickupAddress}'
            '${p.pickupNote.isNotEmpty ? '\nGhi chú: ${p.pickupNote}' : ''}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Để sau'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _showPassengerDetailSheet(p);
              },
              child: const Text('Xem & Gọi'),
            ),
          ],
        ),
      );
      _isAlertDialogShowing = false;
    }
  }

  bool _isWaveExpired() {
    if (_waveStartedAt == null) return false;
    return DateTime.now().difference(_waveStartedAt!).inSeconds >=
        kWaveDurationSeconds;
  }

  Future<void> _expireWave() async {
    _waveExpireTimer?.cancel();
    _waveExpireTimer = null;
    _waveStartedAt = null;
    await LiveSyncService.removeWavingPassenger(widget.userProfile.phone);
    if (!mounted) return;
    setState(() => _isWaving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Đã hết 5 phút vẫy xe nên hệ thống tự tắt. Hãy bấm vẫy lại hoặc bấm trực tiếp xe tài xế đang hiển thị để gọi.',
        ),
      ),
    );
  }

  Future<void> _publishCurrentWave() async {
    final startedMs =
        (_waveStartedAt ?? DateTime.now()).millisecondsSinceEpoch;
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
        updatedAt: startedMs,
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
    _waveExpireTimer?.cancel();
    _bubbleHideTimer?.cancel();
    _pickupNoteCtrl.dispose();
    _bannerAd?.dispose();
    super.dispose();
  }

  Future<void> _locateUser() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled || !mounted) {
        if (mounted) setState(() => _pickupText = 'Chưa bật GPS trên máy');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!mounted ||
          permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _pickupText = 'Chưa cấp quyền vị trí');
        return;
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }
      if (pos == null || !mounted) {
        if (mounted) setState(() => _pickupText = 'Không lấy được GPS');
        return;
      }

      final point = LatLng(pos.latitude, pos.longitude);
      final fallbackAddr =
          'Vị trí của bạn (${point.latitude.toStringAsFixed(4)},${point.longitude.toStringAsFixed(4)})';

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
      } catch (_) {}

      if (!_isDriverMode && _dropoffLatLng != null) {
        await _recalculateFare();
      }
      await _syncOnce();
    } catch (_) {
      if (mounted) setState(() => _pickupText = 'Không lấy được GPS');
    }
  }

  Future<void> _recalculateFare() async {
    if (_dropoffLatLng == null) return;
    setState(() => _isCalculating = true);
    double km = 0;
    List<LatLng> pts = [];
    try {
      final estimate = await MapService.calculateRoute(
        _pickupLatLng,
        _dropoffLatLng!,
      ).timeout(const Duration(
