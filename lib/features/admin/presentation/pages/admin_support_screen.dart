import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:carsharing/core/services/notification_service.dart';

class AdminSupportScreen extends StatefulWidget {
  const AdminSupportScreen({super.key});

  @override
  State<AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<AdminSupportScreen> {
  String? _selectedUserId;
  final _messageController = TextEditingController();

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: const Text('Поддержка'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
      ),
      body: _selectedUserId == null
          ? _buildUsersList()
          : _buildChatView(),
    );
  }

  Widget _buildUsersList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('support_messages')
          .orderBy('created_at', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('Ошибка: ${snapshot.error}'));
        }

        final messages = snapshot.data?.docs ?? [];
        final userMap = <String, Map<String, dynamic>>{};

        // Group messages by user_id
        for (var doc in messages) {
          final data = doc.data() as Map<String, dynamic>;
          final userId = data['user_id'] as String?;
          final isUserMessage = data['is_user'] as bool? ?? true;
          final read = data['read'] as bool? ?? false;
          
          if (userId != null) {
            if (!userMap.containsKey(userId)) {
              userMap[userId] = {
                'last_message': data['message'] as String?,
                'last_time': data['created_at'] as Timestamp?,
                'unread': 0,
              };
            }
            if (isUserMessage && !read) {
              userMap[userId]!['unread'] = (userMap[userId]!['unread'] as int? ?? 0) + 1;
            }
          }
        }

        if (userMap.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.support_agent, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text('Нет сообщений'),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: userMap.length,
          itemBuilder: (context, index) {
            final userId = userMap.keys.elementAt(index);
            final userData = userMap[userId]!;
            return _buildUserTile(userId, userData);
          },
        );
      },
    );
  }

  Widget _buildUserTile(String userId, Map<String, dynamic> userData) {
    final lastMessage = userData['last_message'] as String? ?? '';
    final lastTime = userData['last_time'] as Timestamp?;
    final unread = userData['unread'] as int? ?? 0;

    String formattedTime = '';
    if (lastTime != null) {
      final date = lastTime.toDate();
      final now = DateTime.now();
      final diff = now.difference(date);

      if (diff.inMinutes < 60) {
        formattedTime = '${diff.inMinutes} мин';
      } else if (diff.inHours < 24) {
        formattedTime = '${diff.inHours} ч';
      } else if (diff.inDays < 7) {
        formattedTime = '${diff.inDays} дн';
      } else {
        formattedTime = DateFormat('dd MMM').format(date);
      }
    }

    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(userId).get(),
      builder: (context, snapshot) {
        String userName = 'Пользователь';
        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          userName = data['name'] as String? ?? data['email'] as String? ?? 'Пользователь';
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primary.withOpacity(0.1),
              child: Icon(Icons.person, color: Theme.of(context).colorScheme.primary),
            ),
            title: Text(
              userName,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              lastMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formattedTime,
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
                if (unread > 0)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      unread > 9 ? '9+' : unread.toString(),
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
              ],
            ),
            onTap: () async {
              // Mark all messages as read when opening chat
              await _markAsRead(userId);
              setState(() {
                _selectedUserId = userId;
              });
            },
          ),
        );
      },
    );
  }

  Widget _buildChatView() {
    return Column(
      children: [
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('support_messages')
                .orderBy('created_at', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final messages = snapshot.data?.docs ?? [];

              // Filter messages for selected user
              final userMessages = messages.where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                return data['user_id'] == _selectedUserId;
              }).toList();

              if (userMessages.isEmpty) {
                return const Center(child: Text('Нет сообщений'));
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                reverse: true,
                itemCount: userMessages.length,
                itemBuilder: (context, index) {
                  final messageDoc = userMessages[index];
                  final messageData = messageDoc.data() as Map<String, dynamic>;
                  return _buildMessageBubble(messageData);
                },
              );
            },
          ),
        ),
        _buildMessageInput(),
      ],
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> messageData) {
    final isUser = messageData['is_user'] as bool? ?? true;
    final text = messageData['message'] ?? '';
    final createdAt = messageData['created_at'] as Timestamp?;

    String formattedTime = '';
    if (createdAt != null) {
      final date = createdAt.toDate();
      formattedTime = DateFormat('HH:mm').format(date);
    }

    return Align(
      alignment: isUser ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: isUser ? Colors.grey[200] : Theme.of(context).colorScheme.primary,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: TextStyle(
                color: isUser ? Colors.black : Colors.white,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              formattedTime,
              style: TextStyle(
                color: isUser ? Colors.grey[600] : Colors.white70,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              setState(() {
                _selectedUserId = null;
              });
            },
            icon: const Icon(Icons.arrow_back),
          ),
          Expanded(
            child: TextField(
              controller: _messageController,
              decoration: InputDecoration(
                hintText: 'Ответить...',
                filled: true,
                fillColor: Colors.grey[100],
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: _sendMessage,
            icon: Icon(
              Icons.send,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _selectedUserId == null) return;

    try {
      await FirebaseFirestore.instance.collection('support_messages').add({
        'user_id': _selectedUserId,
        'message': text,
        'is_user': false,
        'created_at': FieldValue.serverTimestamp(),
        'read': false,
      });

      _messageController.clear();
      
      // Send push notification to user
      final notificationService = NotificationService();
      final fcmToken = await notificationService.getUserFcmToken(_selectedUserId!);
      
      if (fcmToken != null) {
        await notificationService.sendPushNotification(
          fcmToken: fcmToken,
          title: 'Новое сообщение от поддержки',
          body: text,
          data: {'type': 'support_message', 'user_id': _selectedUserId},
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _markAsRead(String userId) async {
    try {
      final messages = await FirebaseFirestore.instance
          .collection('support_messages')
          .where('user_id', isEqualTo: userId)
          .get();

      for (var doc in messages.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final isUser = data['is_user'] as bool? ?? true;
        final read = data['read'] as bool? ?? false;
        
        if (isUser && !read) {
          await doc.reference.update({'read': true});
        }
      }
    } catch (e) {
      print('Error marking as read: $e');
    }
  }
}
