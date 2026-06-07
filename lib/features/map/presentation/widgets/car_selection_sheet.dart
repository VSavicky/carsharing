import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';

class CarSelectionSheet extends StatefulWidget {
  final String carId;
  final Map<String, dynamic> carData;
  final VoidCallback onBook;
  final bool isBookedByCurrentUser;

  const CarSelectionSheet({
    super.key,
    required this.carId,
    required this.carData,
    required this.onBook,
    this.isBookedByCurrentUser = false,
  });

  @override
  State<CarSelectionSheet> createState() => _CarSelectionSheetState();
}

class _CarSelectionSheetState extends State<CarSelectionSheet> with SingleTickerProviderStateMixin {
  bool _useInsurance = false;
  bool _useBonuses = false;
  Timer? _timer;
  int _elapsedMinutes = 0;
  double _totalCost = 0;
  String? _currentBookingId;
  double _userBonuses = 0;
  
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _loadUserBonuses();
    if (widget.isBookedByCurrentUser) {
      _loadCurrentBooking();
    }
    
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );
    
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOutCubic),
      ),
    );
    
    _scaleAnimation = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOutBack),
      ),
    );
    
    _animationController.forward();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadUserBonuses() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data();
        setState(() {
          _userBonuses = (data?['bonuses'] ?? 0).toDouble();
          // Load insurance preference from user document
          _useInsurance = data?['prefer_insurance'] ?? false;
          _calculateTotalCost();
        });
      }
    }
  }

  Future<void> _saveInsurancePreference(bool value) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'prefer_insurance': value,
        });
      } catch (e) {
        print('Error saving insurance preference: $e');
      }
    }
  }

  void _showPaymentOrderInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Порядок списания'),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1. Сначала списываются бонусы с вашего баланса (если выбрана опция использования бонусов)',
                style: TextStyle(fontSize: 14),
              ),
              SizedBox(height: 8),
              Text(
                '2. Оставшаяся сумма списывается с карты',
                style: TextStyle(fontSize: 14),
              ),
              SizedBox(height: 8),
              Text(
                '3. После завершения поездки вы получаете 1% от стоимости поездки в виде бонусов',
                style: TextStyle(fontSize: 14),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  void _calculateTotalCost() {
    final priceRent = (widget.carData['price_rent'] ?? 12).toDouble();
    // Base cost is just to show insurance cost calculation per minute
    double baseCost = priceRent; // Per minute
    if (_useInsurance) {
      baseCost += baseCost * 0.3; // 30% insurance
    }
    setState(() {
      _totalCost = baseCost;
    });
  }

  Future<void> _loadCurrentBooking() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final bookingSnapshot = await FirebaseFirestore.instance
        .collection('bookings')
        .where('car_id', isEqualTo: widget.carId)
        .where('user_id', isEqualTo: user.uid)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .get();

    if (bookingSnapshot.docs.isNotEmpty) {
      final booking = bookingSnapshot.docs.first;
      final bookingData = booking.data();
      final startTime = bookingData['start_time'] as Timestamp;
      final priceRent = widget.carData['price_rent'] ?? 12;

      setState(() {
        _currentBookingId = booking.id;
        _elapsedMinutes = DateTime.now().difference(startTime.toDate()).inMinutes;
        _totalCost = (_elapsedMinutes * priceRent.toDouble()).toDouble();
      });

      if (_timer == null) {
        _startTimer(priceRent.toDouble());
      }
    }
  }

  void _startTimer(double priceRent) {
    _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
      setState(() {
        _elapsedMinutes++;
        _totalCost += priceRent;
      });
      _updateBookingCost();
    });
  }

  Future<void> _updateBookingCost() async {
    if (_currentBookingId == null) return;

    await FirebaseFirestore.instance
        .collection('bookings')
        .doc(_currentBookingId)
        .update({
      'elapsed_minutes': _elapsedMinutes,
      'total_cost': _totalCost,
    });
  }

  @override
  Widget build(BuildContext context) {
    final car = widget.carData;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.4 : 0.15),
            blurRadius: 30,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      width: 50,
                      height: 5,
                      margin: const EdgeInsets.only(top: 12, bottom: 16),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),

                  // Header with gradient
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${car['brand'] ?? ''} ${car['model'] ?? ''}',
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  _buildModernBadge(
                                    car['plate_number'] ?? '',
                                    Icons.directions_car_rounded,
                                  ),
                                  const SizedBox(width: 8),
                                  _buildModernBadge(
                                    '${(car['fuel'] ?? 100).toInt()}%',
                                    Icons.battery_charging_full_rounded,
                                    isFuel: true,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Material(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            onTap: () => Navigator.pop(context),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              child: Icon(
                                Icons.close_rounded,
                                color: Theme.of(context).colorScheme.onSurface,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Car image with shadow
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 20),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Center(
                      child: car['image_url'] != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(
                                car['image_url'],
                                height: 140,
                                width: double.infinity,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) {
                                  return Image.asset(
                                    'assets/icons/Car.png',
                                    height: 100,
                                    width: 100,
                                  );
                                },
                              ),
                            )
                          : Image.asset(
                              'assets/icons/Car.png',
                              height: 100,
                              width: 100,
                            ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Price per minute
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 20),
                    padding: const EdgeInsets.all(16),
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
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.timer_outlined,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  "Стоимость",
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  "${(car['price_rent'] ?? 12)} ₸/мин",
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            car['category'] ?? 'Стандарт',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Payment method section
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: GestureDetector(
                      onTap: _showPaymentOrderInfo,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildSectionHeader("Способ оплаты"),
                          Row(
                            children: [
                              Text(
                                "Порядок списания",
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.info_outline_rounded,
                                color: Theme.of(context).colorScheme.primary,
                                size: 16,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  
                  const SizedBox(height: 12),
                  
                  _buildModernToggleCard(
                    icon: Icons.star_rounded,
                    iconColor: Colors.amber,
                    title: _userBonuses > 0 
                        ? "Использовать бонусы" 
                        : "Бонусов пока нет",
                    subtitle: _userBonuses > 0 
                        ? "${_userBonuses.toStringAsFixed(0)} ₸ доступно" 
                        : "Зарабатывайте с каждой поездки",
                    value: _userBonuses > 0 ? _useBonuses : false,
                    enabled: _userBonuses > 0,
                    onChanged: _userBonuses > 0 
                        ? (val) => setState(() => _useBonuses = val) 
                        : (val) {},
                  ),

                  const SizedBox(height: 16),

                  // Insurance section
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildSectionHeader("Подстраховка"),
                  ),
                  
                  const SizedBox(height: 12),
                  
                  _buildModernToggleCard(
                    icon: Icons.shield_rounded,
                    iconColor: Theme.of(context).colorScheme.primary,
                    title: "Полное покрытие ущерба",
                    subtitle: "+30% к стоимости поездки",
                    value: _useInsurance,
                    onChanged: (val) {
                      setState(() {
                        _useInsurance = val;
                        _calculateTotalCost();
                      });
                      _saveInsurancePreference(val);
                    },
                  ),

                  const SizedBox(height: 12),

                  // Contract link
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 20),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => Navigator.pushNamed(context, '/contract'),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.description_outlined,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  "Договор аренды ТС",
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_ios_rounded,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                size: 14,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Booking button
                  _buildModernBookingButton(),

                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
  
  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.onSurface,
      ),
    );
  }

  Widget _buildModernBadge(String text, IconData icon, {bool isFuel = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isFuel 
            ? Colors.green.withOpacity(0.1)
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: isFuel 
                ? Colors.green 
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: isFuel 
                  ? Colors.green 
                  : Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildModernToggleCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    bool enabled = true,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? () => onChanged(!value) : null,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(
                enabled ? 0.5 : 0.2,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: value 
                    ? Theme.of(context).colorScheme.primary.withOpacity(0.3)
                    : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: iconColor.withOpacity(value ? 0.15 : 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    color: iconColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: value,
                  activeColor: Theme.of(context).colorScheme.primary,
                  onChanged: enabled ? onChanged : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  
  Widget _buildModernBookingButton() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _handleBook,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18),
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
                  color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                  blurRadius: 15,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      "Забронировать",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(
                        color: Colors.white54,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "${_totalCost.toStringAsFixed(2)} ₸",
                      style: const TextStyle(
                        color: Colors.amber,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  "прочитав договор аренды",
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleBook() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Необходима авторизация')),
        );
      }
      return;
    }

    // Show payment order modal
    _showPaymentOrderModal();
  }

  void _showPaymentOrderModal() {
    double bonusUsed = _userBonuses >= _totalCost ? _totalCost : _userBonuses;
    double finalCost = _totalCost - bonusUsed;
    double insuranceCost = _useInsurance ? (_totalCost / 1.3 * 0.3) : 0;
    double baseCost = _totalCost - insuranceCost;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("Порядок списания", style: TextStyle(fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Базовая стоимость: ${baseCost.toStringAsFixed(2)} ₸',
                style: const TextStyle(fontSize: 14),
              ),
              if (_useInsurance)
                Text(
                  'Страховка (30%): ${insuranceCost.toStringAsFixed(2)} ₸',
                  style: const TextStyle(fontSize: 14),
                ),
              const Divider(),
              Text(
                'Итого: ${_totalCost.toStringAsFixed(2)} ₸',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Доступно бонусов: ${_userBonuses.toStringAsFixed(0)} ₸',
                style: const TextStyle(fontSize: 14, color: Colors.orange),
              ),
              const SizedBox(height: 8),
              Text(
                'Списано бонусами: ${bonusUsed.toStringAsFixed(2)} ₸',
                style: const TextStyle(fontSize: 14),
              ),
              Text(
                'К оплате картой: ${finalCost.toStringAsFixed(2)} ₸',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              const Text(
                'Сначала списываются бонусы, затем остаток с карты.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Отмена"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _startTrip();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
            ),
            child: const Text("Подтвердить", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _startTrip() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      print('Starting trip for car: ${widget.carId}');
      
      // Check if car is still available
      final carDoc = await FirebaseFirestore.instance.collection('cars').doc(widget.carId).get();
      if (!carDoc.exists) {
        print('Car not found');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Машина не найдена')),
          );
        }
        return;
      }

      final carData = carDoc.data();
      final carStatus = carData?['status'] ?? 'available';
      final rentedBy = carData?['rented_by'];
      print('Car status: $carStatus, rented by: $rentedBy, current user: ${user.uid}');
      
      if (carStatus != 'available') {
        if (rentedBy == user.uid) {
          // Car is rented by current user - redirect to navigator
          print('Car is already rented by current user, redirecting to navigator');
          final bool hasInsurance = carData?['has_insurance'] ?? false;
          final double pricePerMinute = (widget.carData['price_rent'] ?? 12).toDouble();
          final double insuranceCostPerMinute = (carData?['insurance_cost_per_minute'] ?? 0.0).toDouble();
          
          if (mounted) {
            Navigator.pop(context);
            Navigator.pushNamed(
              context,
              '/tripnavigator',
              arguments: {
                'carData': widget.carData,
                'carId': widget.carId,
                'pricePerMinute': pricePerMinute,
                'hasInsurance': hasInsurance,
                'insuranceCostPerMinute': insuranceCostPerMinute,
              },
            );
          }
          return;
        } else {
          // Car is rented by someone else
          print('Car is rented by another user');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Машина уже занята другим пользователем')),
            );
          }
          return;
        }
      }

      // Calculate insurance cost per minute
      double pricePerMinute = (widget.carData['price_rent'] ?? 12).toDouble();
      double insuranceCostPerMinute = _useInsurance ? (pricePerMinute * 0.3) : 0;

      print('Updating car status to rented...');
      // Update car status to rented and save insurance info
      await FirebaseFirestore.instance.collection('cars').doc(widget.carId).update({
        'status': 'rented',
        'rented_by': user.uid,
        'rental_start': FieldValue.serverTimestamp(),
        'has_insurance': _useInsurance,
        'insurance_cost_per_minute': insuranceCostPerMinute,
      });

      print('Car status updated, navigating to TripNavigatorScreen');
      if (mounted) {
        Navigator.pop(context);
        Navigator.pushNamed(
          context,
          '/tripnavigator',
          arguments: {
            'carData': widget.carData,
            'carId': widget.carId,
            'pricePerMinute': pricePerMinute,
            'hasInsurance': _useInsurance,
            'insuranceCostPerMinute': insuranceCostPerMinute,
            'useBonuses': _useBonuses,
          },
        );
      }
    } catch (e) {
      print('Error in _startTrip: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка начала поездки: $e')),
        );
      }
    }
  }
}
