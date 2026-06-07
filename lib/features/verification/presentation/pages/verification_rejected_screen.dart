import 'package:flutter/material.dart';

class VerificationRejectedScreen extends StatelessWidget {
  final String rejectionReason;
  final Map<String, bool> rejectedDocs;

  const VerificationRejectedScreen({
    super.key,
    required this.rejectionReason,
    required this.rejectedDocs,
  });

  @override
  Widget build(BuildContext context) {
    final rejectedList = rejectedDocs.entries.where((e) => e.value).toList();
    
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text("РЕГИСТРАЦИЯ", style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Column(
        children: [
          const SizedBox(height: 20),
          
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              "Пожалуйста, сделай новые фотографии документов:",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Colors.grey, height: 1.4),
            ),
          ),

          const SizedBox(height: 40),

          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              children: rejectedList.map((entry) {
                final key = entry.key;
                return _buildDocCard(
                  title: _getDocTitle(key),
                  hasError: true,
                  onTap: () {
                    _navigateToDocUpload(context, key);
                  },
                );
              }).toList(),
            ),
          ),

          _buildRejectionNote(rejectionReason),

          _buildBottomButton(context),
        ],
      ),
    );
  }

  String _getDocTitle(String key) {
    switch (key) {
      case 'passport_front':
        return 'паспорт\nлицевая';
      case 'passport_back':
        return 'паспорт\nобратная';
      case 'selfie':
        return 'селфи с\nпаспортом';
      case 'license_front':
        return 'права\nлицевая';
      case 'license_back':
        return 'права\nобратная';
      default:
        return 'документ';
    }
  }

  void _navigateToDocUpload(BuildContext context, String key) {
    switch (key) {
      case 'passport_front':
        Navigator.pushNamed(context, '/identity', arguments: 'front');
        break;
      case 'passport_back':
        Navigator.pushNamed(context, '/identity', arguments: 'back');
        break;
      case 'selfie':
        Navigator.pushNamed(context, '/selfie');
        break;
      case 'license_front':
        Navigator.pushNamed(context, '/licensefront');
        break;
      case 'license_back':
        Navigator.pushNamed(context, '/licenseback');
        break;
    }
  }

  Widget _buildDocCard({required String title, required bool hasError, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              Container(
                height: 100,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Icon(Icons.camera_alt, size: 40, color: Colors.grey),
                ),
              ),
              if (hasError)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.cancel, color: Colors.red, size: 28),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Flexible(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.2),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRejectionNote(String reason) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              reason,
              style: const TextStyle(color: Colors.red, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomButton(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 60,
      margin: const EdgeInsets.all(24),
      child: ElevatedButton(
        onPressed: () {
          Navigator.pushReplacementNamed(context, '/waiting');
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
        ),
        child: const Text(
          "ПЕРЕСНЯТЬ",
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
