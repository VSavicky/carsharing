import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  String? _fcmToken;

  String? get fcmToken => _fcmToken;
  
  // Static method to get the singleton instance
  static NotificationService get instance => _instance;

  Future<void> initialize() async {
    try {
      // Request permission for iOS
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      // Get FCM token
      _fcmToken = await _messaging.getToken();
      print('FCM Token: $_fcmToken');

      // Save token to Firestore if user is logged in
      await _saveTokenToFirestore();

      // Listen to token refresh
      _messaging.onTokenRefresh.listen((token) {
        _fcmToken = token;
        print('FCM Token refreshed: $token');
        _saveTokenToFirestore();
      });

      // Handle foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        print('Received message: ${message.notification?.title}');
        // Handle foreground message if needed
      });

      // Handle background messages
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        print('Opened app from notification: ${message.notification?.title}');
      });
    } catch (e) {
      print('Error initializing notifications: $e');
      // FCM not available (e.g., no Google Play Services, emulator without FCM)
      // Continue without push notifications
    }
  }

  Future<void> _saveTokenToFirestore() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && _fcmToken != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({
          'fcm_token': _fcmToken,
        }, SetOptions(merge: true));
      } catch (e) {
        print('Error saving FCM token: $e');
      }
    }
  }

  Future<String?> getUserFcmToken(String userId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();
      
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        return data['fcm_token'] as String?;
      }
    } catch (e) {
      print('Error getting user FCM token: $e');
    }
    return null;
  }

  // Send push notification to specific user
  // Note: This requires a Firebase Cloud Messaging Server Key
  // For production, use Firebase Cloud Functions or a backend server
  Future<void> sendPushNotification({
    required String fcmToken,
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    // TODO: Replace with your Firebase Cloud Messaging Server Key
    // Get it from Firebase Console > Project Settings > Cloud Messaging
    const serverKey = 'YOUR_FIREBASE_SERVER_KEY';
    
    if (serverKey == 'YOUR_FIREBASE_SERVER_KEY') {
      print('Error: Firebase Server Key not set. Please set it in NotificationService.');
      return;
    }

    try {
      final url = Uri.parse('https://fcm.googleapis.com/fcm/send');
      
      final notificationData = {
        'notification': {
          'title': title,
          'body': body,
        },
        'to': fcmToken,
        if (data != null) 'data': data,
      };

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'key=$serverKey',
        },
        body: json.encode(notificationData),
      );

      if (response.statusCode == 200) {
        print('Push notification sent successfully');
      } else {
        print('Failed to send push notification: ${response.body}');
      }
    } catch (e) {
      print('Error sending push notification: $e');
    }
  }
}
