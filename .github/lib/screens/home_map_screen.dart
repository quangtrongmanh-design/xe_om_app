import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:latlong2/latlong.dart';
import '../models/driver_item.dart';
import '../services/ad_helper.dart';
import '../services/call_service.dart';
import '../services/location_service.dart';
import 'auth_register_screen.dart';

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
        onAdFailedToLoad: (ad, err) {
          ad.dispose();
        },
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
            Text('Xe: ${driver.vehicleDesc} • Cách bạn ~${driver.distanceKm.toStringAsFixed(1)} km'),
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
        title: Text(isDriver ? 'Tài xế (${widget.userPhone})' : 'Khách (${widget.userPhone})'),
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
                    onTap: (_, point) {
                      setState(() => _destinationPos = point);
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.vip.xeom',
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _currentPos,
                          width: 44,
                          height: 44,
                          child: const Icon(Icons.person_pin_circle, color: Colors.blue, size: 38),
                        ),
                        if (_destinationPos != null)
                          Marker(
                            point: _destinationPos!,
                            width: 44,
                            height: 44,
                            child: const Icon(Icons.flag, color: Colors.orange, size: 34),
                          ),
                        ..._nearbyDrivers.map(
                          (d) => Marker(
                            point: LatLng(d.lat, d.lng),
                            width: 46,
                            height: 46,
                            child: GestureDetector(
                              onTap: () => _showDriverSheet(d),
                              child: const Icon(Icons.two_wheeler, color: Colors.red, size: 36),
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
