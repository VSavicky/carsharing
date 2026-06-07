import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:firebase_auth/firebase_auth.dart';

import '../models/onboarding_data.dart';



class OnboardingScreen extends StatefulWidget {

  const OnboardingScreen({super.key});



  @override

  State<OnboardingScreen> createState() => _OnboardingScreenState();

}



class _OnboardingScreenState extends State<OnboardingScreen> {

  final PageController _pageController = PageController();

  int _currentPage = 0;



  @override

  void dispose() {

    _pageController.dispose();

    super.dispose();

  }



  void _navigateToLogin() async {

    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('onboarding_completed', true);

    

    // Also save to Firestore for AuthWrapper check

    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {

      try {

        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({

          'has_completed_onboarding': true,

        });

      } catch (e) {

        print('Error saving onboarding status to Firestore: $e');

      }

    }

    

    if (!mounted) return;

    Navigator.pushReplacementNamed(context, '/login');

  }



  @override

  Widget build(BuildContext context) {

    return Scaffold(

      backgroundColor: Theme.of(context).colorScheme.surface,

      body: Stack(

        children: [

          PageView.builder(

            controller: _pageController,

            itemCount: onboardingPages.length,

            onPageChanged: (index) {

              setState(() => _currentPage = index);

            },

            itemBuilder: (context, index) {

              return OnboardingPage(data: onboardingPages[index]);

            },

          ),

          Align(

            alignment: Alignment.bottomCenter,

            child: SafeArea(

              child: Padding(

                padding: const EdgeInsets.all(24.0),

                child: _buildFixedControls(),

              ),

            ),

          ),

        ],

      ),

    );

  }



  Widget _buildFixedControls() {

    final isLastPage = _currentPage == onboardingPages.length - 1;



    return Column(

      mainAxisSize: MainAxisSize.min,

      children: [

        _buildDotsIndicator(),

        const SizedBox(height: 30),

        SizedBox(

          width: double.infinity,

          height: 56,

          child: ElevatedButton(

            onPressed: () {

              if (!isLastPage) {

                _pageController.nextPage(

                  duration: const Duration(milliseconds: 300),

                  curve: Curves.easeIn,

                );

              } else {

                _navigateToLogin();

              }

            },

            style: ElevatedButton.styleFrom(

              backgroundColor: Theme.of(context).colorScheme.primary,

              shape: RoundedRectangleBorder(

                borderRadius: BorderRadius.circular(16),

              ),

              elevation: 0,

            ),

            child: Text(

              onboardingPages[_currentPage].buttonText,

              style: const TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold),

            ),

          ),

        ),

        TextButton(

          onPressed: _navigateToLogin,

          child: Text(

            isLastPage ? "Войти в аккаунт" : "Пропустить",

            style: const TextStyle(color: Colors.grey, fontSize: 16),

          ),

        ),

      ],

    );

  }



  Widget _buildDotsIndicator() {

    return Row(

      mainAxisAlignment: MainAxisAlignment.center,

      children: List.generate(

        onboardingPages.length,

        (index) => AnimatedContainer(

          duration: const Duration(milliseconds: 300),

          margin: const EdgeInsets.symmetric(horizontal: 4),

          width: _currentPage == index ? 24 : 8,

          height: 8,

          decoration: BoxDecoration(

            color: _currentPage == index

                ? Theme.of(context).colorScheme.primary

                : Colors.grey[300],

            borderRadius: BorderRadius.circular(4),

          ),

        ),

      ),

    );

  }

}

