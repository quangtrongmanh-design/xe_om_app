import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:latlong2/latlong.dart';
import 'utils/contact_helper.dart';
import 'widgets/contact_action_row.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MobileAds.instance.initialize();
  runApp(const XeOmApp());
}

class XeOmApp extends StatelessWidget {
  const XeOmApp({super.key});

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
      home: const XeOmMainScreen(),
    );
  }
}

class XeOmMainScreen extends StatefulWidget {
  const XeOmMainScreen({super.key});

  @override
  State<XeOmMainScreen> createState() => _XeOmMainScreenState();
}

class _XeOmMainScreenState extends State<XeOmMainScreen> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const _HomeBookingTab(),
      const _CenterInfoTab(
        title: 'Chuyến đi',
        subtitle: 'Danh sách chuyến đi đã đặt và lịch sử di chuyển của bạn.',
        icon: Icons.history,
      ),
      const _CenterInfoTab(
        title: 'Thông báo',
        subtitle: 'Cập nhật chuyến xe, khuyến mãi và thông tin từ hệ thống.',
        icon: Icons.notifications_active_outlined,
      ),
      const _CenterInfoTab(
        title: 'Tài khoản',
        subtitle: 'Thông tin cá nhân, giấy tờ xe và cài đặt liên hệ.',
        icon: Icons.person_outline,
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
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Trang chủ',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.access_time),
            activeIcon: Icon(Icons.access_time_filled),
            label: 'Chuyến đi',
          ),
          BottomNavigationBarItem(
            icon: Badge(
              label: Text('1'),
              child: Icon(Icons.notifications_outlined),
            ),
            activeIcon: Badge(
              label: Text('1'),
              child: Icon(Icons.notifications),
            ),
            label: 'Thông báo',
          ),
          BottomNavigationBarItem(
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
  const _HomeBookingTab();

  @override
  State<_HomeBookingTab> createState() => _HomeBookingTabState();
}

class _HomeBookingTabState extends State<_HomeBookingTab> {
  final MapController _mapController = MapController();
  LatLng _currentLatLng = const LatLng(10.3816, 105.4356);
  LatLng _driverLatLng = const LatLng(10.3832, 105.4375);

  String _pickupText = 'Vị trí hiện tại';
  String _dropoffText = '';
  String _vehicleType = 'Xe máy';
  String _vehicleSub = 'Nhanh chóng, tiết kiệm';
  String _estimatedPrice = '15.000đ';

  // Thông tin mẫu để test nhanh cụm nút liên hệ
  final String _samplePhone = '0819914199';
  final String _sampleZalo = '0819914199';
  final String _sampleFacebook = 'zalo.me';

  // AdMob Banner Test ID chính thức của Google - đổi sang ID thật khi lên store
  static const String _testBannerAdUnitId =
      'ca-app-pub-3940256099942544/6300978111';

  BannerAd? _bannerAd;
  bool _isBannerLoaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _locateUser();
        _loadBannerAd();
      }
    });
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
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;

      final userPoint = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _currentLatLng = userPoint;
        _driverLatLng = LatLng(pos.latitude + 0.0014, pos.longitude + 0.0016);
      });
      _mapController.move(userPoint, 15.8);
    } catch (_) {}
  }

  Future<void> _editLocation({required bool isPickup}) async {
    final controller = TextEditingController(
      text: isPickup ? _pickupText : _dropoffText,
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isPickup ? 'Chọn điểm đón' : 'Chọn điểm đến'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: isPickup ? 'Nhập điểm đón...' : 'Bạn muốn đi đâu?',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Xong'),
          ),
        ],
      ),
    );

    if (result != null && mounted) {
      setState(() {
        if (isPickup) {
          _pickupText = result.isEmpty ? 'Vị trí hiện tại' : result;
        } else {
          _dropoffText = result;
          _estimatedPrice = result.isEmpty ? '15.000đ' : '25.000đ';
        }
      });
    }
  }

  void _selectVehicle() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.two_wheeler, color: Color(0xFFF57C00)),
              title: const Text('Xe máy'),
              subtitle: const Text('Nhanh chóng, tiết kiệm • Từ 15.000đ'),
              onTap: () => Navigator.pop(ctx, 'Xe máy'),
            ),
            ListTile(
              leading: const Icon(Icons.electric_moped, color: Color(0xFFF57C00)),
              title: const Text('Xe ôm nhanh / giao đồ'),
              subtitle: const Text('Tiện lợi, linh hoạt • Từ 20.000đ'),
              onTap: () => Navigator.pop(ctx, 'Xe ôm nhanh'),
            ),
          ],
        ),
      ),
    );

    if (chosen != null && mounted) {
      setState(() {
        _vehicleType = chosen;
        _vehicleSub = chosen == 'Xe máy'
            ? 'Nhanh chóng, tiết kiệm'
            : 'Tiện lợi, linh hoạt';
        _estimatedPrice = chosen == 'Xe máy' ? '15.000đ' : '20.000đ';
      });
    }
  }

  void _showBookingSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Xác nhận đặt xe (0đ hoa hồng)',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text('Đón: $_pickupText'),
            Text(
              'Đến: ${_dropoffText.isEmpty ? "Chưa nhập điểm đến" : _dropoffText}',
            ),
            Text('Loại xe: $_vehicleType • Giá dự kiến: $_estimatedPrice'),
            const SizedBox(height: 14),
            ContactActionRow(
              phone: _samplePhone,
              zalo: _sampleZalo,
              facebook: _sampleFacebook,
            ),
          ],
        ),
      ),
    );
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Builder(
                    builder: (ctx) => IconButton(
                      onPressed: () {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Menu Xe Ôm - Không hoa hồng'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.menu, color: Colors.white, size: 28),
                    ),
                  ),
                  const Text(
                    'Xe Ôm',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: Colors.white.withValues(alpha: 0.25),
                    child: const Icon(
                      Icons.person,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Phần bản đồ + thẻ đặt xe nổi phía dưới
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _currentLatLng,
                    initialZoom: 15.8,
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
                          point: _currentLatLng,
                          width: 140,
                          height: 76,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1565C0),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'Vị trí hiện tại',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1E88E5),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.blue.withValues(alpha: 0.35),
                                      blurRadius: 10,
                                      spreadRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Marker(
                          point: _driverLatLng,
                          width: 46,
                          height: 54,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF57C00),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black26,
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.two_wheeler,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Nút định vị tròn góc trên trái bản đồ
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

              // Khối thẻ đặt xe nổi ở nửa dưới
              Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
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
                            // Điểm đón
                            InkWell(
                              onTap: () => _editLocation(isPickup: true),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on,
                                      color: Colors.green,
                                      size: 28,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right,
                                      color: Colors.grey.shade600,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Divider(height: 14),

                            // Điểm đến
                            InkWell(
                              onTap: () => _editLocation(isPickup: false),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Điểm đến',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          Text(
                                            _dropoffText.isEmpty
                                                ? 'Bạn muốn đi đâu?'
                                                : _dropoffText,
                                            style: TextStyle(
                                              fontSize: 18,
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
                                    Icon(
                                      Icons.chevron_right,
                                      color: Colors.grey.shade600,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Ô chọn loại xe
                            InkWell(
                              onTap: _selectVehicle,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF3E0),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF57C00),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.two_wheeler,
                                        color: Colors.white,
                                        size: 26,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _vehicleType,
                                            style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            _vehicleSub,
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: Colors.grey.shade700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.keyboard_arrow_down,
                                      size: 26,
                                      color: Colors.black87,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Giá dự kiến
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.monetization_on,
                                      color: Colors.amber.shade700,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'Giá dự kiến',
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                                RichText(
                                  text: TextSpan(
                                    style: DefaultTextStyle.of(context).style,
                                    children: [
                                      const TextSpan(
                                        text: 'Từ ',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      TextSpan(
                                        text: _estimatedPrice,
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFFF5722),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Nút ĐẶT XE NGAY
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: ElevatedButton.icon(
                                onPressed: _showBookingSheet,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFF7A00),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 2,
                                ),
                                icon: const Icon(
                                  Icons.two_wheeler,
                                  size: 28,
                                ),
                                label: const Text(
                                  'ĐẶT XE NGAY',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Dải liên hệ nhanh (bấm vào gọi điện luôn)
                      InkWell(
                        onTap: () =>
                            ContactHelper.callPhone(context, _samplePhone),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.phone_in_talk,
                                color: Color(0xFFFF7A00),
                                size: 20,
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'Liên hệ QC: ',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                              Text(
                                _samplePhone,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFE65100),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Banner quảng cáo AdMob (chỉ hiện khi load thành công)
                      if (_isBannerLoaded && _bannerAd != null)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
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
