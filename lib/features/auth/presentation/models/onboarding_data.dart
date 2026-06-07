import 'dart:ui';
import 'package:flutter/material.dart';

class OnboardingData {
  final String imagePath;
  final String title;
  final String description;
  final String buttonText;

  OnboardingData({
    required this.imagePath,
    required this.title,
    required this.description,
    this.buttonText = "Продолжить",
  });
}

final List<OnboardingData> onboardingPages = [
  OnboardingData(
    imagePath: 'assets/images/Car sharing concept.png',
    title: 'Свобода передвижения',
    description: 'Арендуйте автомобиль за пару кликов. Тысячи машин по всему городу уже ждут вас.',
  ),
  OnboardingData(
    imagePath: 'assets/images/car_park_2.png',
    title: 'Бесплатная парковка',
    description: 'Завершайте аренду на любых городских парковках абсолютно бесплатно. Никаких лишних забот.',
  ),
  OnboardingData(
    imagePath: 'assets/images/car_park_3.png',
    title: 'Поехали!',
    description: 'Машины всегда заправлены, помыты и полностью застрахованы. Просто садитесь и наслаждайтесь поездкой.',
    buttonText: 'Начать',
  ),
];

class OnboardingPage extends StatelessWidget {
  final OnboardingData data;

  const OnboardingPage({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          flex: 6,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  data.imagePath,
                  fit: BoxFit.cover,
                ),
              ),
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withAlpha(77),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 4,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              color: Color(0xFFF9FAFB),
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 20),
                  // Logo and App Name
                  Column(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: Colors.blue,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            'assets/icons/Logo.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Qent',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1A1A1A),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    data.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    data.description,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      color: Colors.grey,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 150),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
