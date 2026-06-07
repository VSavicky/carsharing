import 'package:flutter/material.dart';
import 'dart:io';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PhotoPreviewScreen extends StatefulWidget {
  final String imagePath;
  final String documentSide;

  const PhotoPreviewScreen({super.key, required this.imagePath, required this.documentSide});

  @override
  State<PhotoPreviewScreen> createState() => _PhotoPreviewScreenState();
}

class _PhotoPreviewScreenState extends State<PhotoPreviewScreen> {
  bool _isLoading = false;

  Future<void> _uploadAndSave() async {
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Ошибка авторизации")));
      return;
    }

    setState(() => _isLoading = true);
    final File file = File(widget.imagePath);

    try {
      final String storagePath = widget.documentSide == 'front' 
          ? 'docs/${user.uid}/passport_front.jpg'
          : widget.documentSide == 'back' 
              ? 'docs/${user.uid}/passport_back.jpg'
              : widget.documentSide == 'selfie'
                  ? 'docs/${user.uid}/selfie.jpg'
                  : widget.documentSide == 'license_front'
                      ? 'docs/${user.uid}/license_front.jpg'
                      : 'docs/${user.uid}/license_back.jpg';
      final Reference storageRef = FirebaseStorage.instance.ref().child(storagePath);
      
      await storageRef.putFile(file);

      final String downloadUrl = await storageRef.getDownloadURL();

      final documentField = widget.documentSide == 'front' 
          ? 'passport_front' 
          : widget.documentSide == 'back' 
              ? 'passport_back'
              : widget.documentSide == 'selfie'
                  ? 'selfie'
                  : widget.documentSide == 'license_front'
                      ? 'license_front'
                      : 'license_back';
      
      final userRef = FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser!.uid);
      final userDoc = await userRef.get();
      final currentUrls = userDoc.data()?['documentUrls'] as Map<String, dynamic>? ?? {};
      final rejectedDocs = userDoc.data()?['rejected_docs'] as Map<String, dynamic>? ?? {};
      
      currentUrls[documentField] = downloadUrl;
      
      await userRef.update({
        'documentUrls': currentUrls,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      
      if (mounted) {
        final verificationStatus = userDoc.data()?['verification_status'];
        
        if (verificationStatus == 'rejected') {
          final nextRejectedDoc = _getNextRejectedDoc(rejectedDocs, currentUrls);
          if (nextRejectedDoc != null) {
            Navigator.pushReplacementNamed(context, _getRouteForDoc(nextRejectedDoc), arguments: _getArgsForDoc(nextRejectedDoc));
          } else {
            await userRef.update({'verification_status': 'pending'});
            Navigator.pushReplacementNamed(context, '/waiting');
          }
        } else {
          final nextScreen = _getNextScreen(widget.documentSide);
          final nextArgs = _getNextScreenArgs(widget.documentSide);
          if (nextScreen != null) {
            if (nextArgs != null) {
              Navigator.pushReplacementNamed(context, nextScreen, arguments: nextArgs);
            } else {
              Navigator.pushReplacementNamed(context, nextScreen);
            }
          } else {
            await userRef.update({'verification_status': 'pending'});
            Navigator.pushReplacementNamed(context, '/waiting');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка загрузки: $e')),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  String? _getNextRejectedDoc(Map<String, dynamic> rejectedDocs, Map<String, dynamic> currentUrls) {
    final docs = ['passport_front', 'passport_back', 'selfie', 'license_front', 'license_back'];
    for (final doc in docs) {
      if (rejectedDocs[doc] == true && currentUrls[doc] == null) {
        return doc;
      }
    }
    return null;
  }

  String _getRouteForDoc(String doc) {
    switch (doc) {
      case 'passport_front':
      case 'passport_back':
        return '/identity';
      case 'selfie':
        return '/selfie';
      case 'license_front':
        return '/licensefront';
      case 'license_back':
        return '/licenseback';
      default:
        return '/identity';
    }
  }

  String? _getArgsForDoc(String doc) {
    switch (doc) {
      case 'passport_front':
        return 'front';
      case 'passport_back':
        return 'back';
      default:
        return null;
    }
  }

  String? _getNextScreen(String documentSide) {
    switch (documentSide) {
      case 'front':
        return '/identity';
      case 'back':
        return '/selfie';
      case 'selfie':
        return '/licensefront';
      case 'license_front':
        return '/licenseback';
      default:
        return null;
    }
  }

  String? _getNextScreenArgs(String documentSide) {
    switch (documentSide) {
      case 'front':
        return 'back';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(24.0),
              child: Text(
                "Убедись, что на фото нет бликов, а документ не закрыт пальцами и полностью в кадре, все буквы читаемы.",
                style: TextStyle(color: Colors.red, fontSize: 16, height: 1.4),
                textAlign: TextAlign.center,
              ),
            ),
            
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 20)],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(32),
                    child: Image.file(
                      File(widget.imagePath),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
            
            _buildActionButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: GestureDetector(
        onTap: _isLoading ? null : _uploadAndSave,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: Colors.white))
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      "Готово",
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
