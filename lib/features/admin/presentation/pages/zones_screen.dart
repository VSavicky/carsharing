import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

class ZonesScreen extends StatefulWidget {
  const ZonesScreen({super.key});

  @override
  State<ZonesScreen> createState() => _ZonesScreenState();
}

class _ZonesScreenState extends State<ZonesScreen> {
  final MapController mapController = MapController();
  List<LatLng> currentZonePoints = [];
  bool isDrawing = false;
  String currentZoneType = 'standard';
  LatLng? userLocation;
  bool _isLoadingLocation = true;

  @override
  void initState() {
    super.initState();
    _initializeLocation();
  }

  Future<void> _initializeLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() => _isLoadingLocation = false);
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) setState(() => _isLoadingLocation = false);
        return;
      }
    }

    try {
      Position position = await Geolocator.getCurrentPosition();
      final location = LatLng(position.latitude, position.longitude);
      if (mounted) {
        setState(() {
          userLocation = location;
          _isLoadingLocation = false;
        });
        mapController.move(location, 14.0);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingLocation = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: const Text("Зоны посадки и высадки"),
        backgroundColor: Theme.of(context).colorScheme.surface,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.primary),
        elevation: 0,
        actions: [
          if (isDrawing)
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () {
                setState(() {
                  isDrawing = false;
                  currentZonePoints = [];
                });
              },
            ),
          if (isDrawing)
            IconButton(
              icon: const Icon(Icons.check),
              onPressed: _saveZone,
            ),
          if (!isDrawing)
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: () {
                setState(() {
                  isDrawing = true;
                  currentZonePoints = [];
                });
                _showZoneTypeDialog();
              },
            ),
        ],
      ),
      body: _isLoadingLocation
          ? const Center(child: CircularProgressIndicator())
          : Stack(
        children: [
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: userLocation ?? const LatLng(55.7558, 37.6173),
              initialZoom: 12.0,
              onTap: isDrawing ? _onMapTap : null,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.carsharing',
              ),
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance.collection('zones').snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox();

                  final zones = snapshot.data!.docs;
                  print('Загружено зон: ${zones.length}');
                  List<Polygon> polygons = [];

                  for (var doc in zones) {
                    final data = doc.data() as Map<String, dynamic>?;
                    if (data == null) continue;

                    final zoneType = data['type'] as String? ?? 'standard';
                    final coordinates = data['coordinates'] as List<dynamic>?;

                    print('Зона: $zoneType, координат: ${coordinates?.length}');

                    if (coordinates != null && coordinates.isNotEmpty) {
                      final points = coordinates.map((coord) {
                        final coordMap = coord as Map<String, dynamic>;
                        return LatLng(
                          coordMap['latitude'] as double,
                          coordMap['longitude'] as double,
                        );
                      }).toList();

                      print('Точек в полигоне: ${points.length}');

                      polygons.add(Polygon(
                        points: points,
                        color: zoneType == 'standard'
                            ? Colors.green.withOpacity(0.3)
                            : Colors.orange.withOpacity(0.3),
                        borderColor: zoneType == 'standard' ? Colors.green : Colors.orange,
                        borderStrokeWidth: 2,
                      ));
                    }
                  }

                  print('Полигонов для отображения: ${polygons.length}');
                  return PolygonLayer(polygons: polygons);
                },
              ),
              if (currentZonePoints.isNotEmpty)
                PolygonLayer(
                  polygons: [
                    Polygon(
                      points: currentZonePoints,
                      color: currentZoneType == 'standard'
                          ? Colors.green.withOpacity(0.5)
                          : Colors.orange.withOpacity(0.5),
                      borderColor: currentZoneType == 'standard' ? Colors.green : Colors.orange,
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
              if (currentZonePoints.isNotEmpty)
                MarkerLayer(
                  markers: currentZonePoints.map((point) {
                    return Marker(
                      point: point,
                      width: 10,
                      height: 10,
                      child: Container(
                        decoration: BoxDecoration(
                          color: currentZoneType == 'standard' ? Colors.green : Colors.orange,
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
          if (isDrawing)
            Positioned(
              bottom: 20,
              left: 20,
              right: 20,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "Рисование зоны",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Нажмите на карту чтобы добавить точки. Минимум 3 точки для создания полигона.",
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Точек: ${currentZonePoints.length}",
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showZoneTypeDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Тип зоны"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.3),
                  border: Border.all(color: Colors.green),
                  shape: BoxShape.circle,
                ),
              ),
              title: const Text("Стандартная зона"),
              subtitle: const Text("Обычная зона посадки-высадки", style: TextStyle(fontSize: 12)),
              onTap: () {
                setState(() => currentZoneType = 'standard');
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.3),
                  border: Border.all(color: Colors.orange),
                  shape: BoxShape.circle,
                ),
              ),
              title: const Text("Премиум зона"),
              subtitle: const Text("Зона с повышенной оплатой", style: TextStyle(fontSize: 12)),
              onTap: () {
                setState(() => currentZoneType = 'premium');
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _onMapTap(TapPosition tapPosition, LatLng point) {
    setState(() {
      currentZonePoints.add(point);
    });
  }

  Future<void> _saveZone() async {
    if (currentZonePoints.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Нужно минимум 3 точки для создания зоны")),
      );
      return;
    }

    try {
      final coordinates = currentZonePoints.map((point) => {
        'latitude': point.latitude,
        'longitude': point.longitude,
      }).toList();

      await FirebaseFirestore.instance.collection('zones').add({
        'type': currentZoneType,
        'coordinates': coordinates,
        'createdAt': FieldValue.serverTimestamp(),
      });

      setState(() {
        isDrawing = false;
        currentZonePoints = [];
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Зона сохранена")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Ошибка сохранения: $e")),
        );
      }
    }
  }
}
