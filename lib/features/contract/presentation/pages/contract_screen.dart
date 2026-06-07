import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ContractScreen extends StatelessWidget {
  const ContractScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text(
          "ДОГОВОР",
          style: TextStyle(
            color: Colors.black, 
            fontWeight: FontWeight.bold, 
            letterSpacing: 1.5
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(
                    child: Text(
                      "ДОГОВОР АРЕНДЫ ТРАНСПОРТНОГО СРЕДСТВА\n(ПУБЛИЧНАЯ ОФЕРТА)",
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildSectionTitle("1. ПРЕДМЕТ ДОГОВОРА"),
                  _buildContractText(
                    "1.1. Арендодатель обязуется предоставлять Арендатору транспортные средства (далее – «Автомобиль») во временное владение и пользование без оказания услуг по управлению на условиях поминутной или часовой аренды.\n\n"
                    "1.2. Использование Автомобиля допускается исключительно в пределах разрешенных зон, указанных в мобильном приложении.\n\n"
                    "1.3. Принятие условий настоящего Договора (Акцепт) осуществляется путем нажатия кнопки «ПОДПИСАТЬ» в мобильном приложении."
                  ),
                  const SizedBox(height: 16),
                  _buildSectionTitle("2. ПРАВА И ОБЯЗАННОСТИ СТОРОН"),
                  _buildContractText(
                    "2.1. Арендатор обязан соблюдать Правила дорожного движения Республики Казахстан и условия эксплуатации Автомобиля.\n\n"
                    "2.2. Арендатор обязуется не передавать управление Автомобилем третьим лицам.\n\n"
                    "2.3. Арендодатель имеет право в одностороннем порядке изменять Тарифы, уведомив об этом Арендатора через приложение.\n\n"
                    "2.4. В случае совершения ДТП по вине Арендатора, последний несет ответственность в пределах суммы безусловной франшизы, если не застрахован по расширенному пакету."
                  ),
                  const SizedBox(height: 16),
                  _buildSectionTitle("3. СТОИМОСТЬ И ПОРЯДОК РАСЧЕТОВ"),
                  _buildContractText(
                    "3.1. Оплата осуществляется путем автоматического списания денежных средств с привязанной банковской карты Арендатора.\n\n"
                    "3.2. Стоимость аренды рассчитывается исходя из фактического времени использования Автомобиля и выбранного Тарифа."
                  ),
                  const SizedBox(height: 16),
                  _buildSectionTitle("4. ОТВЕТСТВЕННОСТЬ СТОРОН"),
                  _buildContractText(
                    "4.1. За курение в салоне Автомобиля предусмотрен штраф в размере 50 000 тенге.\n\n"
                    "4.2. Оставление Автомобиля вне разрешенной зоны парковки влечет штраф в размере 15 000 тенге плюс расходы на эвакуацию."
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
          
          _buildBottomAction(context),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
      ),
    );
  }

  Widget _buildContractText(String text) {
    return Text(
      text,
      textAlign: TextAlign.justify,
      style: TextStyle(
        fontSize: 14, 
        color: Colors.black.withOpacity(0.8), 
        height: 1.5
      ),
    );
  }

  Widget _buildBottomAction(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -5),
          )
        ],
      ),
      child: ElevatedButton(
        onPressed: () {
          _signContract(context);
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.primary,
          minimumSize: const Size(double.infinity, 60),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
        ),
        child: const Text(
          "ПОДПИСАТЬ",
          style: TextStyle(
            color: Colors.black, 
            fontSize: 18, 
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2
          ),
        ),
      ),
    );
  }

  Future<void> _signContract(BuildContext context) async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) return;

      await FirebaseFirestore.instance.collection('users').doc(userId).update({
        'hasSignedContract': true,
        'contractSignedAt': FieldValue.serverTimestamp(),
      });

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Договор успешно подписан!")),
        );
        Navigator.pushReplacementNamed(context, '/mainmap');
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Ошибка: $e")),
        );
      }
    }
  }
}
