import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class FinesScreen extends StatelessWidget {
  const FinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: const Text("Штрафы"),
        backgroundColor: Theme.of(context).colorScheme.surface,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.primary),
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('fines')
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text("Штрафов пока нет"),
            );
          }

          final fines = snapshot.data!.docs;

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: fines.length,
            itemBuilder: (context, index) {
              final fine = fines[index].data() as Map<String, dynamic>;
              final fineId = fines[index].id;
              final userId = fine['user_id'] as String?;
              final carName = fine['car_name'] as String? ?? 'Неизвестно';
              final reason = fine['reason'] as String? ?? 'Неизвестно';
              final amount = (fine['amount'] as num?)?.toDouble() ?? 0.0;
              final timestamp = fine['timestamp'] as Timestamp?;
              final status = fine['status'] as String? ?? 'unpaid';

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  title: Text(
                    carName,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        reason,
                        style: TextStyle(color: Colors.grey[700], fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${amount.toStringAsFixed(0)} ₸',
                        style: TextStyle(
                          color: status == 'paid' ? Colors.green : Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: status == 'paid' ? Colors.green.withOpacity(0.1) : Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      status == 'paid' ? 'Оплачен' : 'Не оплачен',
                      style: TextStyle(
                        color: status == 'paid' ? Colors.green : Colors.red,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  children: [
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: userId != null
                          ? FutureBuilder<DocumentSnapshot>(
                              future: FirebaseFirestore.instance.collection('users').doc(userId).get(),
                              builder: (context, userSnapshot) {
                                final userData = userSnapshot.data?.data() as Map<String, dynamic>?;
                                final userName = userData?['name'] as String? ?? 'Неизвестно';
                                return _buildFineDetails(context, userName, carName, timestamp, status, fineId, amount);
                              },
                            )
                          : _buildFineDetails(context, 'Неизвестно', carName, timestamp, status, fineId, amount),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFineDetails(BuildContext context, String userName, String carName, Timestamp? timestamp, String status, String fineId, double amount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDetailRow('Пользователь', userName),
        _buildDetailRow('Машина', carName),
        _buildDetailRow(
          'Дата и время',
          timestamp != null
              ? '${timestamp.toDate().day}.${timestamp.toDate().month}.${timestamp.toDate().year} ${timestamp.toDate().hour}:${timestamp.toDate().minute}'
              : 'Неизвестно',
        ),
        const SizedBox(height: 16),
        if (status == 'unpaid')
          ElevatedButton(
            onPressed: () => _payFine(context, fineId, amount),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              minimumSize: const Size(double.infinity, 40),
            ),
            child: const Text('Оплатить', style: TextStyle(color: Colors.white)),
          ),
      ],
    );
  }

  Future<void> _payFine(BuildContext context, String fineId, double amount) async {
    try {
      // Get finance document to deduct from admin income
      final financeDoc = await FirebaseFirestore.instance.collection('admin_finance').doc('total').get();
      if (!financeDoc.exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ошибка: данные о доходе не найдены'), backgroundColor: Colors.red),
        );
        return;
      }

      final financeData = financeDoc.data() as Map<String, dynamic>;
      final currentIncome = (financeData['total_earnings'] ?? 0).toDouble();

      // Check if admin has enough income
      if (currentIncome < amount) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Недостаточно средств в общем доходе. Требуется: $amount ₸, Доступно: ${currentIncome.toStringAsFixed(0)} ₸'), backgroundColor: Colors.red),
        );
        return;
      }

      // Deduct from admin income
      await FirebaseFirestore.instance.collection('admin_finance').doc('total').update({
        'total_earnings': FieldValue.increment(-amount),
      });

      // Add transaction record
      await FirebaseFirestore.instance.collection('admin_finance').doc('total').collection('transactions').add({
        'type': 'expense',
        'amount': amount,
        'reason': 'Оплата штрафа',
        'timestamp': FieldValue.serverTimestamp(),
        'fine_id': fineId,
      });

      // Update fine status
      await FirebaseFirestore.instance.collection('fines').doc(fineId).update({
        'status': 'paid',
        'paid_at': FieldValue.serverTimestamp(),
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Штраф оплачен из общего дохода. Списано: $amount ₸'), backgroundColor: Colors.green),
      );
    } catch (e) {
      print('Error paying fine: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка оплаты штрафа: $e'), backgroundColor: Colors.red),
      );
    }
  }
}
