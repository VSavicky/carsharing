import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:carsharing/l10n/app_localizations.dart';

class TripNavigatorScreen extends StatefulWidget {
  final Map<String, dynamic> carData;
  final String carId;
  final double pricePerMinute;
  final bool hasInsurance;
  final double insuranceCostPerMinute;
  final bool useBonuses;

  const TripNavigatorScreen({
    super.key,
    required this.carData,
    required this.carId,
    required this.pricePerMinute,
    required this.hasInsurance,
    required this.insuranceCostPerMinute,
    this.useBonuses = false,
  });

  @override
  State<TripNavigatorScreen> createState() => _TripNavigatorScreenState();
}

class _TripNavigatorScreenState extends State<TripNavigatorScreen> {
  int _elapsedSeconds = 0;
  Timer? _timer;
  Timer? _searchDebounce;
  double _totalCost = 0;
  double _bonuses = 0;
  double _finesAmount = 0;
  MapController mapController = MapController();
  LatLng? carLocation;
  LatLng? destinationLocation;
  final TextEditingController _destinationController = TextEditingController();
  List<LatLng> routePoints = [];
  bool _isDriving = false;
  Timer? _driveTimer;
  int _currentRouteIndex = 0;
  List<Map<String, dynamic>> _addressSuggestions = [];
  bool _isSearching = false;
  double _currentMileage = 0;
  double _currentFuel = 100;
  double _distanceTraveled = 0;
  bool _hasGeneratedFine = false;
  List<Map<String, dynamic>> _zones = [];

  @override
  void initState() {
    print('[TripNavigator] initState START');
    super.initState();
    print('[TripNavigator] super.initState() done');
    _loadCarLocation();
    print('[TripNavigator] _loadCarLocation() done');
    _loadUserBonuses();
    print('[TripNavigator] _loadUserBonuses() done');
    _loadZones();
    print('[TripNavigator] _loadZones() done');
    _calculateElapsedTime();
    print('[TripNavigator] _calculateElapsedTime() done');
    _startTimer();
    print('[TripNavigator] _startTimer() done');
    print('[TripNavigator] initState END');
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchDebounce?.cancel();
    _driveTimer?.cancel();
    _destinationController.dispose();
    super.dispose();
  }

  Future<void> _calculateElapsedTime() async {
    try {
      final carDoc = await FirebaseFirestore.instance.collection('cars').doc(widget.carId).get();
      if (carDoc.exists) {
        final carData = carDoc.data();
        final rentalStart = carData?['rental_start'];
        if (rentalStart != null && rentalStart is Timestamp) {
          final now = DateTime.now();
          final startTime = rentalStart.toDate();
          final elapsed = now.difference(startTime);
          setState(() {
            _elapsedSeconds = elapsed.inSeconds;
          });
          _calculateCurrentCost();
        }
      }
    } catch (e) {
      print('Error calculating elapsed time: $e');
    }
  }

  Future<void> _loadZones() async {
    print('[TripNavigator] _loadZones START');
    try {
      final snapshot = await FirebaseFirestore.instance.collection('zones').get();
      print('[TripNavigator] _loadZones snapshot received: ${snapshot.docs.length} zones');
      if (snapshot.docs.isNotEmpty && mounted) {
        setState(() {
          _zones = snapshot.docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return {
              'id': doc.id,
              'type': data['type'] as String? ?? 'standard',
              'coordinates': data['coordinates'] as List<dynamic>? ?? [],
            };
          }).toList();
        });
        print('[TripNavigator] _loadZones setState done');
      }
    } catch (e) {
      print('[TripNavigator] _loadZones ERROR: $e');
    }
    print('[TripNavigator] _loadZones END');
  }

  bool _isPointInPolygon(LatLng point, List<dynamic> coordinates) {
    if (coordinates.isEmpty) return false;

    int intersectCount = 0;
    for (int i = 0; i < coordinates.length; i++) {
      final coord1 = coordinates[i] as Map<String, dynamic>;
      final coord2 = coordinates[(i + 1) % coordinates.length] as Map<String, dynamic>;

      final lat1 = coord1['latitude'] as double;
      final lon1 = coord1['longitude'] as double;
      final lat2 = coord2['latitude'] as double;
      final lon2 = coord2['longitude'] as double;

      if (((lat1 > point.latitude) != (lat2 > point.latitude)) &&
          (point.longitude < (lon2 - lon1) * (point.latitude - lat1) / (lat2 - lat1) + lon1)) {
        intersectCount++;
      }
    }
    return intersectCount % 2 == 1;
  }

  Map<String, dynamic>? _getZoneForPoint(LatLng point) {
    for (var zone in _zones) {
      final coordinates = zone['coordinates'] as List<dynamic>;
      if (_isPointInPolygon(point, coordinates)) {
        return zone;
      }
    }
    return null;
  }

  void _showProblemDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 32),
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('problem.report_problem'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              Material(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: () {
                    Navigator.pop(dialogContext);
                    _showBreakdownForm();
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.orange, Colors.orange.shade300],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.build_rounded, color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(context.tr('problem.car_broke_down'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                        ),
                        Icon(Icons.arrow_forward_ios_rounded, color: Colors.orange.shade700, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: () {
                    Navigator.pop(dialogContext);
                    _showAccidentForm();
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Colors.red, Colors.redAccent],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.car_crash_rounded, color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(context.tr('problem.accident'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                        ),
                        const Icon(Icons.arrow_forward_ios_rounded, color: Colors.red, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(context.tr('cancel'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAccidentForm() {
    final ImagePicker picker = ImagePicker();
    List<String> photoPaths = [];
    bool isAtFault = false;
    bool photoFront = false;
    bool photoBack = false;
    bool photoLeft = false;
    bool photoRight = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Container(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Colors.red, Colors.redAccent]),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.car_crash_rounded, color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(context.tr('problem.accident'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    context.tr('problem.car_photos'),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildPhotoOption(
                    context.tr('problem.front_photo'),
                    photoFront,
                    () async {
                      final XFile? image = await picker.pickImage(source: ImageSource.camera);
                      if (image != null) {
                        setDialogState(() {
                          photoFront = true;
                          photoPaths.add(image.path);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  _buildPhotoOption(
                    context.tr('problem.back_photo'),
                    photoBack,
                    () async {
                      final XFile? image = await picker.pickImage(source: ImageSource.camera);
                      if (image != null) {
                        setDialogState(() {
                          photoBack = true;
                          photoPaths.add(image.path);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  _buildPhotoOption(
                    context.tr('problem.left_photo'),
                    photoLeft,
                    () async {
                      final XFile? image = await picker.pickImage(source: ImageSource.camera);
                      if (image != null) {
                        setDialogState(() {
                          photoLeft = true;
                          photoPaths.add(image.path);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  _buildPhotoOption(
                    context.tr('problem.right_photo'),
                    photoRight,
                    () async {
                      final XFile? image = await picker.pickImage(source: ImageSource.camera);
                      if (image != null) {
                        setDialogState(() {
                          photoRight = true;
                          photoPaths.add(image.path);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(
                    context.tr('problem.who_at_fault'),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        RadioListTile<bool>(
                          title: Text(context.tr('problem.my_fault')),
                          value: true,
                          groupValue: isAtFault,
                          onChanged: (value) {
                            setDialogState(() {
                              isAtFault = value ?? false;
                            });
                          },
                          activeColor: Colors.red,
                        ),
                        RadioListTile<bool>(
                          title: Text(context.tr('problem.not_my_fault')),
                          value: false,
                          groupValue: isAtFault,
                          onChanged: (value) {
                            setDialogState(() {
                              isAtFault = value ?? false;
                            });
                          },
                          activeColor: Colors.red,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text("Отмена", style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Material(
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: () {
                              if (!photoFront || !photoBack || !photoLeft || !photoRight) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(context.tr('problem.all_photos_required')), backgroundColor: Colors.red),
                                );
                                return;
                              }
                              Navigator.pop(dialogContext);
                              _reportAccident(isAtFault, widget.hasInsurance);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(colors: [Colors.red, Colors.redAccent]),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Center(
                                child: Text("Завершить", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoOption(String label, bool isTaken, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isTaken ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isTaken ? Colors.green.withOpacity(0.1) : Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isTaken ? Colors.green.withOpacity(0.3) : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: isTaken
                      ? const LinearGradient(colors: [Colors.green, Colors.greenAccent])
                      : LinearGradient(
                          colors: [
                            Theme.of(context).colorScheme.primary,
                            Theme.of(context).colorScheme.primary.withOpacity(0.7),
                          ],
                        ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isTaken ? Icons.check_rounded : Icons.camera_alt_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isTaken ? Colors.green : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              if (isTaken)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    context.tr('problem.done'),
                    style: const TextStyle(color: Colors.green, fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBreakdownForm() {
    final descriptionController = TextEditingController();
    bool needsTowing = false;
    bool engineProblem = false;
    bool tireProblem = false;
    bool electricalProblem = false;
    bool otherProblem = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Container(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.orange, Colors.orange.shade300],
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.build_rounded, color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(context.tr('problem.describe_breakdown'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    context.tr('problem.problem_type'),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        CheckboxListTile(
                          title: Text(context.tr('problem.engine_problem')),
                          value: engineProblem,
                          onChanged: (value) {
                            setDialogState(() {
                              engineProblem = value ?? false;
                            });
                          },
                          controlAffinity: ListTileControlAffinity.leading,
                          dense: true,
                          activeColor: Colors.orange,
                        ),
                        CheckboxListTile(
                          title: Text(context.tr('problem.wheel_problem')),
                          value: tireProblem,
                          onChanged: (value) {
                            setDialogState(() {
                              tireProblem = value ?? false;
                            });
                          },
                          controlAffinity: ListTileControlAffinity.leading,
                          dense: true,
                          activeColor: Colors.orange,
                        ),
                        CheckboxListTile(
                          title: Text(context.tr('problem.electrical_problem')),
                          value: electricalProblem,
                          onChanged: (value) {
                            setDialogState(() {
                              electricalProblem = value ?? false;
                            });
                          },
                          controlAffinity: ListTileControlAffinity.leading,
                          dense: true,
                          activeColor: Colors.orange,
                        ),
                        CheckboxListTile(
                          title: const Text("Другая проблема"),
                          value: otherProblem,
                          onChanged: (value) {
                            setDialogState(() {
                              otherProblem = value ?? false;
                            });
                          },
                          controlAffinity: ListTileControlAffinity.leading,
                          dense: true,
                          activeColor: Colors.orange,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Нужна эвакуация?",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Radio<bool>(
                          value: true,
                          groupValue: needsTowing,
                          onChanged: (value) {
                            setDialogState(() {
                              needsTowing = value ?? false;
                            });
                          },
                          activeColor: Colors.orange,
                        ),
                        const Text("Да"),
                        const SizedBox(width: 20),
                        Radio<bool>(
                          value: false,
                          groupValue: needsTowing,
                          onChanged: (value) {
                            setDialogState(() {
                              needsTowing = value ?? false;
                            });
                          },
                          activeColor: Colors.orange,
                        ),
                        const Text("Нет"),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Дополнительное описание:",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TextField(
                      controller: descriptionController,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: "Опишите детали проблемы...",
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.all(16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text("Отмена", style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Material(
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: () {
                              Navigator.pop(dialogContext);

                              List<String> problems = [];
                              if (engineProblem) problems.add("Проблема с двигателем");
                              if (tireProblem) problems.add("Проблема с шинами");
                              if (electricalProblem) problems.add("Электрическая проблема");
                              if (otherProblem) problems.add("Другая проблема");

                              String fullDescription = "Типы проблем: ${problems.join(', ')}\n";
                              fullDescription += "Нужна эвакуация: ${needsTowing ? 'Да' : 'Нет'}\n";
                              fullDescription += "Описание: ${descriptionController.text}";

                              _reportBreakdownAndEndTrip(fullDescription);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Colors.orange, Colors.orange.shade300],
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Center(
                                child: Text("Завершить", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
          ),
        ),
      ),
    );
  }

  Future<void> _reportAccident(bool isAtFault, bool hasInsurance) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final random = Random();
      final damageTypes = [
        'Замято крыло',
        'Разбита фара',
        'Разбито лобовое стекло',
        'Поврежден бампер',
        'Помят дверь',
        'Повреждена крыша',
        'Разбито зеркало заднего вида',
        'Поврежден капот',
        'Помят багажник',
        'Повреждены пороги',
        'Разбиты фонари',
        'Повреждена решетка радиатора',
        'Помят арка колеса',
        'Повреждены диски колес',
        'Разбита боковая дверь',
        'Поврежден порог',
        'Помят крышка бензобака',
        'Разбиты стоп-сигналы',
        'Повреждена выхлопная система',
        'Помят передний бампер',
        'Поврежден задний бампер',
      ];
      final selectedDamage = damageTypes[random.nextInt(damageTypes.length)];
      final damageCost = (random.nextInt(500000) + 50000).toDouble(); // 50,000 - 500,000 ₸

      // Report accident
      await FirebaseFirestore.instance.collection('incidents').add({
        'type': 'accident',
        'user_id': user.uid,
        'car_id': widget.carId,
        'car_name': '${widget.carData['brand']} ${widget.carData['model']}',
        'damage_type': selectedDamage,
        'damage_cost': damageCost,
        'is_at_fault': isAtFault,
        'has_insurance': hasInsurance,
        'location': carLocation != null
            ? GeoPoint(carLocation!.latitude, carLocation!.longitude)
            : null,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending',
      });

      // Update car status to 'broken' with damage details
      await FirebaseFirestore.instance.collection('cars').doc(widget.carId).update({
        'status': 'broken',
        'breakdown_type': selectedDamage,
        'repair_cost': damageCost,
        'repair_days': random.nextInt(5) + 1,
        'repair_end_time': DateTime.now().add(Duration(days: random.nextInt(5) + 1)).toIso8601String(),
        'rented_by': null,
        'rental_start': null,
        'has_insurance': null,
        'insurance_cost_per_minute': null,
      });

      // Deduct from user if at fault and no insurance
      if (isAtFault && !hasInsurance) {
        // Get current bonuses
        final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        final userData = userDoc.data() as Map<String, dynamic>?;
        final currentBonuses = (userData?['bonuses'] ?? 0).toDouble();

        double bonusDeduction = 0;
        double balanceDeduction = 0;

        if (currentBonuses >= damageCost) {
          bonusDeduction = damageCost;
        } else {
          bonusDeduction = currentBonuses;
          balanceDeduction = damageCost - currentBonuses;
        }

        if (bonusDeduction > 0) {
          await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
            'bonuses': FieldValue.increment(-bonusDeduction),
          });
        }

        if (balanceDeduction > 0) {
          await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
            'balance': FieldValue.increment(-balanceDeduction),
          });
        }

        // Add damage cost to admin total earnings
        await FirebaseFirestore.instance.collection('admin_finance').doc('total').set({
          'total_earnings': FieldValue.increment(damageCost),
        }, SetOptions(merge: true));

        // Add transaction record
        await FirebaseFirestore.instance.collection('admin_finance').doc('total').collection('transactions').add({
          'type': 'income',
          'amount': damageCost,
          'reason': 'Оплата ущерба по ДТП',
          'timestamp': FieldValue.serverTimestamp(),
          'user_id': user.uid,
          'car_id': widget.carId,
        });
      }

      // End trip without zone check
      await _endTrip(skipZoneCheck: true, skipCarStatusUpdate: true);

      if (mounted) {
        String message = 'ДТП зарегистрировано. Поездка завершена.';
        if (isAtFault && !hasInsurance) {
          message += ' Списано ${damageCost.toStringAsFixed(0)} ₸ с вашего счета.';
        } else if (!isAtFault && hasInsurance) {
          message += ' Страховая компания выплатит ущерб в течение 3 дней.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error reporting accident: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _reportProblem(String problemType) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance.collection('incidents').add({
        'type': problemType,
        'user_id': user.uid,
        'car_id': widget.carId,
        'car_name': '${widget.carData['brand']} ${widget.carData['model']}',
        'location': carLocation != null
            ? GeoPoint(carLocation!.latitude, carLocation!.longitude)
            : null,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending',
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(problemType == 'breakdown' ? 'Сообщение о поломке отправлено' : 'Сообщение о ДТП отправлено'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      print('Error reporting problem: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка отправки сообщения: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _reportBreakdownAndEndTrip(String description) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // Generate random breakdown details
      final random = Random();
      final breakdownTypes = [
        'Проблема с двигателем',
        'Проблема с трансмиссией',
        'Проблема с тормозной системой',
        'Проблема с подвеской',
        'Проблема с электрикой',
        'Проблема с системой охлаждения',
      ];
      final selectedBreakdown = breakdownTypes[random.nextInt(breakdownTypes.length)];
      final repairCost = (random.nextInt(100000) + 10000).toDouble(); // 10,000 - 100,000 ₸
      final repairDays = random.nextInt(5) + 1; // 1 - 5 days
      final repairEndTime = DateTime.now().add(Duration(days: repairDays));

      // Report breakdown
      await FirebaseFirestore.instance.collection('incidents').add({
        'type': 'breakdown',
        'user_id': user.uid,
        'car_id': widget.carId,
        'car_name': '${widget.carData['brand']} ${widget.carData['model']}',
        'description': description,
        'breakdown_type': selectedBreakdown,
        'repair_cost': repairCost,
        'repair_days': repairDays,
        'repair_end_time': repairEndTime.toIso8601String(),
        'location': carLocation != null
            ? GeoPoint(carLocation!.latitude, carLocation!.longitude)
            : null,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending',
      });

      // Update car status to 'broken' with repair details
      await FirebaseFirestore.instance.collection('cars').doc(widget.carId).update({
        'status': 'broken',
        'breakdown_type': selectedBreakdown,
        'repair_cost': repairCost,
        'repair_days': repairDays,
        'repair_end_time': repairEndTime.toIso8601String(),
        'rented_by': null,
        'rental_start': null,
        'has_insurance': null,
        'insurance_cost_per_minute': null,
      });

      // End trip without zone check (skip car status update since we already did it)
      await _endTrip(skipZoneCheck: true, skipCarStatusUpdate: true);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Поломка зарегистрирована. Поездка завершена.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      print('Error reporting breakdown: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _loadCarLocation() {
    try {
      LatLng? location;
      
      // Try to parse from coords field (format: "lat, lng")
      if (widget.carData['coords'] != null && widget.carData['coords'].toString().contains(',')) {
        final coords = widget.carData['coords'].toString().split(',');
        final lat = double.tryParse(coords[0].trim());
        final lng = double.tryParse(coords[1].trim());
        if (lat != null && lng != null) {
          location = LatLng(lat, lng);
        }
      }
      
      // Fallback to latitude/longitude fields
      if (location == null) {
        final lat = widget.carData['latitude'];
        final lng = widget.carData['longitude'];
        if (lat != null && lng != null) {
          location = LatLng(lat.toDouble(), lng.toDouble());
        }
      }
      
      if (location != null && mounted) {
        setState(() {
          carLocation = location;
          _currentMileage = (widget.carData['mileage'] ?? 0).toDouble();
          _currentFuel = (widget.carData['fuel'] ?? 100).toDouble();
        });
        mapController.move(location, 15.0);
      }
    } catch (e) {
      print('Error loading car location: $e');
    }
  }

  void _setDestination(LatLng point) {
    // Cancel any ongoing driving animation
    _driveTimer?.cancel();
    setState(() {
      _isDriving = false;
      destinationLocation = point;
      routePoints = [];
    });
    _buildRoute();
  }

  Future<void> _buildRoute() async {
    if (carLocation == null || destinationLocation == null) return;
    
    setState(() {
      routePoints = [carLocation!, destinationLocation!];
    });
    
    // Try to get route from OSRM API
    try {
      final start = '${carLocation!.longitude},${carLocation!.latitude}';
      final end = '${destinationLocation!.longitude},${destinationLocation!.latitude}';
      
      final response = await http.get(
        Uri.parse('https://router.project-osrm.org/route/v1/driving/$start;$end?overview=full&geometries=geojson'),
      );
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['routes'] != null && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final geometry = route['geometry'];
          
          if (geometry != null && geometry['coordinates'] != null) {
            final coordinates = geometry['coordinates'] as List;
            List<LatLng> points = [];
            
            for (var coord in coordinates) {
              if (coord is List && coord.length >= 2) {
                points.add(LatLng(coord[1], coord[0]));
              }
            }
            
            if (points.isNotEmpty && mounted) {
              setState(() {
                routePoints = points;
              });
            }
          }
        }
      }
    } catch (e) {
      print('Error getting route from OSRM: $e');
      // Keep the straight line as fallback
    }
    
    // Fit bounds to show both points
    if (carLocation != null && destinationLocation != null && mounted) {
      try {
        final distance = _calculateDistance(carLocation!, destinationLocation!);
        if (distance < 0.001) {
          mapController.move(carLocation!, 16.0);
        } else {
          final bounds = LatLngBounds.fromPoints([carLocation!, destinationLocation!]);
          mapController.fitCamera(
            CameraFit.bounds(
              bounds: bounds,
              padding: const EdgeInsets.all(50),
            ),
          );
        }
      } catch (e) {
        print('Error fitting bounds: $e');
        if (carLocation != null) {
          mapController.move(carLocation!, 15.0);
        }
      }
    }
  }

  Future<void> _searchAddress(String query) async {
    if (query.trim().isEmpty || carLocation == null) {
      setState(() {
        _addressSuggestions = [];
      });
      return;
    }
    
    print('Searching for address: $query');
    setState(() {
      _isSearching = true;
    });
    
    try {
      // Add bounded search around car location (within 50km)
      // viewbox format: left,bottom,right,top (lon_min, lat_min, lon_max, lat_max)
      final bbox = '${carLocation!.longitude - 0.5},${carLocation!.latitude - 0.5},${carLocation!.longitude + 0.5},${carLocation!.latitude + 0.5}';
      final url = 'https://nominatim.openstreetmap.org/search?format=json&q=${Uri.encodeComponent(query)}&limit=5&bounded=1&viewbox=$bbox';
      print('Request URL: $url');
      
      final response = await http.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'carsharing-app/1.0',
          'Accept': 'application/json',
        },
      );
      
      print('Response status: ${response.statusCode}');
      print('Response body: ${response.body}');
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        print('Parsed data: $data');
        
        if (data != null && data.isNotEmpty) {
          List<Map<String, dynamic>> suggestions = [];
          
          for (var result in data) {
            final lat = double.tryParse(result['lat']);
            final lon = double.tryParse(result['lon']);
            
            if (lat != null && lon != null) {
              final point = LatLng(lat, lon);
              // Calculate distance from car in meters
              final distance = _calculateDistance(carLocation!, point) * 1000;
              // Round to nearest 100 meters
              final roundedDistance = (distance / 100).round() * 100;
              
              suggestions.add({
                'display_name': result['display_name'],
                'lat': lat,
                'lon': lon,
                'point': point,
                'distance': distance,
                'rounded_distance': roundedDistance,
              });
            }
          }
          
          // Sort by distance (nearest first)
          suggestions.sort((a, b) => a['distance'].compareTo(b['distance']));
          
          print('Found ${suggestions.length} suggestions');
          
          if (mounted) {
            setState(() {
              _addressSuggestions = suggestions;
              _isSearching = false;
            });
          }
        } else {
          print('No results found');
          if (mounted) {
            setState(() {
              _addressSuggestions = [];
              _isSearching = false;
            });
          }
        }
      } else {
        print('API returned status ${response.statusCode}');
        if (mounted) {
          setState(() {
            _isSearching = false;
          });
        }
      }
    } catch (e) {
      print('Error searching address: $e');
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
      }
    }
  }

  void _selectAddress(Map<String, dynamic> address) async {
    setState(() {
      destinationLocation = address['point'];
      _destinationController.text = address['display_name'];
      _addressSuggestions = [];
    });
    await _buildRoute();
  }

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      _searchAddress(query);
    });
  }

  void _startDriving() {
    if (routePoints.isEmpty || _isDriving) return;
    
    // Calculate distance using direct line between start and end points
    final start = routePoints.first;
    final end = routePoints.last;
    final totalDistanceKm = _calculateDistance(start, end);
    
    print('Start point: $start');
    print('End point: $end');
    print('Total distance: ${totalDistanceKm.toStringAsFixed(2)} km');
    
    // Calculate total time: 30 seconds per km
    final totalSeconds = totalDistanceKm * 30;
    final totalMs = totalSeconds * 1000;
    
    // Calculate interval based on total time and number of segments
    final segments = routePoints.length - 1;
    final interval = totalMs / segments;
    
    // Use a fixed interval for smoother animation (e.g., 30ms)
    final finalInterval = interval < 30 ? 30 : interval;
    
    print('Total time: ${totalSeconds.toStringAsFixed(2)} seconds');
    print('Segments: $segments');
    print('Interval: ${finalInterval.toStringAsFixed(2)} ms');
    
    // Reset distance traveled
    _distanceTraveled = 0;
    
    setState(() {
      _isDriving = true;
      _currentRouteIndex = 0;
    });
    
    int stepCount = 0;
    LatLng previousPoint = routePoints.first;
    
    _driveTimer = Timer.periodic(Duration(milliseconds: finalInterval.toInt()), (timer) {
      if (_currentRouteIndex < routePoints.length - 1) {
        setState(() {
          _currentRouteIndex++;
        });
        
        final currentPoint = routePoints[_currentRouteIndex];
        
        // Calculate distance between current and previous point
        print('Previous point: ${previousPoint.latitude}, ${previousPoint.longitude}');
        print('Current point: ${currentPoint.latitude}, ${currentPoint.longitude}');
        
        final segmentDistance = _calculateDistance(previousPoint, currentPoint);
        _distanceTraveled += segmentDistance;
        
        print('Step: $_currentRouteIndex, Segment distance: ${segmentDistance.toStringAsFixed(10)} km, Total distance: ${_distanceTraveled.toStringAsFixed(10)} km');
        
        // Update mileage and fuel (2% per km)
        final mileageDelta = segmentDistance;
        final fuelDelta = segmentDistance * 2; // 2% per km
        
        print('Mileage delta: $mileageDelta, Fuel delta: $fuelDelta');
        
        setState(() {
          carLocation = currentPoint;
          _currentMileage += mileageDelta;
          _currentFuel = (_currentFuel - fuelDelta).clamp(0, 100);
        });
        
        print('New mileage: $_currentMileage, New fuel: $_currentFuel');
        
        previousPoint = currentPoint;
        
        // Move camera every 5 steps to reduce jitter
        stepCount++;
        if (stepCount % 5 == 0) {
          mapController.move(carLocation!, 16.0);
        }
        
        // Update Firestore every 10 steps to save mileage and fuel in real-time
        if (stepCount % 10 == 0) {
          print('Updating mileage and fuel at step $stepCount');
          _updateMileageAndFuelInFirestore();
        }
      } else {
        timer.cancel();
        _updateCarLocationInFirestore();
        
        // Reset route and destination
        setState(() {
          _isDriving = false;
          routePoints = [];
          destinationLocation = null;
          _destinationController.clear();
        });
        
        // Show completion message
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Поездка завершена'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    });
  }

  Future<void> _updateMileageAndFuelInFirestore() async {
    try {
      print('Updating mileage and fuel in Firestore...');
      print('Mileage: $_currentMileage, Fuel: $_currentFuel');
      await FirebaseFirestore.instance.collection('cars').doc(widget.carId).set({
        'mileage': _currentMileage.round(),
        'fuel': _currentFuel.round(),
      }, SetOptions(merge: true));
      print('Mileage and fuel updated successfully');
    } catch (e) {
      print('Error updating mileage and fuel: $e');
    }
  }

  Future<void> _updateCarLocationInFirestore() async {
    if (carLocation == null) return;
    
    try {
      await FirebaseFirestore.instance.collection('cars').doc(widget.carId).update({
        'latitude': carLocation!.latitude,
        'longitude': carLocation!.longitude,
        'coords': '${carLocation!.latitude},${carLocation!.longitude}',
        'mileage': _currentMileage.round(),
        'fuel': _currentFuel.round(),
      });
    } catch (e) {
      print('Error updating car location: $e');
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _elapsedSeconds++;
        _calculateCurrentCost();

        // Generate random fine after 5 minutes (300 seconds)
        if (_elapsedSeconds == 300 && !_hasGeneratedFine) {
          _generateRandomFine();
        }
      });
    });
  }

  void _calculateCurrentCost() {
    final elapsedMinutes = _elapsedSeconds / 60;
    double baseCost = elapsedMinutes * widget.pricePerMinute;
    if (widget.hasInsurance) {
      baseCost += elapsedMinutes * widget.insuranceCostPerMinute;
    }
    setState(() {
      _totalCost = baseCost + _finesAmount;
    });
  }

  Future<void> _generateRandomFine() async {
    if (_hasGeneratedFine) return;

    final fineReasons = [
      'Не пристегнут ремень безопасности',
      'Превышение скорости',
      'Проезд на красный свет',
      'Неправильная парковка',
      'Нарушение правил обгона',
      'Использование телефона за рулем',
    ];

    final random = fineReasons[DateTime.now().millisecond % fineReasons.length];
    final fineAmount = 5000.0;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // Save fine to Firestore for admin to pay from admin income
      await FirebaseFirestore.instance.collection('fines').add({
        'user_id': user.uid,
        'car_id': widget.carId,
        'car_name': '${widget.carData['brand'] ?? ''} ${widget.carData['model'] ?? ''}',
        'reason': random,
        'amount': fineAmount,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'unpaid',
      });

      setState(() {
        _finesAmount = fineAmount;
        _hasGeneratedFine = true;
      });

      // Show notification to user
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Штраф: $random (+$fineAmount ₸)'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      print('Error generating fine: $e');
    }
  }
          
  Future<void> _loadUserBonuses() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (doc.exists && mounted) {
          setState(() {
            _bonuses = (doc.data()?['bonuses'] ?? 0).toDouble();
          });
        }
      }
    } catch (e) {
      print('Error loading user bonuses: $e');
    }
  }

  Future<void> _endTrip({bool skipZoneCheck = false, bool skipCarStatusUpdate = false}) async {
    _timer?.cancel();
    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      // Check if car is in a valid zone (unless skipping)
      if (!skipZoneCheck) {
        if (carLocation == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Ошибка: не удалось определить местоположение автомобиля'), backgroundColor: Colors.red),
          );
          return;
        }

        final currentZone = _getZoneForPoint(carLocation!);
        if (currentZone == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Завершить аренду можно только в зоне посадки/высадки'), backgroundColor: Colors.red),
          );
          return;
        }

        final zoneType = currentZone['type'] as String;
        double zoneExtraFee = 0;

        if (zoneType == 'premium') {
          zoneExtraFee = 1000.0;
          setState(() {
            _totalCost += zoneExtraFee;
          });
        }
      }

      try {
        print('Starting trip end process...');
        final elapsedMinutes = _elapsedSeconds / 60;
        print('Elapsed minutes: $elapsedMinutes');

        double finalCost = _totalCost;
        double bonusUsed = 0;
        
        // Only use bonuses if user selected the bonus toggle
        if (widget.useBonuses && _bonuses > 0) {
          print('Using bonuses...');
          bonusUsed = _bonuses >= finalCost ? finalCost : _bonuses;
          finalCost = finalCost - bonusUsed;

          await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
            'bonuses': FieldValue.increment(-bonusUsed),
            'bonus_history': FieldValue.arrayUnion([
              {
                'amount': -bonusUsed,
                'reason': 'Оплата поездки',
                'timestamp': DateTime.now().toIso8601String(),
              }
            ]),
          });
          print('Bonuses deducted: $bonusUsed');
        }

        // Deduct remaining cost from balance
        if (finalCost > 0) {
          await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
            'balance': FieldValue.increment(-finalCost),
          });
          print('Balance deducted: $finalCost');
        }
        
        // Add bonus for trip (1% of total cost)
        print('Adding trip bonus...');
        final bonusToAdd = _totalCost * 0.01;
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'bonuses': FieldValue.increment(bonusToAdd),
          'bonus_history': FieldValue.arrayUnion([
            {
              'amount': bonusToAdd,
              'reason': 'Поездка',
              'timestamp': DateTime.now().toIso8601String(),
            }
          ]),
        });
        print('Trip bonus added successfully');

        // Update admin finance
        print('Updating admin finance...');
        await FirebaseFirestore.instance.collection('admin_finance').doc('total').set({
          'total_earnings': FieldValue.increment(_totalCost),
        }, SetOptions(merge: true));

        // Add transaction record
        await FirebaseFirestore.instance.collection('admin_finance').doc('total').collection('transactions').add({
          'type': 'income',
          'amount': _totalCost,
          'reason': 'Аренда автомобиля: ${widget.carData['brand']} ${widget.carData['model']}',
          'timestamp': FieldValue.serverTimestamp(),
          'user_id': user.uid,
          'car_id': widget.carId,
        });

        print('Admin finance updated successfully');

        // Update car status and save current location
        print('Updating car status...');
        if (!skipCarStatusUpdate) {
          final Map<String, dynamic> carUpdateData = {
            'status': 'available',
            'rented_by': null,
            'rental_start': null,
            'has_insurance': null,
            'insurance_cost_per_minute': null,
          };
          if (carLocation != null) {
            carUpdateData['latitude'] = carLocation!.latitude;
            carUpdateData['longitude'] = carLocation!.longitude;
            carUpdateData['coords'] = '${carLocation!.latitude},${carLocation!.longitude}';
          }
          await FirebaseFirestore.instance.collection('cars').doc(widget.carId).update(carUpdateData);
        }
        print('Car status updated successfully');

        // Add booking record
        print('Adding booking record...');
        await FirebaseFirestore.instance.collection('bookings').add({
          'user_id': user.uid,
          'car_id': widget.carId,
          'start_time': FieldValue.serverTimestamp(),
          'end_time': FieldValue.serverTimestamp(),
          'elapsed_minutes': elapsedMinutes,
          'base_price': widget.pricePerMinute,
          'insurance_cost': widget.hasInsurance ? (widget.insuranceCostPerMinute * elapsedMinutes) : 0,
          'total_cost': _totalCost,
          'bonus_used': bonusUsed,
          'final_cost': finalCost,
          'status': 'completed',
        });
        print('Booking record added successfully');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Поездка завершена. Стоимость: ${finalCost.toStringAsFixed(2)} ₸')),
          );
          // Delay navigation to allow SnackBar to show
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) {
              Navigator.pop(context);
            }
          });
        }
      } catch (e) {
        print('Error in _endTrip: $e');
        print('Error type: ${e.runtimeType}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка завершения поездки: $e')),
          );
        }
      }
    }
  }

  String _formatDuration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    } else {
      return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
  }

  void _showBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 50,
              height: 5,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.3),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Theme.of(context).colorScheme.primary,
                        Theme.of(context).colorScheme.primary.withOpacity(0.7),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.directions_car_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.carData['brand'] ?? ''} ${widget.carData['model'] ?? ''}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${widget.carData['plate_number'] ?? ''}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                    Theme.of(context).colorScheme.primaryContainer.withOpacity(0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Текущая стоимость",
                        style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "${_totalCost.toStringAsFixed(2)} ₸",
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.payments_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      size: 28,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Material(
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        _showPaymentInfo();
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.account_balance_wallet_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              "Списание",
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Material(
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        _showRentalAgreement();
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.description_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              "Договор",
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: Material(
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () {
                    Navigator.pop(context);
                    _endTrip();
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Colors.red, Colors.redAccent],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withOpacity(0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.stop_circle_rounded, color: Colors.white, size: 22),
                        SizedBox(width: 8),
                        Text(
                          "Завершить аренду",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showPaymentInfo() {
    double bonusUsed = _bonuses >= _totalCost ? _totalCost : _bonuses;
    double finalCost = _totalCost - bonusUsed;

    showDialog(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Theme.of(context).colorScheme.primary,
                          Theme.of(context).colorScheme.primary.withOpacity(0.7),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text("Порядок списания", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    _buildPaymentRow("Текущая стоимость", "${_totalCost.toStringAsFixed(2)} ₸"),
                    const Divider(height: 16),
                    _buildPaymentRow("Доступно бонусов", "${_bonuses.toStringAsFixed(0)} ₸", valueColor: Colors.orange),
                    const Divider(height: 16),
                    _buildPaymentRow("Списано бонусами", "${bonusUsed.toStringAsFixed(2)} ₸"),
                    const Divider(height: 16),
                    _buildPaymentRow("К оплате картой", "${finalCost.toStringAsFixed(2)} ₸", isBold: true),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text("Закрыть", style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentRow(String label, String value, {Color? valueColor, bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 16 : 14,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: valueColor ?? Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  void _showRentalAgreement() {
    showDialog(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          padding: const EdgeInsets.all(24),
          constraints: const BoxConstraints(maxHeight: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Theme.of(context).colorScheme.primary,
                          Theme.of(context).colorScheme.primary.withOpacity(0.7),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.description_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text("Договор аренды ТС", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "ДОГОВОР АРЕНДЫ ТРАНСПОРТНОГО СРЕДСТВА",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildAgreementSection("1. Предмет договора", "Арендодатель предоставляет Арендатору транспортное средство во временное пользование."),
                        _buildAgreementSection("2. Обязательства Арендатора", "Арендатор обязуется использовать ТС по назначению, соблюдать ПДД, не передавать ТС третьим лицам."),
                        _buildAgreementSection("3. Оплата", "Оплата производится согласно тарифам. Арендатор несет ответственность за ущерб, причиненный ТС."),
                        _buildAgreementSection("4. Страхование", "При наличии страховки Арендатор освобождается от ответственности за ущерб в пределах страховой суммы."),
                        _buildAgreementSection("5. Ответственность сторон", "Стороны несут ответственность в соответствии с законодательством РК."),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.verified_rounded, color: Theme.of(context).colorScheme.primary, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                "Договор подписан электронно",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text("Закрыть", style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAgreementSection(String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            content,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    print('[TripNavigator] build START');
    final screenSize = MediaQuery.of(context).size;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    print('[TripNavigator] screenSize: ${screenSize.width}x${screenSize.height}');
    print('[TripNavigator] carLocation: $carLocation');
    print('[TripNavigator] routePoints.length: ${routePoints.length}');
    print('[TripNavigator] _isDriving: $_isDriving');
    // Show loading or error if car location is not loaded
    if (carLocation == null) {
      return Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                  shape: BoxShape.circle,
                ),
                child: CircularProgressIndicator(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Загрузка карты...',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Подготовка к поездке',
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: carLocation!,
              initialZoom: 15.0,
              onTap: (tapPosition, point) {
                _setDestination(point);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: Theme.of(context).brightness == Brightness.dark
                    ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png'
                    : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.carsharing',
              ),
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance.collection('zones').snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox();

                  final zones = snapshot.data!.docs;
                  List<Polygon> polygons = [];

                  for (var doc in zones) {
                    final data = doc.data() as Map<String, dynamic>?;
                    if (data == null) continue;

                    final zoneType = data['type'] as String? ?? 'standard';
                    final coordinates = data['coordinates'] as List<dynamic>?;

                    if (coordinates != null && coordinates.isNotEmpty) {
                      final points = coordinates.map((coord) {
                        final coordMap = coord as Map<String, dynamic>;
                        return LatLng(
                          coordMap['latitude'] as double,
                          coordMap['longitude'] as double,
                        );
                      }).toList();

                      polygons.add(Polygon(
                        points: points,
                        color: zoneType == 'standard'
                            ? Colors.green.withOpacity(0.2)
                            : Colors.orange.withOpacity(0.2),
                        borderColor: zoneType == 'standard' ? Colors.green : Colors.orange,
                        borderStrokeWidth: 2,
                      ));
                    }
                  }

                  return PolygonLayer(polygons: polygons);
                },
              ),
              if (routePoints.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: routePoints,
                      strokeWidth: 5.0,
                      gradientColors: [
                        Theme.of(context).colorScheme.primary,
                        Theme.of(context).colorScheme.primary.withOpacity(0.5),
                      ],
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: carLocation!,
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
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context).colorScheme.primary.withOpacity(0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.directions_car_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                  if (destinationLocation != null)
                    Marker(
                      point: destinationLocation!,
                      width: 50,
                      height: 50,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              Colors.red,
                              Colors.redAccent,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withOpacity(0.4),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.location_on_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          
          // Destination search bar
          Positioned(
            top: MediaQuery.of(context).padding.top + 16,
            left: 16,
            right: 16,
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.3 : 0.12),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: TextField(
                controller: _destinationController,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                decoration: InputDecoration(
                  hintText: 'Куда едем?',
                  hintStyle: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  suffixIcon: _destinationController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.clear_rounded,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            _destinationController.clear();
                            setState(() {
                              destinationLocation = null;
                              routePoints = [];
                              _addressSuggestions = [];
                            });
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                ),
                onChanged: _onSearchChanged,
                onSubmitted: (value) {
                  if (_addressSuggestions.isNotEmpty) {
                    _selectAddress(_addressSuggestions.first);
                  }
                },
              ),
            ),
          ),
          
          // Timer widget
          Positioned(
            top: MediaQuery.of(context).padding.top + 80,
            left: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary,
                    Theme.of(context).colorScheme.primary.withOpacity(0.7),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "Время аренды",
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white70,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatDuration(_elapsedSeconds),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          // Route info if route is set
          if (destinationLocation != null && carLocation != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 80,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(isDark ? 0.3 : 0.12),
                      blurRadius: 15,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "Расстояние",
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.route_rounded,
                          color: Theme.of(context).colorScheme.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          "${_calculateDistance(carLocation!, destinationLocation!).toStringAsFixed(1)} км",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          
          // Info button
          Positioned(
            top: MediaQuery.of(context).padding.top + 155,
            right: 16,
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: _showBottomSheet,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(isDark ? 0.3 : 0.12),
                        blurRadius: 15,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.info_outline_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
          
          // End trip button
          Positioned(
            bottom: 30,
            right: 16,
            child: Material(
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                onTap: _endTrip,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Colors.red,
                        Colors.redAccent,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withOpacity(0.4),
                        blurRadius: 15,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.stop_circle_rounded, color: Colors.white, size: 22),
                      const SizedBox(width: 8),
                      const Text(
                        "Завершить",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          
          // Report problem button
          Positioned(
            bottom: 100,
            right: 16,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _showProblemDialog,
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.amber.shade600,
                        Colors.amber.shade400,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withOpacity(0.4),
                        blurRadius: 15,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 26),
                ),
              ),
            ),
          ),
          
          // Drive button (appears when route is set)
          if (routePoints.length > 2 && !_isDriving)
            Positioned(
              bottom: 30,
              left: 16,
              child: Material(
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: _startDriving,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Theme.of(context).colorScheme.primary,
                          Theme.of(context).colorScheme.primary.withOpacity(0.7),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Theme.of(context).colorScheme.primary.withOpacity(0.4),
                          blurRadius: 15,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.navigation_rounded, color: Colors.white, size: 22),
                        const SizedBox(width: 8),
                        const Text(
                          "Ехать",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          
          // Address suggestions (on top of everything)
          if (_addressSuggestions.isNotEmpty)
            Positioned(
              top: MediaQuery.of(context).padding.top + 80,
              left: 16,
              right: 16,
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(isDark ? 0.4 : 0.2),
                      blurRadius: 25,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                constraints: const BoxConstraints(maxHeight: 300),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _addressSuggestions.length,
                    itemBuilder: (context, index) {
                      final address = _addressSuggestions[index];
                      final distance = address['rounded_distance'] as int;
                      final distanceText = distance < 1000 
                          ? '${distance} м' 
                          : '${(distance / 1000).toStringAsFixed(1)} км';
                      
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => _selectAddress(address),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            decoration: BoxDecoration(
                              border: index < _addressSuggestions.length - 1
                                  ? Border(
                                      bottom: BorderSide(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.1),
                                      ),
                                    )
                                  : null,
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
                                    Icons.location_on_rounded,
                                    color: Theme.of(context).colorScheme.primary,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        address['display_name'],
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: Theme.of(context).colorScheme.onSurface,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        distanceText,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  double _calculateDistance(LatLng start, LatLng end) {
    const double earthRadius = 6371; // kilometers
    
    final double lat1 = start.latitude * (pi / 180);
    final double lon1 = start.longitude * (pi / 180);
    final double lat2 = end.latitude * (pi / 180);
    final double lon2 = end.longitude * (pi / 180);
    
    final double dLat = lat2 - lat1;
    final double dLon = lon2 - lon1;
    
    final double a = pow(sin(dLat / 2), 2) + cos(lat1) * cos(lat2) * pow(sin(dLon / 2), 2);
    final double c = 2 * asin(sqrt(a));
    
    return earthRadius * c;
  }
}
