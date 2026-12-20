import 'package:audioplayers/audioplayers.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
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

const int kPricePerKm = 8000;
const String kFirebaseDatabaseUrl =
    'https://xe-om-app-default-rtdb.asia-southeast1.firebasedatabase.app';
const int kWaveDurationSeconds = 5 * 60;
const String kRideChannelId = 'xe_om_new_ride_v6';

final FlutterLocalNotificationsPlugin kLocalNotifications =
    FlutterLocalNotificationsPlugin();

bool _notificationsReady = false;

Future<void> _openGoogleMapsToPickup(
  BuildContext context, {
  required double lat,
  required double lng,
  String? label,
}) async {
  final uri = Uri.parse(
    'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
  );
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
      context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Không mở được Google Maps${label != null ? ' ($label)' : ''}',
        ),
      ),
    );
  }
}

Future<void> _initNotifications() async {
  try {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    final ok = await kLocalNotifications
        .initialize(const InitializationSettings(android: androidInit))
        .timeout(const Duration(seconds: 4));
    _notificationsReady = ok ?? true;

   final androidPlugin = kLocalNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin
        ?.requestNotificationsPermission()
        .timeout(const Duration(seconds: 4));

    final vibrationPattern = Int64List.fromList([0, 600, 200, 600, 200, 800]);
    final channel = AndroidNotificationChannel(
      kRideChannelId,
      'Thông báo cuốc xe mới',
      description: 'Báo chuông và nổ thông báo khi có khách vẫy trong 7 km',
      importance: Importance.max,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound('ride_alert'),
      enableVibration: true,
      vibrationPattern: vibrationPattern,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
    await androidPlugin
        ?.createNotificationChannel(channel)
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
            .whereType()
            .map((v) => NearbyDriver.fromJson(Map<String, dynamic>.from(v)))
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
            .whereType()
            .map((v) =>
                WavingPassenger.fromJson(Map<String, dynamic>.from(v)))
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
      const _GuideTab(),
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
          const BottomNavigationBarItem(
            icon: Icon(Icons.menu_book_outlined),
            activeIcon: Icon(Icons.menu_book),
            label: 'Hướng dẫn',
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
      if (!mounted) return;

      final activePhones = passengers.map((e) => e.phone).toSet();
      _alertedPassengerPhones.removeWhere((ph) => !activePhones.contains(ph));

      if (_driverOnline) {
        for (final p in passengers) {
          final phone = p.phone.trim();
          if (phone.isEmpty || _alertedPassengerPhones.contains(phone)) continue;
          final dist = _metersBetween(_pickupLatLng, p.location).round();
          if (dist <= _alertRadiusMeters) {
            _alertedPassengerPhones.add(phone);
            unawaited(_playTengTengAlert(p, dist));
          }
        }
      }
      setState(() => _wavingPassengers = passengers);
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
        final vibrationPattern =
            Int64List.fromList([0, 600, 200, 600, 200, 800]);
        final androidDetails = AndroidNotificationDetails(
          kRideChannelId,
          'Thông báo cuốc xe mới',
          channelDescription:
              'Báo chuông và rung mạnh khi có khách vẫy trong 7 km',
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          sound: const RawResourceAndroidNotificationSound('ride_alert'),
          enableVibration: true,
          vibrationPattern: vibrationPattern,
          fullScreenIntent: true,
          category: AndroidNotificationCategory.alarm,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          ticker: 'Có khách mới vẫy xe!',
        );
        final notifId =
            DateTime.now().millisecondsSinceEpoch.remainder(1000000000);
        await kLocalNotifications.show(
          notifId,
          'Có khách mới vẫy xe ($kmText)',
          '${p.name} • ${p.pickupAddress}'
              '${p.pickupNote.isNotEmpty ? ' (${p.pickupNote})' : ''}',
          NotificationDetails(android: androidDetails),
        );
      }

      final player = AudioPlayer();
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.alarm,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
      await player.setVolume(1.0);
      await player.play(AssetSource('sounds/ride_alert.mp3'));
      unawaited(
        player.onPlayerComplete.first.timeout(
          const Duration(seconds: 20),
          onTimeout: () {},
        ).whenComplete(player.dispose),
      );

      for (int i = 0; i < 6; i++) {
        await SystemSound.play(SystemSoundType.alert);
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 140));
        await HapticFeedback.vibrate();
        await Future.delayed(const Duration(milliseconds: 220));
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
        content: Text('TENG TENG! Khách mới cách $kmText: ${p.name}'),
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

      for (int i = 0; i < 6; i++) {
        await SystemSound.play(SystemSoundType.alert);
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 140));
        await HapticFeedback.vibrate();
        await Future.delayed(const Duration(milliseconds: 220));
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
        content: Text('TENG TENG! Khách mới cách $kmText: ${p.name}'),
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
      ).timeout(const Duration(seconds: 7));
      km = estimate.distanceKm;
      pts = estimate.polylinePoints;
    } catch (_) {}

    if (km <= 0) {
      km = (_metersBetween(_pickupLatLng, _dropoffLatLng!) / 1000.0) * 1.25;
      pts = [_pickupLatLng, _dropoffLatLng!];
    }

    if (!mounted) return;
    final rawFare = km * kPricePerKm;
    final roundedFare = ((rawFare / 1000).round()) * 1000;
    setState(() {
      _distanceKm = km;
      _estimatedFare = roundedFare > 0 ? roundedFare : kPricePerKm;
      _routePoints = pts;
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

  Future<void> _openGoogleMapsForDropoff() async {
    final query = _dropoffText.isNotEmpty
        ? Uri.encodeComponent(_dropoffText)
        : '${_pickupLatLng.latitude},${_pickupLatLng.longitude}';
    final uri =
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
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
        anchor: _pickupLatLng,
        showOpenGoogleMaps: !isPickup,
        onOpenGoogleMaps: _openGoogleMapsForDropoff,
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
                  'Chuyến của bạn: ${_distanceKm.toStringAsFixed(2)} km • Giá tham khảo ${_formatVnd(_estimatedFare)}',
                  style: const TextStyle(
                    color: Color(0xFFE65100),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 12),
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
                IconButton(
                  tooltip: 'Chỉ đường Google Maps',
                  icon: const Icon(
                    Icons.directions,
                    color: Color(0xFFF57C00),
                    size: 28,
                  ),
                  onPressed: () => _openGoogleMapsToPickup(
                    ctx,
                    lat: passenger.location.latitude,
                    lng: passenger.location.longitude,
                    label: passenger.name,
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
                  'Giá tham khảo: ${_formatVnd(passenger.estimatedFare)}',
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
    _waveExpireTimer?.cancel();
    _waveExpireTimer = null;

    if (nextState) {
      _waveStartedAt = DateTime.now();
      setState(() => _isWaving = true);
      await _publishCurrentWave();
      _waveExpireTimer = Timer(
        const Duration(seconds: kWaveDurationSeconds),
        _expireWave,
      );
    } else {
      _waveStartedAt = null;
      setState(() => _isWaving = false);
      await LiveSyncService.removeWavingPassenger(widget.userProfile.phone);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextState
              ? 'Đã bật VẪY XE (tự tắt sau 5 phút). Tài xế gần bạn sẽ thấy và gọi lại ngay.'
              : 'Đã hủy trạng thái vẫy xe.',
        ),
        backgroundColor:
            nextState ? Colors.green.shade700 : Colors.grey.shade800,
      ),
    );
  }

  Future<void> _toggleDriverOnline(bool val) async {
    setState(() => _driverOnline = val);
    if (val) {
      await _syncOnce();
    } else {
      await LiveSyncService.removeDriver(widget.userProfile.phone);
    }
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[
      Marker(
        point: _pickupLatLng,
        width: 48,
        height: 48,
        child: Container(
          decoration: BoxDecoration(
            color: _isDriverMode ? const Color(0xFFF57C00) : Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: Icon(
            _isDriverMode ? Icons.two_wheeler : Icons.my_location,
            color: Colors.white,
            size: 24,
          ),
        ),
      ),
      if (_dropoffLatLng != null && !_isDriverMode)
        Marker(
          point: _dropoffLatLng!,
          width: 44,
          height: 44,
          child: const Icon(Icons.location_on, color: Colors.red, size: 42),
        ),
      if (!_isDriverMode)
        ..._onlineDrivers.map(
          (d) => Marker(
            point: d.location,
            width: 42,
            height: 42,
            child: GestureDetector(
              onTap: () => _showDriverDetailSheet(d),
              child: const CircleAvatar(
                backgroundColor: Color(0xFFF57C00),
                child: Icon(Icons.two_wheeler, color: Colors.white, size: 22),
              ),
            ),
          ),
        ),
      if (_isDriverMode)
        ..._wavingPassengers.map(
          (p) => Marker(
            point: p.location,
            width: 44,
            height: 44,
            child: GestureDetector(
              onTap: () => _showPassengerDetailSheet(p),
              child: const CircleAvatar(
                backgroundColor: Colors.green,
                child: Icon(Icons.front_hand, color: Colors.white, size: 22),
              ),
            ),
          ),
        ),
    ];

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _pickupLatLng,
                  initialZoom: 15.0,
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.xe_om_app',
                  ),
                  if (_routePoints.isNotEmpty && !_isDriverMode)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _routePoints,
                          strokeWidth: 4.5,
                          color: const Color(0xFFF57C00),
                        ),
                      ],
                    ),
                  MarkerLayer(markers: markers),
                ],
              ),
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                right: 12,
                child: FloatingActionButton.small(
                  heroTag: 'locate_btn',
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFFF57C00),
                  onPressed: _locateUser,
                  child: const Icon(Icons.gps_fixed),
                ),
              ),
              if (_isDriverMode && _bubblePassenger != null)
                Positioned(
                  left: 12,
                  right: 68,
                  top: MediaQuery.of(context).padding.top + 8,
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(28),
                    color: const Color(0xFFF57C00),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(28),
                      onTap: () {
                        final target = _bubblePassenger!;
                        setState(() => _bubblePassenger = null);
                        _showPassengerDetailSheet(target);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            const CircleAvatar(
                              radius: 18,
                              backgroundColor: Colors.white,
                              child: Icon(Icons.front_hand,
                                  color: Colors.green, size: 20),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Khách vẫy • ${_bubbleDistMeters ?? 0} m',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    _bubblePassenger!.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close,
                                  color: Colors.white, size: 18),
                              onPressed: () =>
                                  setState(() => _bubblePassenger = null),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Card(
                  elevation: 6,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: _isDriverMode
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                value: _driverOnline,
                                onChanged: _toggleDriverOnline,
                                title: const Text(
                                  'Đang bật nhận khách',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  'Thấy ${_wavingPassengers.length} khách đang vẫy quanh đây (chuông 7 km)',
                                ),
                                activeColor: Colors.green,
                              ),
                              if (_wavingPassengers.isNotEmpty)
                                SizedBox(
                                  height: 96,
                                  child: ListView.separated(
                                    itemCount: _wavingPassengers.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 6),
                                    itemBuilder: (ctx, i) {
                                      final p = _wavingPassengers[i];
                                      final dist = _metersBetween(
                                              _pickupLatLng, p.location)
                                          .round();
                                      return ListTile(
                                        dense: true,
                                        tileColor: Colors.green.shade50,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        leading: const Icon(Icons.front_hand,
                                            color: Colors.green),
                                        title: Text(
                                          '${p.name} • $dist m',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold),
                                        ),
                                        subtitle: Text(
                                          p.pickupNote.isNotEmpty
                                              ? '${p.pickupAddress} (${p.pickupNote})'
                                              : p.pickupAddress,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing:
                                            const Icon(Icons.chevron_right),
                                        onTap: () =>
                                            _showPassengerDetailSheet(p),
                                      );
                                    },
                                  ),
                                ),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.my_location,
                                    color: Colors.blue),
                                title: Text(
                                  _pickupText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () => _openPlaceSearch(isPickup: true),
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(Icons.location_on,
                                          color: Colors.red),
                                      title: Text(
                                        _dropoffText.isEmpty
                                            ? 'Chọn điểm đến (tùy chọn)'
                                            : _dropoffText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onTap: () =>
                                          _openPlaceSearch(isPickup: false),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Tìm điểm đến có gợi ý',
                                    icon: const Icon(Icons.search,
                                        color: Color(0xFF1565C0)),
                                    onPressed: () =>
                                        _openPlaceSearch(isPickup: false),
                                  ),
                                ],
                              ),
                              TextField(
                                controller: _pickupNoteCtrl,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  hintText:
                                      'Ghi chú điểm đón (không bắt buộc)...',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: _isCalculating
                                    ? const LinearProgressIndicator()
                                    : Text(
                                        _distanceKm > 0
                                            ? 'Khoảng cách: ${_distanceKm.toStringAsFixed(2)} km • Giá tham khảo: ${_formatVnd(_estimatedFare)} (${_formatVnd(kPricePerKm)}/km)'
                                            : 'Đơn giá tham khảo: ${_formatVnd(kPricePerKm)}/km • Bấm kính lúp để tìm điểm đến',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFE65100),
                                        ),
                                      ),
                              ),
                              const SizedBox(height: 8),
                              ElevatedButton.icon(
                                onPressed: _toggleWave,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isWaving
                                      ? Colors.red.shade600
                                      : const Color(0xFFF57C00),
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                                icon: Icon(_isWaving
                                    ? Icons.close
                                    : Icons.front_hand),
                                label: Text(
                                  _isWaving ? 'HỦY VẪY XE' : 'VẪY XE NGAY',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Lưu ý: Khách vẫy trong vòng 5 phút sẽ tự động tắt. Nếu sau 5 phút chưa có tài xế gọi, nên bấm vẫy lại hoặc bấm trực tiếp xe tài xế đang hiển thị để gọi.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_isBannerLoaded && _bannerAd != null)
          SizedBox(
            width: _bannerAd!.size.width.toDouble(),
            height: _bannerAd!.size.height.toDouble(),
            child: AdWidget(ad: _bannerAd!),
          ),
      ],
    );
  }
}

class _PlaceSearchSheet extends StatefulWidget {
  final String title;
  final LatLng anchor;
  final bool showOpenGoogleMaps;
  final Future<void> Function()? onOpenGoogleMaps;

  const _PlaceSearchSheet({
    required this.title,
    required this.anchor,
    this.showOpenGoogleMaps = false,
    this.onOpenGoogleMaps,
  });

  @override
  State<_PlaceSearchSheet> createState() => _PlaceSearchSheetState();
}

class _PlaceSearchSheetState extends State<_PlaceSearchSheet> {
  final _ctrl = TextEditingController();
  List<PlaceResult> _results = [];
 bool _loading = false;
  Timer? _debounce;

  static const List> _quickSuggestions = [
    {'label': 'Chợ Vĩnh Tuy', 'lat': 10.355, 'lng': 105.175},
    {'label': 'UBND xã Vĩnh Tuy', 'lat': 10.358, 'lng': 105.172},
    {'label': 'Bến phà khu vực Vĩnh Tuy', 'lat': 10.352, 'lng': 105.178},
  ];

  void _onChanged(String q) {
    _debounce?.cancel();
    final trimmed = q.trim();
    if (trimmed.length < 2) {
      setState(() => _results = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () => _search(trimmed));
  }

  Future<void> _search(String q) async {
    if (q.trim().length < 2) return;
    setState(() => _loading = true);
    final query = q.trim().toLowerCase().contains('an giang')
        ? q.trim()
        : '${q.trim()} An Giang';
    final res = await MapService.searchPlaces(query);
    if (mounted) {
      setState(() {
        _results = res;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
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
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
              if (widget.showOpenGoogleMaps && widget.onOpenGoogleMaps != null)
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(context);
                    await widget.onOpenGoogleMaps!();
                  },
                  icon: const Icon(Icons.map, size: 18),
                  label: const Text('Mở GMap'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _ctrl,
            autofocus: true,
            onChanged: _onChanged,
            decoration: InputDecoration(
              hintText: 'Nhập điểm đến (vd: chợ, bệnh viện, xã...)',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => _search(_ctrl.text),
              ),
              border: const OutlineInputBorder(),
            ),
            onSubmitted: _search,
          ),
          const SizedBox(height: 8),
          if (_results.isEmpty && !_loading)
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _quickSuggestions.map((s) {
                  return ActionChip(
                    avatar: const Icon(Icons.place, size: 16),
                    label: Text(s['label'] as String),
                    onPressed: () => Navigator.pop(
                      context,
                      PlaceResult(
                        displayName: '${s['label']}, An Giang',
                        location: LatLng(
                          (s['lat'] as double),
                          (s['lng'] as double),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            )
          else
            SizedBox(
            height: 220,
            child: ListView.builder(
              itemCount: _results.length,
              itemBuilder: (ctx, i) {
                final item = _results[i];
                return ListTile(
                  leading: const Icon(Icons.place),
                  title: Text(item.displayName),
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

class _GuideTab extends StatelessWidget {
  const _GuideTab();

  static const String _qcPhone = '0819914199';

  Future<void> _callQc(BuildContext context) async {
    final uri = Uri.parse('tel:$_qcPhone');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không mở được trình gọi: $_qcPhone')),
      );
    }
  }

  Future<void> _copyQc(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: _qcPhone));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã sao chép $_qcPhone')),
      );
    }
  }

  void _openPreview(BuildContext context, String title, String assetPath) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              Expanded(
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Image.asset(
                    assetPath,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Center(
                      child: Text(
                        'Không tải được ảnh hướng dẫn',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _guideCard(
    BuildContext context, {
    required String title,
    required String assetPath,
  }) {
    return GestureDetector(
      onTap: () => _openPreview(context, title, assetPath),
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Image.asset(
              assetPath,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('Thiếu file ảnh trong assets/')),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                '$title • Chạm để phóng to',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: const Color(0xFFFFF3E0),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.campaign, color: Color(0xFFF57C00), size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Liên hệ QC: $_qcPhone',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Text('Hỗ trợ đặt quảng cáo & hợp tác hiển thị'),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Gọi $_qcPhone',
                  onPressed: () => _callQc(context),
                  icon: const Icon(Icons.call, color: Colors.green),
                ),
                IconButton(
                  tooltip: 'Sao chép số',
                  onPressed: () => _copyQc(context),
                  icon: const Icon(Icons.copy),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _guideCard(
          context,
          title: 'Hướng dẫn khách đặt xe',
          assetPath: 'assets/guide_passenger.png',
        ),
        const SizedBox(height: 12),
        _guideCard(
          context,
          title: 'Hướng dẫn tài xế nhận cuốc',
          assetPath: 'assets/guide_driver.png',
        ),
      ],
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
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: Colors.grey.shade500),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: TextStyle(color: Colors.grey.shade600)),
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
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 24),
        const CircleAvatar(
          radius: 38,
          backgroundColor: Color(0xFFF57C00),
          child: Icon(Icons.person, size: 40, color: Colors.white),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            profile.name,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ),
        Center(
          child: Text(
            profile.isDriver ? 'Vai trò: Tài xế' : 'Vai trò: Khách hàng',
            style: TextStyle(color: Colors.grey.shade700),
          ),
        ),
        const SizedBox(height: 20),
        ListTile(
          leading: const Icon(Icons.phone),
          title: const Text('Số điện thoại'),
          subtitle: Text(profile.phone),
        ),
        ListTile(
          leading: const Icon(Icons.chat),
          title: const Text('Zalo'),
          subtitle: Text(profile.zalo),
        ),
        if (profile.facebook.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.facebook),
            title: const Text('Facebook'),
            subtitle: Text(profile.facebook),
          ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: () async {
            await onLogout();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade600,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          icon: const Icon(Icons.logout),
          label: const Text('ĐĂNG XUẤT'),
        ),
      ],
    );
  }
}
