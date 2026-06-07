import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  StreamSubscription<QuerySnapshot>? _carsSubscription;
  StreamSubscription<DocumentSnapshot>? _financeSubscription;
  StreamSubscription<QuerySnapshot>? _pendingVerificationsSubscription;
  StreamSubscription<QuerySnapshot>? _pendingUsersSubscription;

  @override
  void initState() {
    super.initState();
    _checkRepairCompletion();
  }

  @override
  void dispose() {
    _carsSubscription?.cancel();
    _financeSubscription?.cancel();
    _pendingVerificationsSubscription?.cancel();
    _pendingUsersSubscription?.cancel();
    super.dispose();
  }



  Future<void> _checkRepairCompletion() async {
    try {
      final snapshot = await FirebaseFirestore.instance.collection('cars')
          .where('status', isEqualTo: 'in_repair')
          .get();

      final now = DateTime.now();

      for (var doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final repairEndTimeStr = data['repair_end_time'] as String?;

        if (repairEndTimeStr != null) {
          try {
            final repairEndTime = DateTime.parse(repairEndTimeStr);
            if (now.isAfter(repairEndTime)) {
              // Repair completed, change status to available
              await FirebaseFirestore.instance.collection('cars').doc(doc.id).update({
                'status': 'available',
                'breakdown_type': null,
                'repair_cost': null,
                'repair_days': null,
                'repair_end_time': null,
              });
              print('Car ${doc.id} repair completed, status changed to available');
            }
          } catch (e) {
            print('Error parsing repair end time for ${doc.id}: $e');
          }
        }
      }
    } catch (e) {
      print('Error checking repair completion: $e');
    }

    // Check for insurance payouts
    await _checkInsurancePayouts();
  }

  Future<void> _checkInsurancePayouts() async {
    try {
      final now = DateTime.now();
      final snapshot = await FirebaseFirestore.instance.collection('incidents')
          .where('type', isEqualTo: 'accident')
          .where('status', isEqualTo: 'pending')
          .get();

      for (var doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final timestamp = data['timestamp'] as Timestamp?;
        final isAtFault = data['is_at_fault'] as bool? ?? false;
        final damageCost = (data['damage_cost'] as num?)?.toDouble() ?? 0;

        if (timestamp != null && !isAtFault) {
          final incidentTime = timestamp.toDate();
          final threeDaysLater = incidentTime.add(const Duration(days: 3));

          if (now.isAfter(threeDaysLater)) {
            // Calculate random payout (80-100% of damage cost)
            final random = Random();
            final payoutPercentage = 0.8 + (random.nextDouble() * 0.2); // 80-100%
            final payoutAmount = damageCost * payoutPercentage;

            // Add payout to admin total earnings
            await FirebaseFirestore.instance.collection('admin_finance').doc('total').set({
              'total_earnings': FieldValue.increment(payoutAmount),
            }, SetOptions(merge: true));

            // Add transaction record
            await FirebaseFirestore.instance.collection('admin_finance').doc('total').collection('transactions').add({
              'type': 'insurance_payout',
              'amount': payoutAmount,
              'reason': 'Страховая выплата по ДТП',
              'timestamp': FieldValue.serverTimestamp(),
              'incident_id': doc.id,
            });

            // Update incident status
            await FirebaseFirestore.instance.collection('incidents').doc(doc.id).update({
              'status': 'completed',
              'insurance_payout': payoutAmount,
              'payout_date': FieldValue.serverTimestamp(),
            });

            print('Insurance payout of ${payoutAmount.toStringAsFixed(0)} ₸ processed for incident ${doc.id}');
          }
        }
      }
    } catch (e) {
      print('Error checking insurance payouts: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 32),
              
              _buildSectionTitle("Сводка за сегодня"),
              const SizedBox(height: 16),
              _buildStatsGrid(),

              const SizedBox(height: 32),
              _buildSectionTitle("Быстрые действия"),
              const SizedBox(height: 16),
              _buildQuickActions(),

              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.pushNamed(context, '/zones');
                },
                icon: const Icon(Icons.map_outlined),
                label: const Text("Управление зонами"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),

              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildSectionTitle("Требуют внимания"),
                  TextButton(
                    onPressed: () {}, 
                    child: Text("Все задачи", style: TextStyle(color: Theme.of(context).colorScheme.primary))
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildIncidentList(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Дашборд", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
            const SizedBox(height: 4),
            Text("Панель администратора", style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
          ],
        ),
        Row(
          children: [
            _buildNotificationBell(),
            const SizedBox(width: 16),
            GestureDetector(
              onTap: () {
                Navigator.pushNamed(context, '/admin-profile');
              },
              child: CircleAvatar(
                radius: 28,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: const Icon(Icons.person, color: Colors.white),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNotificationBell() {
    return Stack(
      children: [
        IconButton(
          icon: const Icon(Icons.notifications_outlined),
          onPressed: () {
            _showPendingVerifications(context);
          },
        ),
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .where('verification_status', isEqualTo: 'pending')
              .snapshots(),
          builder: (context, snapshot) {
            final pendingCount = snapshot.hasData ? snapshot.data!.docs.length : 0;

            if (pendingCount == 0) return const SizedBox.shrink();

            return Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(
                  minWidth: 18,
                  minHeight: 18,
                ),
                child: Text(
                  pendingCount > 9 ? '9+' : pendingCount.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  void _showPendingVerifications(BuildContext context) {
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text("Ожидают верификации", style: TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        height: 400,
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .where('verification_status', isEqualTo: 'pending')
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) return Center(child: Text("Ошибка БД: ${snapshot.error}"));
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary));
            }
            
            final users = snapshot.data?.docs ?? [];
            
            if (users.isEmpty) {
              return const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.done_all, size: 48, color: Colors.green),
                  SizedBox(height: 16),
                  Text("Задач нет", style: TextStyle(color: Colors.grey)),
                ],
              );
            }
                        return ListView.separated(
              itemCount: users.length,
              separatorBuilder: (_, __) => const Divider(),
              itemBuilder: (context, index) {
                final doc = users[index];
                final userData = doc.data() as Map<String, dynamic>;
                
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.5), child: Icon(Icons.person, color: Theme.of(context).colorScheme.primary)),
                  title: Text(userData['name'] ?? 'Без имени', overflow: TextOverflow.ellipsis),
                  subtitle: Text(userData['email'] ?? '', style: const TextStyle(fontSize: 12)),
                  onTap: () {
                    Navigator.pushNamed(
                      context,
                      '/userverification',
                      arguments: {
                        'userId': doc.id,
                        'userName': userData['name'] ?? 'Без имени',
                        'userEmail': userData['email'] ?? '',
                      },
                    );
                  },
                  trailing: TextButton(
                    onPressed: () {
                      _approveUser(doc.id);
                    },
                    child: Text("ОДОБРИТЬ", style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text("Закрыть", style: TextStyle(color: Colors.grey)),
        ),
      ],
    ),
  );
}

void _approveUser(String userId) async {
  try {
    await FirebaseFirestore.instance.collection('users').doc(userId).update({
      'verification_status': 'approved',
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Пользователь одобрен")),
      );
    }
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Ошибка: $e")),
      );
    }
  }
}

  Widget _buildSectionTitle(String title) {
    return Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold));
  }

  Widget _buildStatsGrid() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('cars').snapshots(),
      builder: (context, carsSnapshot) {
        if (!carsSnapshot.hasData) return const CircularProgressIndicator();

        final cars = carsSnapshot.data!.docs;
        int rentedCount = 0;
        int availableCount = 0;
        int repairCount = 0;

        for (var doc in cars) {
          final rawData = doc.data();
          if (rawData == null) continue;
          final data = rawData as Map<String, dynamic>;
          final status = data['status'] ?? 'available';
          if (status == 'rented') {
            rentedCount++;
          } else if (status == 'available') {
            availableCount++;
          } else if (status == 'in_repair' || status == 'broken') {
            repairCount++;
          }
        }

        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('admin_finance').doc('total').snapshots(),
          builder: (context, financeSnapshot) {
            final financeData = financeSnapshot.data?.data() as Map<String, dynamic>?;
            final totalEarnings = financeData?['total_earnings'] ?? 0;
            final totalEarningsDisplay = totalEarnings >= 1000000 
                ? '${(totalEarnings / 1000000).toStringAsFixed(1)}М ₸'
                : '${(totalEarnings / 1000).toStringAsFixed(1)}К ₸';

            return GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 1.5,
              children: [
                _statCard(Icons.directions_car_outlined, "В аренде", rentedCount.toString(), Colors.black),
                _statCard(Icons.local_parking_outlined, "Свободны", availableCount.toString(), Theme.of(context).colorScheme.primary),
                _statCard(Icons.build_circle_outlined, "В ремонте", repairCount.toString(), Colors.orange),
                _statCard(Icons.account_balance_wallet_outlined, "Общий доход", totalEarningsDisplay, Theme.of(context).colorScheme.primary),
              ],
            );
          },
        );
      },
    );
  }

  Widget _statCard(IconData icon, String title, String value, Color valueColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.grey, size: 18),
              const SizedBox(width: 6),
              Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            child: Text(value, style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: valueColor)),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _actionItem(Icons.map_outlined, "Карта парка", () => Navigator.pushNamed(context, '/zones')),
          _actionItem(Icons.people_alt_outlined, "Клиенты", () => Navigator.pushNamed(context, '/users')),
          _actionItem(Icons.warning_amber_rounded, "Штрафы", () => Navigator.pushNamed(context, '/fines')),
          _actionItem(Icons.insert_chart_outlined, "Отчеты", () => Navigator.pushNamed(context, '/reports')),
          _actionItem(Icons.newspaper, "Новости", () => Navigator.pushNamed(context, '/manage-news')),
          _actionItem(Icons.support_agent, "Поддержка", () => Navigator.pushNamed(context, '/admin-support')),
        ],
      ),
    );
  }

  Widget _actionItem(IconData icon, String label, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface.withOpacity(0.5), borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 28),
            ),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildIncidentList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('cars').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Text("Загрузка...");
        final cars = snapshot.data!.docs;

        // Filter cars that need attention
        List<Map<String, dynamic>> attentionItems = [];

        // Cars with low fuel (< 20%)
        for (var doc in cars) {
          final rawData = doc.data();
          if (rawData == null) continue;

          final data = rawData as Map<String, dynamic>;
          final fuel = data['fuel'] ?? 100;
          final status = data['status'] ?? 'available';

          if (fuel < 20 && status == 'available') {
            attentionItems.add({
              'type': 'fuel',
              'title': '${data['brand'] ?? ''} ${data['model'] ?? ''}',
              'description': 'Низкий уровень топлива: ${fuel}%',
              'carId': doc.id,
              'carData': data,
            });
          }

          // Broken cars
          if (status == 'broken') {
            attentionItems.add({
              'type': 'broken',
              'title': '${data['brand'] ?? ''} ${data['model'] ?? ''}',
              'description': 'Неисправна',
              'carId': doc.id,
              'carData': data,
            });
          }
        }

        // If no low fuel cars, show pending verifications
        if (attentionItems.isEmpty) {
          return StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .where('verification_status', isEqualTo: 'pending')
                .limit(3)
                .snapshots(),
            builder: (context, userSnapshot) {
              if (!userSnapshot.hasData) return const Text("Загрузка...");
              final users = userSnapshot.data!.docs;

              if (users.isEmpty) {
                return const Column(
                  children: [
                    Icon(Icons.check_circle_outline, size: 48, color: Colors.green),
                    SizedBox(height: 16),
                    Text("Все в порядке", style: TextStyle(color: Colors.grey)),
                  ],
                );
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: users.length,
                separatorBuilder: (context, index) => const SizedBox(height: 16),
                itemBuilder: (context, index) {
                  final userData = users[index].data();
                  if (userData == null) return const SizedBox();
                  final data = userData as Map<String, dynamic>;
                  return _incidentCard({
                    'type': 'verification',
                    'title': data['name'] ?? 'Без имени',
                    'description': 'Ожидает верификацию',
                    'userId': users[index].id,
                  });
                },
              );
            },
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: attentionItems.length > 3 ? 3 : attentionItems.length,
          separatorBuilder: (context, index) => const SizedBox(height: 16),
          itemBuilder: (context, index) {
            return GestureDetector(
              onTap: () {
                if (attentionItems[index]['type'] == 'fuel') {
                  _showCarRefuelDialog(context, attentionItems[index]);
                } else if (attentionItems[index]['type'] == 'broken') {
                  _showCarRepairDialog(context, attentionItems[index]);
                }
              },
              child: _incidentCard(attentionItems[index]),
            );
          },
        );
      },
    );
  }

  void _showCarRefuelDialog(BuildContext context, Map<String, dynamic> data) {
    final carData = data['carData'] as Map<String, dynamic>?;
    final carId = data['carId'] as String?;
    final currentFuel = carData?['fuel'] ?? 0;

    // Calculate refuel cost based on current fuel level
    // 0% = 10000₸, 50% = 5000₸, 90% = 1000₸
    final refuelCost = (10000 * (1 - currentFuel / 100)).toInt();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("Заправка автомобиля", style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${carData?['brand'] ?? ''} ${carData?['model'] ?? ''}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Гос. номер: ${carData?['plate_number'] ?? 'Не указан'}',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 16),
            Text(
              'Текущий уровень топлива: ${currentFuel}%',
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              'Стоимость: $refuelCost ₸',
              style: TextStyle(fontSize: 16, color: Colors.orange, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Отмена"),
          ),
          ElevatedButton(
            onPressed: () async {
              if (carId != null) {
                try {
                  // Update car fuel
                  await FirebaseFirestore.instance.collection('cars').doc(carId).update({
                    'fuel': 100,
                  });

                  // Deduct refuel cost from total earnings
                  await FirebaseFirestore.instance.collection('admin_finance').doc('total').set({
                    'total_earnings': FieldValue.increment(-refuelCost),
                  }, SetOptions(merge: true));

                  // Add transaction record
                  await FirebaseFirestore.instance.collection('admin_finance').doc('total').collection('transactions').add({
                    'type': 'expense',
                    'amount': refuelCost,
                    'reason': 'Заправка автомобиля',
                    'timestamp': FieldValue.serverTimestamp(),
                    'car_id': carId,
                  });

                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text("Автомобиль заправлен. Списано $refuelCost ₸")),
                    );
                    Navigator.pop(dialogContext);
                  }
                } catch (e) {
                  if (mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text("Ошибка: $e")),
                    );
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
            ),
            child: const Text("Заправить", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showCarRepairDialog(BuildContext context, Map<String, dynamic> data) {
    final carData = data['carData'] as Map<String, dynamic>?;
    final carId = data['carId'] as String?;
    final breakdownType = carData?['breakdown_type'] as String? ?? 'Неизвестно';
    final repairCost = (carData?['repair_cost'] as num?)?.toDouble() ?? 0;
    final repairDays = carData?['repair_days'] as int? ?? 0;
    final repairEndTimeStr = carData?['repair_end_time'] as String?;
    DateTime? repairEndTime;
    if (repairEndTimeStr != null) {
      try {
        repairEndTime = DateTime.parse(repairEndTimeStr);
      } catch (e) {
        print('Error parsing repair end time: $e');
      }
    }

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Неисправная машина"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${carData?['brand'] ?? ''} ${carData?['model'] ?? ''}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text(
              'Тип поломки: $breakdownType',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 8),
            Text(
              'Стоимость ремонта: ${repairCost.toStringAsFixed(0)} ₸',
              style: TextStyle(fontSize: 14, color: Colors.orange, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Время ремонта: $repairDays дней',
              style: const TextStyle(fontSize: 14),
            ),
            if (repairEndTime != null) ...[
              const SizedBox(height: 8),
              Text(
                'Готовность: ${repairEndTime.day}.${repairEndTime.month}.${repairEndTime.year}',
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Отмена"),
          ),
          ElevatedButton(
            onPressed: () async {
              if (carId != null) {
                try {
                  // Deduct repair cost from total earnings
                  await FirebaseFirestore.instance.collection('admin_finance').doc('total').set({
                    'total_earnings': FieldValue.increment(-repairCost),
                  }, SetOptions(merge: true));

                  // Add transaction record
                  await FirebaseFirestore.instance.collection('admin_finance').doc('total').collection('transactions').add({
                    'type': 'expense',
                    'amount': repairCost,
                    'reason': 'Ремонт автомобиля: ${carData?['brand']} ${carData?['model']}',
                    'timestamp': FieldValue.serverTimestamp(),
                    'car_id': carId,
                  });

                  // Update car status to 'in_repair'
                  await FirebaseFirestore.instance.collection('cars').doc(carId).update({
                    'status': 'in_repair',
                  });

                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text("Автомобиль отправлен в ремонт. Списано ${repairCost.toStringAsFixed(0)} ₸")),
                    );
                    Navigator.pop(dialogContext);
                  }
                } catch (e) {
                  if (mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text("Ошибка: $e")),
                    );
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
            ),
            child: const Text("Отправить в ремонт", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _incidentCard(Map<String, dynamic> data) {
    IconData icon;
    Color iconColor;
    if (data['type'] == 'fuel') {
      icon = Icons.local_gas_station_outlined; iconColor = Colors.orange;
    } else if (data['type'] == 'verification') {
      icon = Icons.person_add_outlined; iconColor = Theme.of(context).colorScheme.primary;
    } else if (data['type'] == 'broken') {
      icon = Icons.build; iconColor = Colors.red;
    } else {
      icon = Icons.error_outline; iconColor = Colors.red;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: iconColor.withOpacity(0.1), shape: BoxShape.circle),
            child: Icon(icon, color: iconColor),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data['title'] ?? 'Внимание',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: Theme.of(context).colorScheme.onSurface),
                ),
                const SizedBox(height: 4),
                Text(
                  data['description'] ?? 'Описание',
                  style: TextStyle(color: Colors.grey, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      type: BottomNavigationBarType.fixed,
      selectedItemColor: Theme.of(context).colorScheme.primary,
      unselectedItemColor: Colors.grey,
      currentIndex: 0,
      onTap: (index) {
        if (index == 1) {
          Navigator.pushNamed(context, '/carfleet');
        } else if (index == 2) {
          Navigator.pushNamed(context, '/users');
        } else if (index == 3) {
          Navigator.pushNamed(context, '/admin-support');
        } else if (index == 4) {
          Navigator.pushNamed(context, '/admin-settings');
        }
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), label: "Главная"),
        BottomNavigationBarItem(icon: Icon(Icons.directions_car_filled_outlined), label: "Автопарк"),
        BottomNavigationBarItem(icon: Icon(Icons.people_outline), label: "Люди"),
        BottomNavigationBarItem(icon: Icon(Icons.support_agent_outlined), label: "Поддержка"),
        BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), label: "Настройки"),
      ],
    );
  }
}
