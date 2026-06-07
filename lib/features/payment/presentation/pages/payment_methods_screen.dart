import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({super.key});

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  final _cardNumberController = TextEditingController();
  final _expiryController = TextEditingController();
  final _cvvController = TextEditingController();
  final _cardHolderController = TextEditingController();
  bool _isDefault = false;
  String? _cardType;
  bool _showAddForm = false;
  List<Map<String, dynamic>> _paymentMethods = [];

  @override
  void initState() {
    super.initState();
    _cardNumberController.addListener(_detectCardType);
    _loadPaymentMethods();
  }

  @override
  void dispose() {
    _cardNumberController.removeListener(_detectCardType);
    _cardNumberController.dispose();
    _expiryController.dispose();
    _cvvController.dispose();
    _cardHolderController.dispose();
    super.dispose();
  }

  Future<void> _loadPaymentMethods() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('payment_methods')
        .get();

    setState(() {
      _paymentMethods = snapshot.docs.map((doc) => doc.data()).toList();
    });
  }

  void _detectCardType() {
    final number = _cardNumberController.text.replaceAll(' ', '');
    if (number.length >= 1) {
      final firstDigit = number[0];
      if (firstDigit == '4') {
        setState(() {
          _cardType = 'Visa';
        });
      } else if (firstDigit == '5') {
        setState(() {
          _cardType = 'MasterCard';
        });
      } else {
        setState(() {
          _cardType = null;
        });
      }
    } else {
      setState(() {
        _cardType = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: const Text('Способы оплаты'),
        backgroundColor: Theme.of(context).colorScheme.surface,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.primary),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_showAddForm) ...[
              const Text(
                'Ваши карты',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              if (_paymentMethods.isEmpty)
                Center(
                  child: Column(
                    children: [
                      Icon(Icons.credit_card, size: 64, color: Colors.grey.shade300),
                      const SizedBox(height: 16),
                      Text(
                        'У вас нет привязанных карт',
                        style: TextStyle(color: Colors.grey, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Добавьте карту для бронирования',
                        style: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                      ),
                    ],
                  ),
                )
              else
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _paymentMethods.length,
                  itemBuilder: (context, index) {
                    final card = _paymentMethods[index];
                    return _buildPaymentCard(card);
                  },
                ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      _showAddForm = true;
                    });
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить новую карту'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _showAddForm = false;
                        _clearForm();
                      });
                    },
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Новая карта',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Card number
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _cardNumberController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      _CardNumberFormatter(),
                    ],
                    maxLength: 19,
                    decoration: InputDecoration(
                      labelText: 'Номер карты',
                      hintText: '0000 0000 0000 0000',
                      prefixIcon: const Icon(Icons.credit_card),
                      counterText: '',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  if (_cardType != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _cardType!,
                        style: TextStyle(
                          color: _cardType == 'Visa' ? Colors.blue : Colors.orange,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // Expiry date
              TextField(
                controller: _expiryController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  _ExpiryDateFormatter(),
                ],
                maxLength: 5,
                decoration: InputDecoration(
                  labelText: 'Срок действия',
                  hintText: 'MM/YY',
                  prefixIcon: const Icon(Icons.calendar_today),
                  counterText: '',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),

              // CVV
              TextField(
                controller: _cvvController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'CVV',
                  hintText: '000',
                  prefixIcon: const Icon(Icons.lock),
                  counterText: '',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),

              // Card holder name
              TextField(
                controller: _cardHolderController,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Имя владельца',
                  hintText: 'IVAN IVANOV',
                  prefixIcon: const Icon(Icons.person),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 24),

              // Default card checkbox
              SwitchListTile(
                title: const Text('Сделать картой по умолчанию'),
                subtitle: const Text('Эта карта будет использоваться для оплаты по умолчанию'),
                value: _isDefault,
                onChanged: (value) {
                  setState(() {
                    _isDefault = value;
                  });
                },
              ),
              const SizedBox(height: 32),

              // Add card button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _addCard,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text(
                    'Добавить карту',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentCard(Map<String, dynamic> card) {
    final cardNumber = card['card_number'] ?? '';
    final maskedNumber = cardNumber.length > 4
        ? '**** **** **** ${cardNumber.substring(cardNumber.length - 4)}'
        : cardNumber;
    final expiry = card['expiry'] ?? '';
    final cardType = card['card_type'] ?? '';
    final isDefault = card['is_default'] ?? false;

    return GestureDetector(
      onTap: () => _setDefaultCard(card),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2C2C2C) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDefault ? Theme.of(context).colorScheme.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.credit_card, size: 32),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    maskedNumber,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Срок: $expiry',
                          style: TextStyle(color: Colors.grey, fontSize: 14),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (cardType.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          '•',
                          style: TextStyle(color: Colors.grey, fontSize: 14),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            cardType,
                            style: TextStyle(
                              color: cardType == 'Visa' ? Colors.blue : Colors.orange,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (!isDefault)
              Icon(
                Icons.radio_button_unchecked,
                color: Colors.grey,
              ),
            if (isDefault)
              Icon(
                Icons.check_circle,
                color: Theme.of(context).colorScheme.primary,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _setDefaultCard(Map<String, dynamic> card) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // Remove default from all cards
      final methods = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('payment_methods')
          .get();

      for (var doc in methods.docs) {
        await doc.reference.update({'is_default': false});
      }

      // Set this card as default
      final cardDoc = methods.docs.firstWhere(
        (doc) => doc.data()['card_number'] == card['card_number'],
      );
      await cardDoc.reference.update({'is_default': true});

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Карта установлена по умолчанию')),
      );

      await _loadPaymentMethods();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка: $e')),
      );
    }
  }

  void _clearForm() {
    _cardNumberController.clear();
    _expiryController.clear();
    _cvvController.clear();
    _cardHolderController.clear();
    _isDefault = false;
    _cardType = null;
  }

  Future<void> _addCard() async {
    if (_cardNumberController.text.isEmpty ||
        _expiryController.text.isEmpty ||
        _cvvController.text.isEmpty ||
        _cardHolderController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Заполните все поля')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Необходима авторизация')),
      );
      return;
    }

    try {
      // If this is set as default, remove default from other cards
      if (_isDefault) {
        final methods = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('payment_methods')
            .where('is_default', isEqualTo: true)
            .get();

        for (var doc in methods.docs) {
          await doc.reference.update({'is_default': false});
        }
      }

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('payment_methods')
          .add({
        'card_number': _cardNumberController.text.replaceAll(' ', ''),
        'expiry': _expiryController.text,
        'cvv': _cvvController.text,
        'card_holder': _cardHolderController.text.toUpperCase(),
        'card_type': _cardType ?? 'Unknown',
        'is_default': _isDefault,
        'created_at': FieldValue.serverTimestamp(),
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Карта успешно добавлена')),
      );

      setState(() {
        _showAddForm = false;
        _clearForm();
      });

      await _loadPaymentMethods();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка добавления карты: $e')),
      );
    }
  }
}

class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text.replaceAll(' ', '');
    if (text.length > 16) {
      text = text.substring(0, 16);
    }

    var formatted = '';
    for (var i = 0; i < text.length; i++) {
      if (i > 0 && i % 4 == 0) {
        formatted += ' ';
      }
      formatted += text[i];
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class _ExpiryDateFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text.replaceAll('/', '');
    if (text.length > 4) {
      text = text.substring(0, 4);
    }

    var formatted = '';
    for (var i = 0; i < text.length; i++) {
      if (i == 2) {
        formatted += '/';
      }
      formatted += text[i];
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
