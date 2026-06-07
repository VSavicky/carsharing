import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carsharing/core/services/notification_service.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  
  bool _isPasswordVisible = false;
  bool _isAgreed = false;
  bool _isLoading = false;

  Future<void> _saveUserToFirestore(User user, String name) async {
    await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
      'uid': user.uid,
      'name': name,
      'email': user.email,
      'createdAt': FieldValue.serverTimestamp(),
      'role': 'user',
      'bonuses': 500,
      'bonus_history': [
        {
          'amount': 500,
          'reason': 'Регистрация',
          'timestamp': DateTime.now().toIso8601String(),
        }
      ],
    });
  }

  Future<void> _handleRegister() async {
    if (!_isAgreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Примите условия соглашения")),
      );
      return;
    }

    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Введите имя")),
      );
      return;
    }

    if (_emailController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Введите email")),
      );
      return;
    }

    if (_passwordController.text.trim().length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Пароль должен содержать минимум 6 символов")),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      UserCredential credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      if (credential.user != null) {
        await credential.user!.updateDisplayName(_nameController.text.trim());
        await _saveUserToFirestore(credential.user!, _nameController.text.trim());
        // Save FCM token after registration
        await NotificationService().initialize();
      }

      if (mounted) {
        if (credential.user != null) {
          final userDoc = await FirebaseFirestore.instance.collection('users').doc(credential.user!.uid).get();

          if (!userDoc.exists) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Ошибка: данные пользователя не сохранены")),
            );
            return;
          }

          final role = userDoc.data()?['role'] ?? 'user';
          final documentUrls = userDoc.data()?['documentUrls'];
          final verificationStatus = userDoc.data()?['verification_status'];
          final hasSignedContract = userDoc.data()?['hasSignedContract'] ?? false;
          
          if (role == 'admin') {
            Navigator.pushReplacementNamed(context, '/admin');
          } else {
            if (verificationStatus == 'rejected') {
              final rejectionReason = userDoc.data()?['rejection_reason'] ?? 'Документы не прошли проверку';
              final rejectedDocs = userDoc.data()?['rejected_docs'] as Map<String, dynamic>? ?? {};
              Navigator.pushReplacementNamed(context, '/rejected', arguments: {
                'rejectionReason': rejectionReason,
                'rejectedDocs': rejectedDocs,
              });
            } else if (documentUrls == null || documentUrls['passport_front'] == null) {
              Navigator.pushReplacementNamed(context, '/identity', arguments: 'front');
            } else if (documentUrls['passport_back'] == null) {
              Navigator.pushReplacementNamed(context, '/identity', arguments: 'back');
            } else if (documentUrls['selfie'] == null) {
              Navigator.pushReplacementNamed(context, '/selfie');
            } else if (documentUrls['license_front'] == null) {
              Navigator.pushReplacementNamed(context, '/licensefront');
            } else if (documentUrls['license_back'] == null) {
              Navigator.pushReplacementNamed(context, '/licenseback');
            } else {
              if (verificationStatus == 'pending') {
                Navigator.pushReplacementNamed(context, '/waiting');
              } else if (!hasSignedContract) {
                Navigator.pushReplacementNamed(context, '/contract');
              } else {
                Navigator.pushReplacementNamed(context, '/mainmap');
              }
            }
          }
        }
      }
    } on FirebaseAuthException catch (e) {
      String errorMessage = "Ошибка регистрации";
      switch (e.code) {
        case 'email-already-in-use':
          errorMessage = "Этот email уже зарегистрирован";
          break;
        case 'invalid-email':
          errorMessage = "Неверный формат email";
          break;
        case 'weak-password':
          errorMessage = "Слишком слабый пароль (минимум 6 символов)";
          break;
        case 'operation-not-allowed':
          errorMessage = "Регистрация через email/пароль отключена";
          break;
        case 'user-not-found':
          errorMessage = "Пользователь не найден";
          break;
        case 'wrong-password':
          errorMessage = "Неверный пароль";
          break;
        default:
          errorMessage = e.message ?? "Неизвестная ошибка";
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Ошибка: $e")),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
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
              const SizedBox(height: 30),
              
              // Logo and App Name
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          'assets/icons/Logo.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Qent',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              
              const Text("Создать аккаунт", 
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text("Присоединяйтесь и начните арендовать автомобили уже сегодня.", 
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 16)),
              const SizedBox(height: 32),

              _buildFieldLabel("Имя и Фамилия"),
              _buildTextField(_nameController, "Введите ваше имя", Icons.person_outline),
              
              const SizedBox(height: 20),
              _buildFieldLabel("Email или Телефон"),
              _buildTextField(_emailController, "Введите email или телефон", Icons.mail_outline),
              
              const SizedBox(height: 20),
              _buildFieldLabel("Пароль"),
              _buildPasswordField(),

              const SizedBox(height: 20),
              _buildAgreementCheckbox(),

              const SizedBox(height: 32),
              _buildRegisterButton(),

              const SizedBox(height: 40),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hint, IconData icon) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
    );
  }

  Widget _buildPasswordField() {
    return TextField(
      controller: _passwordController,
      obscureText: !_isPasswordVisible,
      decoration: InputDecoration(
        hintText: "Придумайте пароль",
        prefixIcon: Icon(Icons.lock_outline, color: Theme.of(context).colorScheme.onSurfaceVariant),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        suffixIcon: IconButton(
          icon: Icon(_isPasswordVisible ? Icons.visibility : Icons.visibility_off),
          onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
        ),
      ),
    );
  }

  Widget _buildAgreementCheckbox() {
    return Row(
      children: [
        Checkbox(
          value: _isAgreed,
          activeColor: Theme.of(context).colorScheme.primary,
          onChanged: (v) => setState(() => _isAgreed = v!),
        ),
        Expanded(
          child: Text("Я соглашаюсь с Условиями использования и Политикой конфиденциальности",
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      ],
    );
  }

  Widget _buildRegisterButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _handleRegister,
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: _isLoading 
          ? const CircularProgressIndicator(color: Colors.white)
          : const Text("Зарегистрироваться", style: TextStyle(color: Colors.white, fontSize: 18)),
      ),
    );
  }

  Widget _buildFooter() {
    return Center(
      child: InkWell(
        onTap: () => Navigator.pushNamed(context, '/login'),
        child: RichText(
          text: TextSpan(
            text: "Уже есть аккаунт? ",
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            children: [
              TextSpan(text: "Войти", style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}
