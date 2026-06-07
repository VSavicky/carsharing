import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class VerificationWaitingScreen extends StatefulWidget {
  const VerificationWaitingScreen({super.key});

  @override
  State<VerificationWaitingScreen> createState() => _VerificationWaitingScreenState();
}

class _VerificationWaitingScreenState extends State<VerificationWaitingScreen> with SingleTickerProviderStateMixin {
  StreamSubscription<DocumentSnapshot>? _userSubscription;
  bool _isEmailVerified = false;
  
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _checkEmailVerification();
    _listenToUserChanges();
  }
  
  void _initAnimations() {
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.5, curve: Curves.elasticOut),
      ),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.2, 0.8, curve: Curves.easeOutCubic),
      ),
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _userSubscription?.cancel();
    super.dispose();
  }

  void _checkEmailVerification() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      user.reload().then((_) {
        if (mounted) {
          setState(() {
            _isEmailVerified = user.emailVerified;
          });
        }
      });
    }
  }

  void _listenToUserChanges() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _userSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) {
      if (!snapshot.exists || !mounted) return;

      final data = snapshot.data();
      final verificationStatus = data?['verification_status'];

      if (verificationStatus == 'rejected' && mounted) {
        final rejectionReason = data?['rejection_reason'] ?? 'Документы не прошли проверку';
        final rejectedDocs = data?['rejected_docs'] as Map<String, dynamic>? ?? {};
        Navigator.pushReplacementNamed(context, '/rejected', arguments: {
          'rejectionReason': rejectionReason,
          'rejectedDocs': rejectedDocs,
        });
      }
    });

    // Also listen to auth state changes for email verification
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null && user.emailVerified && mounted) {
        // Refresh user to get latest emailVerified status
        user.reload().then((_) {
          if (mounted && FirebaseAuth.instance.currentUser?.emailVerified == true) {
            setState(() {
              _isEmailVerified = true;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text("Email успешно подтвержден!"),
                backgroundColor: Colors.green,
              ),
            );
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Stack(
        children: [
          // Gradient background
          Container(
            height: MediaQuery.of(context).size.height * 0.45,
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
          ),
          
          // Main content
          SafeArea(
            child: userId == null 
                ? const Center(child: Text("Ошибка авторизации"))
                : StreamBuilder<DocumentSnapshot>(
                    stream: FirebaseFirestore.instance.collection('users').doc(userId).snapshots(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      
                      final data = snapshot.data?.data() as Map<String, dynamic>?;
                      final verificationStatus = data?['verification_status'];
                      final isApproved = verificationStatus == 'approved';
                      
                      return SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            children: [
                              const SizedBox(height: 50),
                              
                              // Animated header illustration
                              _buildAnimatedHeader(isApproved: isApproved),
                              
                              const SizedBox(height: 32),
                              
                              // Animated card
                              SlideTransition(
                                position: _slideAnimation,
                                child: FadeTransition(
                                  opacity: _fadeAnimation,
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(28),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.surface,
                                      borderRadius: BorderRadius.circular(28),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(isDark ? 0.3 : 0.08),
                                          blurRadius: 30,
                                          offset: const Offset(0, 10),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          isApproved ? "Документы проверены!" : "Проверяем документы",
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 26,
                                            fontWeight: FontWeight.bold,
                                            color: Theme.of(context).colorScheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          isApproved 
                                              ? "Вы можете перейти к договору"
                                              : "Нужно чуть больше времени.\nМы сообщим, как только закончим",
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                            fontSize: 15,
                                            height: 1.5,
                                          ),
                                        ),
                                        const SizedBox(height: 28),
                                        
                                        // Steps
                                        _buildStepItem(
                                          context,
                                          icon: Icons.credit_card_outlined,
                                          title: "Привязать карту",
                                          subtitle: "для оплаты поездок",
                                          onTap: () {
                                            Navigator.pushNamed(context, '/payment-methods');
                                          },
                                        ),
                                        _buildDivider(),
                                        _buildStepItem(
                                          context,
                                          icon: Icons.mail_outline,
                                          title: "Подтвердить email",
                                          subtitle: _isEmailVerified ? "Email подтвержден" : "отправить письмо подтверждения",
                                          subtitleColor: _isEmailVerified ? Colors.green : Colors.orange,
                                          trailing: _isEmailVerified 
                                              ? Container(
                                                  padding: const EdgeInsets.all(6),
                                                  decoration: BoxDecoration(
                                                    color: Colors.green.withOpacity(0.1),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(Icons.check, color: Colors.green, size: 18),
                                                ) 
                                              : null,
                                          onTap: () async {
                                            final user = FirebaseAuth.instance.currentUser;
                                            if (user != null && !user.emailVerified) {
                                              try {
                                                await user.sendEmailVerification();
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(
                                                      content: Text('Письмо подтверждения отправлено на ${user.email}'),
                                                      backgroundColor: Colors.green,
                                                    ),
                                                  );
                                                }
                                              } catch (e) {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(
                                                      content: Text('Ошибка отправки письма: $e'),
                                                      backgroundColor: Colors.red,
                                                    ),
                                                  );
                                                }
                                              }
                                            } else if (user?.emailVerified == true) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(
                                                    content: Text('Email уже подтвержден'),
                                                    backgroundColor: Colors.green,
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                        ),
                                        _buildDivider(),
                                        _buildStepItem(
                                          context,
                                          icon: Icons.confirmation_number_outlined,
                                          title: "Активировать промокод",
                                          subtitle: "на первую поездку",
                                          onTap: () {
                                            _showPromoCodeDialog(context);
                                          },
                                        ),
                                        _buildDivider(),
                                        _buildStepItem(
                                          context,
                                          icon: Icons.info_outline,
                                          title: "Подробнее о сервисе",
                                          onTap: () {
                                            _showAboutDialog(context);
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              
                              const SizedBox(height: 24),
                              
                              // Action button
                              if (isApproved)
                                FadeTransition(
                                  opacity: _fadeAnimation,
                                  child: SizedBox(
                                    width: double.infinity,
                                    height: 56,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        Navigator.pushReplacementNamed(context, '/contract');
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Theme.of(context).colorScheme.primary,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                      ),
                                      child: const Text(
                                        "Перейти к договору",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              
                              const SizedBox(height: 30),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildAnimatedHeader({required bool isApproved}) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Column(
          children: [
            Container(
              height: 100,
              width: 100,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  isApproved ? Icons.verified_rounded : Icons.hourglass_top_rounded,
                  size: 50,
                  color: isApproved ? Colors.green : Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Qent',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildDivider() {
    return Divider(
      color: Theme.of(context).colorScheme.outlineVariant,
      height: 1,
      indent: 56,
      endIndent: 0,
    );
  }

  Widget _buildStepItem(BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    Color? subtitleColor,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon, 
                  color: Theme.of(context).colorScheme.primary, 
                  size: 22,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title, 
                      style: TextStyle(
                        fontWeight: FontWeight.w600, 
                        fontSize: 16, 
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle, 
                        style: TextStyle(
                          color: subtitleColor ?? Theme.of(context).colorScheme.onSurfaceVariant, 
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              trailing ?? Icon(
                Icons.arrow_forward_ios_rounded, 
                size: 16, 
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPromoCodeDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Активировать промокод'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Введите промокод',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () async {
              final promoCode = controller.text.trim();
              if (promoCode.isEmpty) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Введите промокод'), backgroundColor: Colors.red),
                );
                return;
              }

              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                try {
                  // Add 1000 bonuses to user
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(user.uid)
                      .update({
                    'bonuses': FieldValue.increment(1000),
                  });

                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Промокод активирован! +1000 бонусов'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Ошибка активации: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              }
            },
            child: const Text('Активировать'),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('О сервисе Qent'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Qent - сервис каршеринга',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 16),
              Text(
                'Мы предоставляем удобный и быстрый способ аренды автомобилей в городе. '
                'Наша цель - сделать передвижение по городу доступным и комфортным для каждого.',
                style: TextStyle(fontSize: 14, height: 1.5),
              ),
              SizedBox(height: 16),
              Text(
                'Преимущества:',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• Быстрая аренда через приложение', style: TextStyle(fontSize: 14)),
              Text('• Большой автопарк разных классов', style: TextStyle(fontSize: 14)),
              Text('• Гибкая система тарифов', style: TextStyle(fontSize: 14)),
              Text('• Бонусная программа для постоянных клиентов', style: TextStyle(fontSize: 14)),
              Text('• Полное страхование', style: TextStyle(fontSize: 14)),
              SizedBox(height: 16),
              Text(
                'Как это работает:',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('1. Зарегистрируйтесь в приложении', style: TextStyle(fontSize: 14)),
              Text('2. Пройдите верификацию документов', style: TextStyle(fontSize: 14)),
              Text('3. Выберите автомобиль на карте', style: TextStyle(fontSize: 14)),
              Text('4. Забронируйте и начинайте поездку', style: TextStyle(fontSize: 14)),
              SizedBox(height: 16),
              Text(
                'Поддержка:',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('По всем вопросам обращайтесь:', style: TextStyle(fontSize: 14)),
              Text('support@qent.ru', style: TextStyle(fontSize: 14, color: Colors.blue)),
              Text('+7 (XXX) XXX-XX-XX', style: TextStyle(fontSize: 14)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }
}
