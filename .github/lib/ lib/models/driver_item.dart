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
