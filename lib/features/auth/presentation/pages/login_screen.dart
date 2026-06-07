import 'dart:async';

import 'package:flutter/material.dart';

import 'package:firebase_auth/firebase_auth.dart';

import 'package:google_sign_in/google_sign_in.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carsharing/core/services/notification_service.dart';
import 'package:carsharing/l10n/app_localizations.dart';



class LoginScreen extends StatefulWidget {

  const LoginScreen({super.key});



  @override

  State<LoginScreen> createState() => _LoginScreenState();

}



class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {

  final _auth = FirebaseAuth.instance;

  final _emailController = TextEditingController();

  final _passwordController = TextEditingController();

  bool _isPasswordVisible = false;

  bool _isLoading = false;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _scaleAnimation;



  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );

    // Fade animation for the entire card
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.2, 0.8, curve: Curves.easeOut),
      ),
    );

    // Slide animation for the card
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.2, 0.8, curve: Curves.easeOutCubic),
      ),
    );

    // Scale animation for logo
    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.6, curve: Curves.elasticOut),
      ),
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _saveUserToFirestore(User user) async {

    final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();

    if (!userDoc.exists) {

      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({

        'uid': user.uid,

        'name': user.displayName ?? 'User',

        'email': user.email,

        'createdAt': FieldValue.serverTimestamp(),

        'role': 'user',

      });

    }

  }



  Future<void> _signInWithEmail() async {

    setState(() => _isLoading = true);

    try {

      await _auth.signInWithEmailAndPassword(

        email: _emailController.text.trim(),

        password: _passwordController.text.trim(),

      );

      if (mounted) {

        final user = _auth.currentUser;

        if (user != null) {
          // Save FCM token after login
          await NotificationService().initialize();

          final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();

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

    } catch (e) {

      if (mounted) {

        ScaffoldMessenger.of(context).showSnackBar(

          SnackBar(content: Text("${context.tr('auth.login_error')}: $e")),

        );

      }

    } finally {

      if (mounted) {

        setState(() => _isLoading = false);

      }

    }

  }



  Future<void> _signInWithGoogle() async {

    setState(() => _isLoading = true);

    try {

      await GoogleSignIn().signOut();

      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn()

          .timeout(const Duration(seconds: 30), onTimeout: () {

        throw Exception("Время ожидания истекло. Проверьте SHA-1 в Firebase Console.");

      });



      if (googleUser == null) {

        if (mounted) {

          ScaffoldMessenger.of(context).showSnackBar(

            SnackBar(content: Text(context.tr('auth.login_error'))),

          );

        }

        return;

      }



      final GoogleSignInAuthentication? googleAuth = await googleUser.authentication;



      if (googleAuth?.accessToken == null || googleAuth?.idToken == null) {

        throw Exception("Не удалось получить токены авторизации");

      }



      final credential = GoogleAuthProvider.credential(

        accessToken: googleAuth!.accessToken,

        idToken: googleAuth.idToken,

      );



      await _auth.signInWithCredential(credential);



      final user = _auth.currentUser;

      if (user != null) {

        try {

          await _saveUserToFirestore(user);

        } catch (firestoreError) {

          print('Firestore error: $firestoreError');

        }

      }



      if (mounted) {

        if (user != null) {

          final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();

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

    } catch (e) {

      if (mounted) {

        ScaffoldMessenger.of(context).showSnackBar(

          SnackBar(content: Text("${context.tr('error')}: $e")),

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
    print('LoginScreen build called');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Stack(
        children: [
          // Decorative gradient background
          Container(
            height: MediaQuery.of(context).size.height * 0.4,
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
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  children: [
                    const SizedBox(height: 40),
                    
                    // Logo section
                    _buildLogoSection(),
                    
                    const SizedBox(height: 40),
                    
                    // Login card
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header
                          Text(
                            context.tr('auth.login'),
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.tr('auth.password_required'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 32),
                          
                          // Email field
                          _buildModernTextField(
                            controller: _emailController,
                            label: context.tr('auth.email'),
                            hint: context.tr('auth.email_required'),
                            icon: Icons.alternate_email_rounded,
                          ),
                          
                          const SizedBox(height: 20),
                          
                          // Password field
                          _buildModernTextField(
                            controller: _passwordController,
                            label: context.tr('auth.password'),
                            hint: context.tr('auth.password_required'),
                            icon: Icons.lock_outline_rounded,
                            isPassword: true,
                          ),
                          
                          // Forgot password
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () {},
                              child: Text(
                                context.tr('auth.forgot_password'),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                          
                          const SizedBox(height: 8),
                          
                          // Login button
                          _buildLoginButton(),
                          
                          const SizedBox(height: 24),
                          
                          // Divider
                          _buildDivider(),
                          
                          const SizedBox(height: 24),
                          
                          // Social login
                          _buildSocialLoginButtons(),
                        ],
                      ),
                    ),
                  ),
                ),
                    
                    const SizedBox(height: 28),
                    
                    // Register link
                    GestureDetector(
                      onTap: () => Navigator.pushNamed(context, '/register'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              context.tr('auth.no_account'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              context.tr('auth.create_account'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildLogoSection() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Column(
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.asset(
                  'assets/icons/Logo.png',
                  fit: BoxFit.contain,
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
            const SizedBox(height: 4),
            Text(
              context.tr('app_title'),
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withOpacity(0.85),
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildModernTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool isPassword = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: TextField(
            controller: controller,
            obscureText: isPassword && !_isPasswordVisible,
            style: TextStyle(
              fontSize: 16,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.6),
              ),
              prefixIcon: Icon(
                icon,
                color: Theme.of(context).colorScheme.primary,
                size: 22,
              ),
              suffixIcon: isPassword
                  ? IconButton(
                      icon: Icon(
                        _isPasswordVisible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        size: 22,
                      ),
                      onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            ),
          ),
        ),
      ],
    );
  }
  
  Widget _buildLoginButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _signInWithEmail,
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.primary,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isLoading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              )
            : Text(
                context.tr('auth.login'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
  
  Widget _buildDivider() {
    return Row(
      children: [
        Expanded(
          child: Divider(
            color: Theme.of(context).colorScheme.outlineVariant,
            thickness: 1,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            context.tr('auth.or_continue_with'),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ),
        Expanded(
          child: Divider(
            color: Theme.of(context).colorScheme.outlineVariant,
            thickness: 1,
          ),
        ),
      ],
    );
  }
  
  Widget _buildSocialLoginButtons() {
    return Row(
      children: [
        Expanded(
          child: _SocialLoginButton(
            icon: 'assets/icons/google_logo.png',
            label: context.tr('auth.google'),
            onPressed: _isLoading ? null : _signInWithGoogle,
            hasAsset: false,
            fallbackIcon: Icons.g_mobiledata_rounded,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _SocialLoginButton(
            icon: 'assets/icons/apple_logo.png',
            label: "Apple",
            onPressed: () {},
            hasAsset: false,
            fallbackIcon: Icons.apple_rounded,
          ),
        ),
      ],
    );
  }
}

// Social login button widget
class _SocialLoginButton extends StatelessWidget {
  final String icon;
  final String label;
  final VoidCallback? onPressed;
  final bool hasAsset;
  final IconData fallbackIcon;

  const _SocialLoginButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.hasAsset,
    required this.fallbackIcon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: isDark ? Theme.of(context).colorScheme.surfaceContainerHighest : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                fallbackIcon,
                size: 28,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

