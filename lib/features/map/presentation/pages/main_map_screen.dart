import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:async';
import 'package:carsharing/features/map/presentation/widgets/car_selection_sheet.dart';
import 'package:carsharing/l10n/app_localizations.dart';

class Car {
  final String id;
  final String name;
  final String category;
  final String price;
  final LatLng position;
  final String licensePlate;
  final double fuel;
  final String distance;
  final String? imageUrl;
  final Map<String, dynamic> data;

  Car({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.position,
    required this.licensePlate,
    required this.fuel,
    required this.distance,
    this.imageUrl,
    required this.data,
  });
}

class MainMapScreen extends StatefulWidget {
  const MainMapScreen({super.key});

  @override
  State<MainMapScreen> createState() => _MainMapScreenState();
}

class _MainMapScreenState extends State<MainMapScreen> {
  MapController mapController = MapController();
  LatLng? userLocation;
  List<Car> cars = [];
  List<Car> filteredCars = [];
  String userName = '';
  String? _activeBookingCarId;
  double userBonuses = 0;
  List<Polygon> standardZones = [];
  List<Polygon> premiumZones = [];
  StreamSubscription<DocumentSnapshot>? _blockStatusSubscription;
  StreamSubscription<QuerySnapshot>? _carStatusSubscription;
  StreamSubscription<QuerySnapshot>? _zonesSubscription;
  StreamSubscription<QuerySnapshot>? _carsSubscription;

  // Фильтры
  String? selectedCategory;
  String? selectedFuelType;
  String? selectedTransmission;
  bool? childSeatRequired;
  double? minFuel;
  double? maxMileage;
  double? maxPrice;
  bool showFilters = false;

  @override
  void initState() {
    super.initState();
    _initializeLocation();
    _loadCarsFromFirestore();
    _loadUserName();
    _loadUserBonuses();
    _loadZonesFromFirestore();
    _listenToBlockStatus();
  }

  void _cancelAllSubscriptions() {
    _blockStatusSubscription?.cancel();
    _carStatusSubscription?.cancel();
    _zonesSubscription?.cancel();
    _carsSubscription?.cancel();
  }

  @override
  void dispose() {
    _cancelAllSubscriptions();
    super.dispose();
  }

  void _listenToBlockStatus() {
    final user = FirebaseAuth.instance.currentUser;
    print('MainMap: Прослушивание блокировки для пользователя: ${user?.uid}');
    if (user != null) {
      _blockStatusSubscription = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots()
          .listen((snapshot) {
        print('MainMap: Snapshot received, exists: ${snapshot.exists}, mounted: $mounted');
        if (snapshot.exists && mounted) {
          final data = snapshot.data();
          final isBlocked = data?['is_blocked'] ?? false;
          final verificationStatus = data?['verification_status'];
          print('MainMap: is_blocked: $isBlocked, verification_status: $verificationStatus');

          if (isBlocked) {
            print('MainMap: Пользователь заблокирован, выполняем выход');
            FirebaseAuth.instance.signOut();
            if (mounted) {
              Navigator.pushReplacementNamed(context, '/login');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(context.tr('map.account_blocked')),
                  backgroundColor: Colors.red,
                ),
              );
            }
          }

          // Check if verification status changed to rejected
          if (verificationStatus == 'rejected' && mounted) {
            print('MainMap: Верификация отклонена, перенаправление на экран отказа');
            final rejectionReason = data?['rejection_reason'] ?? 'Документы не прошли проверку';
            final rejectedDocs = data?['rejected_docs'] as Map<String, dynamic>? ?? {};
            Navigator.pushReplacementNamed(context, '/rejected', arguments: {
              'rejectionReason': rejectionReason,
              'rejectedDocs': rejectedDocs,
            });
          }
        }
      });
    }
  }

  void _applyFilters() {
    setState(() {
      filteredCars = cars.where((car) {
        // Фильтр по категории
        if (selectedCategory != null && car.category != selectedCategory) {
          return false;
        }

        // Фильтр по типу топлива
        if (selectedFuelType != null && car.data['fuel_type'] != selectedFuelType) {
          return false;
        }

        // Фильтр по коробке передач
        if (selectedTransmission != null && car.data['transmission'] != selectedTransmission) {
          return false;
        }

        // Фильтр по детскому креслу
        if (childSeatRequired != null && (car.data['child_seat'] ?? false) != childSeatRequired) {
          return false;
        }

        // Фильтр по минимальному количеству топлива
        if (minFuel != null && car.fuel < minFuel!) {
          return false;
        }

        // Фильтр по максимальному пробегу
        if (maxMileage != null && (car.data['mileage'] ?? 0) > maxMileage!) {
          return false;
        }

        // Фильтр по максимальной цене
        if (maxPrice != null && (car.data['price_rent'] ?? 0) > maxPrice!) {
          return false;
        }

        return true;
      }).toList();
    });
  }

  Future<void> _loadUserName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        setState(() {
          userName = doc.data()?['name'] ?? '';
          userBonuses = (doc.data()?['bonuses'] ?? 0).toDouble();
        });
      }
    }
  }

  Future<void> _loadUserBonuses() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        setState(() {
          userBonuses = (doc.data()?['bonuses'] ?? 0).toDouble();
        });
      }
    }
  }

  void _loadZonesFromFirestore() {
    _zonesSubscription = FirebaseFirestore.instance
        .collection('zones')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      List<Polygon> loadedStandardZones = [];
      List<Polygon> loadedPremiumZones = [];

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final zoneType = data['type'] ?? 'standard';
        final coordinates = data['coordinates'] as List<dynamic>?;

        if (coordinates != null && coordinates.isNotEmpty) {
          final points = coordinates.map((coord) {
            final coordMap = coord as Map<String, dynamic>;
            return LatLng(
              coordMap['latitude'] as double,
              coordMap['longitude'] as double,
            );
          }).toList();

          final polygon = Polygon(
            points: points,
            color: zoneType == 'standard'
                ? Colors.green.withOpacity(0.3)
                : Colors.orange.withOpacity(0.3),
            borderColor: zoneType == 'standard' ? Colors.green : Colors.orange,
            borderStrokeWidth: 2,
          );

          if (zoneType == 'standard') {
            loadedStandardZones.add(polygon);
          } else {
            loadedPremiumZones.add(polygon);
          }
        }
      }

      if (mounted) {
        setState(() {
          standardZones = loadedStandardZones;
          premiumZones = loadedPremiumZones;
        });
      }
    });
  }

  Future<void> _initializeLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    Position position = await Geolocator.getCurrentPosition();
    if (mounted) {
      setState(() {
        userLocation = LatLng(position.latitude, position.longitude);
      });
      mapController.move(userLocation!, 14.0);
    }
  }

  void _loadCarsFromFirestore() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _carsSubscription = FirebaseFirestore.instance
        .collection('cars')
        .snapshots()
        .listen((snapshot) async {
      if (!mounted) return;
      
      // Check for active rental
      final rentedCarsSnapshot = await FirebaseFirestore.instance
          .collection('cars')
          .where('rented_by', isEqualTo: user.uid)
          .where('status', isEqualTo: 'rented')
          .limit(1)
          .get();
      
      String? activeRentalCarId;
      if (rentedCarsSnapshot.docs.isNotEmpty) {
        activeRentalCarId = rentedCarsSnapshot.docs.first.id;
        setState(() {
          _activeBookingCarId = activeRentalCarId;
        });
      } else {
        setState(() {
          _activeBookingCarId = null;
        });
      }
      
      List<Car> loadedCars = [];
      final random = DateTime.now().millisecondsSinceEpoch;

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final status = data['status'] ?? 'available';

        // Filter cars:
        // - If user has active rental, show ONLY the rented car
        // - If user has no active rental, show all available cars
        bool shouldShow = false;
        if (activeRentalCarId != null) {
          // User has active rental - show only the rented car
          if (doc.id == activeRentalCarId) {
            shouldShow = true;
          }
        } else {
          // User has no active rental - show available cars
          if (status == 'available') {
            shouldShow = true;
          }
        }

        if (!shouldShow) continue;

        // Парсим координаты из строки "lat, lng"
        LatLng carPosition;
        if (data['coords'] != null && data['coords'].toString().contains(',')) {
          final coords = data['coords'].toString().split(',');
          carPosition = LatLng(
            double.tryParse(coords[0].trim()) ?? 55.7558,
            double.tryParse(coords[1].trim()) ?? 37.6173,
          );
        } else {
          // Если координат нет, размещаем рандомно рядом с пользователем или в Москве
          final offset = (random + doc.hashCode) % 100 / 10000;
          final baseLat = userLocation?.latitude ?? 55.7558;
          final baseLng = userLocation?.longitude ?? 37.6173;
          carPosition = LatLng(
            baseLat + offset,
            baseLng + offset,
          );
        }

        loadedCars.add(Car(
          id: doc.id,
          name: '${data['brand'] ?? ''} ${data['model'] ?? ''}',
          category: data['car_type'] ?? 'Эконом',
          price: '${data['price_rent'] ?? 12} ₸/мин',
          position: carPosition,
          licensePlate: data['plate_number'] ?? '',
          fuel: (data['fuel'] ?? 100).toDouble(),
          distance: '${((random % 1000) + 100)} м',
          imageUrl: data['image_url'] as String?,
          data: data,
        ));
      }

      if (mounted) {
        setState(() {
          cars = loadedCars;
          filteredCars = loadedCars;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: _buildDrawer(),
      body: Stack(
        children: [
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: userLocation ?? const LatLng(55.7558, 37.6173),
              initialZoom: 14.0,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: Theme.of(context).brightness == Brightness.dark
                    ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png'
                    : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.carsharing',
              ),
              PolygonLayer(
                polygons: [...standardZones, ...premiumZones],
              ),
              MarkerLayer(
                markers: filteredCars.map((car) {
                  return Marker(
                    point: car.position,
                    width: 120,
                    height: 70,
                    child: GestureDetector(
                      onTap: () {
                        mapController.move(car.position, 16.0);
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (context) => CarSelectionSheet(
                            carId: car.id,
                            carData: car.data,
                            isBookedByCurrentUser: car.id == _activeBookingCarId,
                            onBook: () {
                              Navigator.pop(context);
                              Navigator.pushNamed(
                                context,
                                '/booking',
                                arguments: {
                                  'carId': car.id,
                                  'carData': car.data,
                                },
                              );
                            },
                          ),
                        );
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.15),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Text(
                              car.name,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Theme.of(context).colorScheme.primary,
                                  Theme.of(context).colorScheme.primary.withOpacity(0.7),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Image.asset(
                                  'assets/icons/Car.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (userLocation != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: userLocation!,
                      width: 50,
                      height: 50,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Theme.of(context).colorScheme.primary,
                              Theme.of(context).colorScheme.primary.withOpacity(0.7),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: Theme.of(context).colorScheme.primary.withOpacity(0.4),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.person_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),

          SafeArea(
            child: Builder(
              builder: (context) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    _buildMenuButton(context),
                    const SizedBox(width: 12),
                    Expanded(child: _buildSearchField()),
                    const SizedBox(width: 12),
                    _buildFilterButton(),
                  ],
                ),
              ),
            ),
          ),

          // Bonus display below filters
          Positioned(
            top: 110,
            right: 16,
            child: GestureDetector(
              onTap: () {
                Navigator.pushNamed(context, '/bonushistory');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primary,
                      Theme.of(context).colorScheme.primary.withOpacity(0.8),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.star_rounded,
                      color: Colors.amber,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      userBonuses.toStringAsFixed(0),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Zone legend
          Positioned(
            bottom: 20,
            left: 16,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 15,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.green, width: 2),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        context.tr('map.standard_zone'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.orange, width: 2),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        context.tr('map.premium_zone'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.3 : 0.08),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        decoration: InputDecoration(
          hintText: context.tr('map.search_address'),
          hintStyle: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 15,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          suffixIcon: Container(
            margin: const EdgeInsets.all(8),
            child: Icon(
              Icons.mic_rounded,
              color: Theme.of(context).colorScheme.primary,
              size: 20,
            ),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      backgroundColor: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          // Modern header with gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.primary.withOpacity(0.7),
                ],
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 50, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 65,
                      height: 65,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.15),
                            blurRadius: 15,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          Icons.person_rounded,
                          size: 32,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            userName.isNotEmpty ? userName : context.tr('map.user'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.star_rounded,
                                  color: Colors.amber,
                                  size: 16,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${userBonuses.toInt()} ${context.tr('map.bonuses_count')}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Qent',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
          
          // Menu items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                _buildMenuItem(
                  icon: Icons.history_rounded,
                  title: context.tr('menu.booking_history'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/booking-history');
                  },
                ),
                _buildMenuItem(
                  icon: Icons.newspaper_rounded,
                  title: context.tr('menu.news'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/news');
                  },
                ),
                _buildMenuItem(
                  icon: Icons.settings_rounded,
                  title: context.tr('menu.settings'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/settings');
                  },
                ),
                _buildMenuItem(
                  icon: Icons.support_agent_rounded,
                  title: context.tr('menu.support'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/support');
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Divider(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                _buildMenuItem(
                  icon: Icons.info_outline_rounded,
                  title: context.tr('menu.about'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/about');
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Divider(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                _buildMenuItem(
                  icon: Icons.logout_rounded,
                  title: context.tr('menu.logout'),
                  color: Colors.red,
                  onTap: () async {
                    _cancelAllSubscriptions();
                    await FirebaseAuth.instance.signOut();
                    if (mounted) {
                      Navigator.pushReplacementNamed(context, '/login');
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    Color? color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (color ?? Theme.of(context).colorScheme.primary).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: color ?? Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: color ?? Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuButton(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Scaffold.of(context).openDrawer();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.3 : 0.08),
                blurRadius: 15,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            Icons.menu_rounded,
            color: Theme.of(context).colorScheme.onSurface,
            size: 24,
          ),
        ),
      ),
    );
  }
  Widget _buildFilterButton() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _showFilterDialog,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.3 : 0.08),
                blurRadius: 15,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            Icons.tune_rounded,
            color: Theme.of(context).colorScheme.onSurface,
            size: 24,
          ),
        ),
      ),
    );
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (context) => _FilterDialog(
        initialCategory: selectedCategory,
        initialFuelType: selectedFuelType,
        initialTransmission: selectedTransmission,
        initialChildSeat: childSeatRequired,
        initialMinFuel: minFuel,
        initialMaxMileage: maxMileage,
        initialMaxPrice: maxPrice,
        onApply: (category, fuelType, transmission, childSeat, fuel, mileage, price) {
          setState(() {
            selectedCategory = category;
            selectedFuelType = fuelType;
            selectedTransmission = transmission;
            childSeatRequired = childSeat;
            minFuel = fuel;
            maxMileage = mileage;
            maxPrice = price;
          });
          _applyFilters();
        },
        onReset: () {
          setState(() {
            selectedCategory = null;
            selectedFuelType = null;
            selectedTransmission = null;
            childSeatRequired = null;
            minFuel = null;
            maxMileage = null;
            maxPrice = null;
            filteredCars = cars;
          });
        },
      ),
    );
  }
}

class _FilterDialog extends StatefulWidget {
  final String? initialCategory;
  final String? initialFuelType;
  final String? initialTransmission;
  final bool? initialChildSeat;
  final double? initialMinFuel;
  final double? initialMaxMileage;
  final double? initialMaxPrice;
  final Function(String?, String?, String?, bool?, double?, double?, double?) onApply;
  final VoidCallback onReset;

  const _FilterDialog({
    required this.initialCategory,
    required this.initialFuelType,
    required this.initialTransmission,
    required this.initialChildSeat,
    required this.initialMinFuel,
    required this.initialMaxMileage,
    required this.initialMaxPrice,
    required this.onApply,
    required this.onReset,
  });

  @override
  State<_FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends State<_FilterDialog> with SingleTickerProviderStateMixin {
  String? selectedCategory;
  String? selectedFuelType;
  String? selectedTransmission;
  bool? childSeatRequired;
  double? minFuel;
  double? maxMileage;
  double? maxPrice;

  final List<String> fuelTypes = ['Бензин', 'Дизель', 'Электро', 'Гибрид'];
  final List<String> transmissions = ['Автомат', 'Механика', 'Робот'];
  
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    selectedCategory = widget.initialCategory;
    selectedFuelType = widget.initialFuelType;
    selectedTransmission = widget.initialTransmission;
    childSeatRequired = widget.initialChildSeat;
    minFuel = widget.initialMinFuel;
    maxMileage = widget.initialMaxMileage;
    maxPrice = widget.initialMaxPrice;
    
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          width: double.infinity,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.4 : 0.15),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Theme.of(context).colorScheme.primary,
                      Theme.of(context).colorScheme.primary.withOpacity(0.7),
                    ],
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(28),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.tune_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('map.filters'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            context.tr('map.configure_search'),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              
              // Content
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFilterSection(
                        title: context.tr('map.category'),
                        icon: Icons.category_rounded,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildModernChip(context.tr('map.all'), selectedCategory == null, () {
                              setState(() => selectedCategory = null);
                              _applyFilters();
                            }),
                            _buildModernChip(context.tr('map.economy'), selectedCategory == "Эконом", () {
                              setState(() => selectedCategory = "Эконом");
                              _applyFilters();
                            }),
                            _buildModernChip(context.tr('map.comfort'), selectedCategory == "Комфорт", () {
                              setState(() => selectedCategory = "Комфорт");
                              _applyFilters();
                            }),
                            _buildModernChip(context.tr('map.business'), selectedCategory == "Бизнес", () {
                              setState(() => selectedCategory = "Бизнес");
                              _applyFilters();
                            }),
                          ],
                        ),
                      ),
                      
                      _buildFilterSection(
                        title: context.tr('map.fuel_type'),
                        icon: Icons.local_gas_station_rounded,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildModernChip(context.tr('map.all'), selectedFuelType == null, () {
                              setState(() => selectedFuelType = null);
                              _applyFilters();
                            }),
                            ...fuelTypes.map((type) => _buildModernChip(
                              type,
                              selectedFuelType == type,
                              () {
                                setState(() => selectedFuelType = type);
                                _applyFilters();
                              },
                            )),
                          ],
                        ),
                      ),
                      
                      _buildFilterSection(
                        title: context.tr('map.transmission'),
                        icon: Icons.settings_suggest_rounded,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildModernChip(context.tr('map.all'), selectedTransmission == null, () {
                              setState(() => selectedTransmission = null);
                              _applyFilters();
                            }),
                            ...transmissions.map((trans) => _buildModernChip(
                              trans,
                              selectedTransmission == trans,
                              () {
                                setState(() => selectedTransmission = trans);
                                _applyFilters();
                              },
                            )),
                          ],
                        ),
                      ),
                      
                      // Детское кресло
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.child_care_rounded,
                                color: Theme.of(context).colorScheme.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                context.tr('map.child_seat'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                            Switch(
                              value: childSeatRequired ?? false,
                              onChanged: (value) {
                                setState(() => childSeatRequired = value ? true : null);
                                _applyFilters();
                              },
                              activeColor: Theme.of(context).colorScheme.primary,
                            ),
                          ],
                        ),
                      ),
                      
                      // Слайдеры
                      _buildSliderSection(
                        title: context.tr('map.min_fuel'),
                        icon: Icons.battery_charging_full_rounded,
                        value: minFuel ?? 0,
                        min: 0,
                        max: 100,
                        label: "${minFuel?.toInt() ?? 0}%",
                        onChanged: (value) {
                          setState(() => minFuel = value);
                          _applyFilters();
                        },
                      ),
                      
                      _buildSliderSection(
                        title: context.tr('map.max_mileage'),
                        icon: Icons.speed_rounded,
                        value: maxMileage ?? 100000,
                        min: 0,
                        max: 100000,
                        label: "${maxMileage?.toInt() ?? 100000} км",
                        onChanged: (value) {
                          setState(() => maxMileage = value);
                          _applyFilters();
                        },
                      ),
                      
                      _buildSliderSection(
                        title: context.tr('map.max_price'),
                        icon: Icons.payments_rounded,
                        value: maxPrice ?? 50,
                        min: 0,
                        max: 50,
                        label: "${maxPrice?.toInt() ?? 50} ₸/мин",
                        onChanged: (value) {
                          setState(() => maxPrice = value);
                          _applyFilters();
                        },
                      ),
                    ],
                  ),
                ),
              ),
              
              // Buttons
              Container(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          widget.onReset();
                          Navigator.pop(context);
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                        ),
                        child: Text(
                          context.tr('map.reset'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          context.tr('map.apply'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  void _applyFilters() {
    widget.onApply(
      selectedCategory,
      selectedFuelType,
      selectedTransmission,
      childSeatRequired,
      minFuel,
      maxMileage,
      maxPrice,
    );
  }
  
  Widget _buildFilterSection({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: Theme.of(context).colorScheme.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
  
  Widget _buildModernChip(String label, bool isSelected, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outlineVariant,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurface,
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
  
  Widget _buildSliderSection({
    required String title,
    required IconData icon,
    required double value,
    required double min,
    required double max,
    required String label,
    required ValueChanged<double> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: Theme.of(context).colorScheme.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: Theme.of(context).colorScheme.primary,
              inactiveTrackColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              thumbColor: Theme.of(context).colorScheme.primary,
              overlayColor: Theme.of(context).colorScheme.primary.withOpacity(0.1),
              trackHeight: 6,
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: 10,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
