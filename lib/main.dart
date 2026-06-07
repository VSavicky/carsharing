import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:carsharing/core/theme/theme_provider.dart';
import 'package:carsharing/core/providers/locale_provider.dart';
import 'package:carsharing/l10n/app_localizations.dart';
import 'package:carsharing/features/auth/presentation/pages/login_screen.dart';
import 'package:carsharing/features/auth/presentation/pages/onboarding_screen.dart';
import 'package:carsharing/features/map/presentation/pages/main_map_screen.dart';
import 'package:carsharing/features/map/presentation/pages/trip_navigator_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/admin_panel_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/admin_profile_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/admin_settings_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/admin_support_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/add_news_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/manage_news_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/car_fleet_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/add_car_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/car_detail_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/user_verification_screen.dart';
import 'package:carsharing/features/booking/presentation/pages/booking_screen.dart';
import 'package:carsharing/features/booking/presentation/pages/booking_history_screen.dart';
import 'package:carsharing/features/payment/presentation/pages/payment_methods_screen.dart';
import 'package:carsharing/features/profile/presentation/pages/profile_screen.dart';
import 'package:carsharing/features/news/presentation/pages/news_screen.dart';
import 'package:carsharing/features/support/presentation/pages/support_screen.dart';
import 'package:carsharing/features/verification/presentation/pages/identity_upload_screen.dart';
import 'package:carsharing/features/verification/presentation/pages/photo_preview_screen.dart';
import 'package:carsharing/features/verification/presentation/pages/selfie_with_document_screen.dart';
import 'package:carsharing/features/verification/presentation/pages/driver_license_upload_screen.dart';
import 'package:carsharing/features/verification/presentation/pages/verification_waiting_screen.dart';
import 'package:carsharing/features/verification/presentation/pages/verification_rejected_screen.dart';
import 'package:carsharing/features/contract/presentation/pages/contract_screen.dart';
import 'package:carsharing/features/settings/presentation/pages/settings_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/users_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/user_detail_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/photo_viewer_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/user_bookings_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/zones_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/fines_screen.dart';
import 'package:carsharing/features/admin/presentation/pages/reports_screen.dart';
import 'package:carsharing/features/bonus/presentation/pages/bonus_history_screen.dart';
import 'package:carsharing/features/auth/presentation/pages/registration_screen.dart';
import 'package:carsharing/core/services/notification_service.dart';
import 'package:carsharing/features/profile/presentation/pages/about_screen.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  // Initialize NotificationService after first frame to avoid splash screen freeze
  WidgetsBinding.instance.addPostFrameCallback((_) {
    NotificationService().initialize();
  });
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: Consumer2<ThemeProvider, LocaleProvider>(
        builder: (context, themeProvider, localeProvider, child) {
          return MaterialApp(
            title: 'Qent',
            debugShowCheckedModeBanner: false,
            theme: themeProvider.getTheme(),
            locale: localeProvider.locale,
            supportedLocales: LocaleProvider.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            home: const AuthWrapper(),
            routes: {
              '/login': (context) => const LoginScreen(),
              '/register': (context) => const RegistrationScreen(),
              '/mainmap': (context) => const MainMapScreen(),
              '/onboarding': (context) => const OnboardingScreen(),
              '/admin': (context) => const AdminPanelScreen(),
              '/fines': (context) => const FinesScreen(),
              '/reports': (context) => const ReportsScreen(),
              '/profile': (context) => const ProfileScreen(),
              '/admin-profile': (context) => const AdminProfileScreen(),
              '/admin-settings': (context) => const AdminSettingsScreen(),
              '/admin-support': (context) => const AdminSupportScreen(),
              '/add-news': (context) => const AddNewsScreen(),
              '/manage-news': (context) => const ManageNewsScreen(),
              '/carfleet': (context) => const CarFleetScreen(),
              '/addcar': (context) => const AddCarScreen(),
              '/editcar': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                return AddCarScreen(
                  carId: args['carId'] as String,
                  carData: args['carData'] as Map<String, dynamic>,
                );
              },
              '/cardetail': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                return CarDetailScreen(
                  carId: args['carId'] as String,
                  carData: args['carData'] as Map<String, dynamic>,
                );
              },
              '/booking': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                return BookingScreen(
                  carId: args['carId'] as String,
                  carData: args['carData'] as Map<String, dynamic>,
                );
              },
              '/payment-methods': (context) => const PaymentMethodsScreen(),
              '/booking-history': (context) => const BookingHistoryScreen(),
              '/news': (context) => const NewsScreen(),
              '/support': (context) => const SupportScreen(),
              '/about': (context) => const AboutScreen(),
              '/identity': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as String?;
                return IdentityUploadScreen(documentSide: args ?? 'front');
              },
              '/photopreview': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, String>;
                return PhotoPreviewScreen(
                  imagePath: args['imagePath']!,
                  documentSide: args['documentSide']!,
                );
              },
              '/selfie': (context) => const SelfieWithDocumentScreen(),
              '/licensefront': (context) => const DriverLicenseUploadScreen(documentSide: 'front'),
              '/licenseback': (context) => const DriverLicenseUploadScreen(documentSide: 'back'),
              '/waiting': (context) => const VerificationWaitingScreen(),
              '/userverification': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                return UserVerificationScreen(
                  userId: args['userId'] as String,
                  userName: args['userName'] as String,
                  userEmail: args['userEmail'] as String,
                );
              },
              '/rejected': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                final rejectedDocs = args['rejectedDocs'] as Map<String, dynamic>;
                return VerificationRejectedScreen(
                  rejectionReason: args['rejectionReason'] as String,
                  rejectedDocs: rejectedDocs.map((key, value) => MapEntry(key, value as bool)),
                );
              },
              '/contract': (context) => const ContractScreen(),
              '/settings': (context) => const SettingsScreen(),
              '/users': (context) => const UsersScreen(),
              '/userdetail': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                return UserDetailScreen(
                  userId: args['userId'] as String,
                  userName: args['userName'] as String,
                  userEmail: args['userEmail'] as String,
                );
              },
              '/photoviewer': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                return PhotoViewerScreen(
                  imageUrl: args['imageUrl'] as String,
                  title: args['title'] as String,
                );
              },
              '/userbookings': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                return UserBookingsScreen(userId: args['userId'] as String);
              },
              '/zones': (context) => const ZonesScreen(),
              '/bonushistory': (context) => const BonusHistoryScreen(),
              '/tripnavigator': (context) {
                final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>;
                return TripNavigatorScreen(
                  carData: args['carData'] as Map<String, dynamic>,
                  carId: args['carId'] as String,
                  pricePerMinute: args['pricePerMinute'] as double,
                  hasInsurance: args['hasInsurance'] as bool,
                  insuranceCostPerMinute: args['insuranceCostPerMinute'] as double,
                );
              },
            },
          );
        },
      ),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  StreamSubscription<DocumentSnapshot>? _userSubscription;

  @override
  void initState() {
    super.initState();
    _listenToUserBlockStatus();
  }

  @override
  void dispose() {
    _userSubscription?.cancel();
    super.dispose();
  }

  Future<bool> _shouldShowOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool('onboarding_completed') ?? false);
  }

  void _listenToUserBlockStatus() {
    final user = FirebaseAuth.instance.currentUser;
    print('Прослушивание блокировки для пользователя: ${user?.uid}');
    if (user != null) {
      _userSubscription = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots()
          .listen((snapshot) {
        print('Snapshot received, exists: ${snapshot.exists}, mounted: $mounted');
        if (snapshot.exists && mounted) {
          final data = snapshot.data();
          final isBlocked = data?['is_blocked'] ?? false;
          print('is_blocked: $isBlocked');
          if (isBlocked) {
            print('Пользователь заблокирован, выполняем выход');
            _userSubscription?.cancel();
            FirebaseAuth.instance.signOut();
            if (mounted) {
              Navigator.pushReplacementNamed(context, '/login');
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Ваш аккаунт был заблокирован администратором"),
                  backgroundColor: Colors.red,
                ),
              );
            }
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        print('AuthWrapper: ConnectionState: ${snapshot.connectionState}, HasData: ${snapshot.hasData}, User: ${snapshot.data?.uid}');
        
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (!snapshot.hasData) {
          print('AuthWrapper: No user data, checking onboarding');
          return FutureBuilder<bool>(
            future: _shouldShowOnboarding(),
            builder: (context, onboardingSnapshot) {
              if (onboardingSnapshot.connectionState == ConnectionState.waiting) {
                return const Scaffold(body: Center(child: CircularProgressIndicator()));
              }
              if (onboardingSnapshot.data == true) {
                return const OnboardingScreen();
              }
              return const LoginScreen();
            },
          );
        }
        print('AuthWrapper: User authenticated, showing RentalCheckWrapper');
        return const RentalCheckWrapper();
      },
    );
  }
}

class RentalCheckWrapper extends StatefulWidget {
  const RentalCheckWrapper({super.key});

  @override
  State<RentalCheckWrapper> createState() => _RentalCheckWrapperState();
}

class _RentalCheckWrapperState extends State<RentalCheckWrapper> {
  bool _isChecking = false;
  bool _isAdmin = false;
  bool _isLoading = true;
  String? _verificationStatus;
  Map<String, dynamic>? _documentUrls;
  bool? _hasSignedContract;
  StreamSubscription<DocumentSnapshot>? _userSubscription;

  @override
  void initState() {
    super.initState();
    _checkUserRole();
    _checkActiveRental();
    _checkVerificationStatus();
    _listenToUserChanges();
  }

  @override
  void dispose() {
    _userSubscription?.cancel();
    super.dispose();
  }

  Future<void> _checkUserRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (doc.exists && mounted) {
          final role = doc.data()?['role'] ?? 'user';
          setState(() {
            _isAdmin = role == 'admin';
            _isLoading = false;
          });
        }
      } catch (e) {
        print('Error checking user role: $e');
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } else {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _checkVerificationStatus() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (userDoc.exists && mounted) {
        final data = userDoc.data();
        setState(() {
          _verificationStatus = data?['verification_status'];
          _documentUrls = data?['documentUrls'] as Map<String, dynamic>?;
          _hasSignedContract = data?['hasSignedContract'] ?? false;
        });
      }
    } catch (e) {
      print('Error checking verification status: $e');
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
      final documentUrls = data?['documentUrls'] as Map<String, dynamic>?;
      final hasSignedContract = data?['hasSignedContract'] ?? false;

      setState(() {
        _verificationStatus = verificationStatus;
        _documentUrls = documentUrls;
        _hasSignedContract = hasSignedContract;
      });

      // Check if status changed to rejected
      if (verificationStatus == 'rejected' && mounted) {
        final rejectionReason = data?['rejection_reason'] ?? 'Документы не прошли проверку';
        final rejectedDocs = data?['rejected_docs'] as Map<String, dynamic>? ?? {};
        Navigator.pushReplacementNamed(context, '/rejected', arguments: {
          'rejectionReason': rejectionReason,
          'rejectedDocs': rejectedDocs,
        });
      }
    });
  }

  Future<void> _checkActiveRental() async {
    if (_isChecking) return;
    _isChecking = true;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final carSnapshot = await FirebaseFirestore.instance
        .collection('cars')
        .where('rented_by', isEqualTo: user.uid)
        .where('status', isEqualTo: 'rented')
        .limit(1)
        .get();

    if (carSnapshot.docs.isNotEmpty && mounted) {
      final car = carSnapshot.docs.first;
      final carData = car.data();
      
      final bool hasInsurance = carData['has_insurance'] ?? false;
      final double pricePerMinute = (carData['price_rent'] ?? 12).toDouble();
      final double insuranceCostPerMinute = (carData['insurance_cost_per_minute'] ?? 0.0).toDouble();

      if (mounted) {
        Navigator.pushReplacementNamed(
          context,
          '/tripnavigator',
          arguments: {
            'carData': carData,
            'carId': car.id,
            'pricePerMinute': pricePerMinute,
            'hasInsurance': hasInsurance,
            'insuranceCostPerMinute': insuranceCostPerMinute,
            'useBonuses': false,
          },
        );
      }
    }
    
    _isChecking = false;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_isAdmin) {
      return const AdminPanelScreen();
    }

    // Check verification status for non-admin users
    if (_verificationStatus == 'rejected') {
      // Get rejection data
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null && mounted) {
          final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
          final data = userDoc.data();
          if (data != null && mounted) {
            final rejectionReason = data['rejection_reason'] ?? 'Документы не прошли проверку';
            final rejectedDocs = data['rejected_docs'] as Map<String, dynamic>? ?? {};
            Navigator.pushReplacementNamed(context, '/rejected', arguments: {
              'rejectionReason': rejectionReason,
              'rejectedDocs': rejectedDocs,
            });
          }
        }
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_verificationStatus == 'pending') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pushReplacementNamed(context, '/waiting');
        }
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_verificationStatus != 'approved') {
      // Check which documents are missing
      if (_documentUrls == null || _documentUrls!['passport_front'] == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.pushReplacementNamed(context, '/identity', arguments: 'front');
          }
        });
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }

      if (_documentUrls!['passport_back'] == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.pushReplacementNamed(context, '/identity', arguments: 'back');
          }
        });
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }

      if (_documentUrls!['selfie'] == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.pushReplacementNamed(context, '/selfie');
          }
        });
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }

      if (_documentUrls!['license_front'] == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.pushReplacementNamed(context, '/licensefront');
          }
        });
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }

      if (_documentUrls!['license_back'] == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.pushReplacementNamed(context, '/licenseback');
          }
        });
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
    }

    // If verification is approved, check contract
    if (_verificationStatus == 'approved' && _hasSignedContract == false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pushReplacementNamed(context, '/contract');
        }
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // Only show map if user is verified and has signed contract
    if (_verificationStatus == 'approved' && _hasSignedContract == true) {
      return const MainMapScreen();
    }

    // Default: show loading while checking
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
