import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class UserVerificationScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final String userEmail;

  const UserVerificationScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.userEmail,
  });

  @override
  State<UserVerificationScreen> createState() => _UserVerificationScreenState();
}

class _UserVerificationScreenState extends State<UserVerificationScreen> {
  final Map<String, bool> _verifiedPhotos = {
    'passport_front': false,
    'passport_back': false,
    'selfie': false,
    'license_front': false,
    'license_back': false,
  };

  Map<String, String>? _documentUrls;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadUserDocuments();
  }

  Future<void> _loadUserDocuments() async {
    try {
      print('UserVerificationScreen: Загрузка документов для пользователя ${widget.userId}');
      final doc = await FirebaseFirestore.instance.collection('users').doc(widget.userId).get();
      print('UserVerificationScreen: Документ получен, существует: ${doc.exists}');

      final data = doc.data();
      final documentUrls = data?['documentUrls'] as Map<String, dynamic>?;
      print('UserVerificationScreen: documentUrls: $documentUrls');

      if (documentUrls != null) {
        documentUrls.forEach((key, value) {
          print('UserVerificationScreen: $key -> $value');
        });
      }

      if (mounted) {
        setState(() {
          _documentUrls = documentUrls?.map((key, value) => MapEntry(key, value.toString()));
          _isLoading = false;
        });
        print('UserVerificationScreen: Загрузка завершена, URLs: $_documentUrls');
      }
    } catch (e) {
      print('UserVerificationScreen: Ошибка загрузки документов: $e');
      print('UserVerificationScreen: Stack trace: ${StackTrace.current}');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  bool get _allVerified {
    return _verifiedPhotos.values.every((verified) => verified);
  }

  Future<void> _approveUser() async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(widget.userId).update({
        'verification_status': 'approved',
        'document_verification': _verifiedPhotos,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Пользователь верифицирован")),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Ошибка: $e")),
        );
      }
    }
  }

  Future<void> _rejectUser() async {
    final rejectedDocs = <String, bool>{};
    _verifiedPhotos.forEach((key, verified) {
      if (!verified) rejectedDocs[key] = true;
    });

    final controller = TextEditingController();
    
    if (!mounted) return;
    
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Укажите причину отказа"),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: "Например: Размытое фото",
            border: OutlineInputBorder(),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Отмена"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text("Отклонить"),
          ),
        ],
      ),
    );

    if (reason == null || reason.isEmpty) return;

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(widget.userId).get();
      final data = doc.data();
      final documentUrls = data?['documentUrls'] as Map<String, dynamic>?;

      final updatedUrls = <String, dynamic>{};
      documentUrls?.forEach((key, value) {
        if (!rejectedDocs.containsKey(key)) {
          updatedUrls[key] = value;
        }
      });

      await FirebaseFirestore.instance.collection('users').doc(widget.userId).update({
        'verification_status': 'rejected',
        'rejection_reason': reason,
        'rejected_docs': rejectedDocs,
        'documentUrls': updatedUrls,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Пользователь отклонен")),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Ошибка: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.userName, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 18, fontWeight: FontWeight.bold)),
            Text(widget.userEmail, style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildDocumentCard('Паспорт (лицевая)', 'passport_front', Icons.credit_card),
                  _buildDocumentCard('Паспорт (обратная)', 'passport_back', Icons.credit_card),
                  _buildDocumentCard('Селфи с паспортом', 'selfie', Icons.camera_alt),
                  _buildDocumentCard('Водительские права (лицевая)', 'license_front', Icons.badge),
                  _buildDocumentCard('Водительские права (обратная)', 'license_back', Icons.badge),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: OutlinedButton(
                            onPressed: _rejectUser,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.red),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            child: const Text(
                              "ОТКЛОНИТЬ",
                              style: TextStyle(color: Colors.red, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _allVerified ? _approveUser : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context).colorScheme.primary,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            child: const Text(
                              "ВЕРИФИЦИРОВАТЬ",
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildDocumentCard(String title, String key, IconData icon) {
    final url = _documentUrls?[key];
    print('UserVerificationScreen: _buildDocumentCard для $key, URL: $url');
    final isVerified = _verifiedPhotos[key] ?? false;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isVerified ? Theme.of(context).colorScheme.surface.withOpacity(0.5) : Colors.grey.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: isVerified ? Theme.of(context).colorScheme.primary : Colors.grey),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                if (isVerified)
                  const Icon(Icons.check_circle, color: Color(0xFF00BFA5)),
              ],
            ),
            if (url != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  url,
                  height: 200,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  cacheWidth: 800,
                  cacheHeight: 600,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) {
                      print('UserVerificationScreen: Изображение $key загружено успешно');
                      return child;
                    }
                    return Container(
                      height: 200,
                      color: Colors.grey.shade200,
                      child: const Center(
                        child: CircularProgressIndicator(),
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    print('UserVerificationScreen: Ошибка загрузки изображения $key: $error');
                    return Container(
                      height: 200,
                      color: Colors.grey.shade200,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error_outline, color: Colors.red),
                          const SizedBox(height: 8),
                          Text("Ошибка загрузки", style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ] else ...[
              const SizedBox(height: 16),
              Container(
                height: 200,
                color: Colors.grey.shade200,
                child: const Center(child: Text("Фото отсутствует")),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _verifiedPhotos[key] = false;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: isVerified ? Colors.grey : Colors.red),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      "Отклонить",
                      style: TextStyle(color: isVerified ? Colors.grey : Colors.red),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _verifiedPhotos[key] = true;
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isVerified ? Colors.grey : Theme.of(context).colorScheme.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text("Подтвердить"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
