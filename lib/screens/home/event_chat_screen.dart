import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/event_model.dart';
import '../../models/user_model.dart';
import '../../services/notification_service.dart';
import 'user_profile_screen.dart';
import 'event_detail_screen.dart';

class EventChatScreen extends StatefulWidget {
  final EventModel event;
  final UserModel currentUser;

  const EventChatScreen({super.key, required this.event, required this.currentUser});

  @override
  State<EventChatScreen> createState() => _EventChatScreenState();
}

class _EventChatScreenState extends State<EventChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final Color _primaryColor = const Color(0xFF6A1221); // İMZA BORDO

  Map<String, dynamic>? _replyingMessage;
  late Stream<QuerySnapshot> _messagesStream;

  @override
  void initState() {
    super.initState();
    NotificationService().activeChatEventId = widget.event.id;
    _messagesStream = FirebaseFirestore.instance
        .collection('events')
        .doc(widget.event.id)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .snapshots();

    // Bu sohbete girildiği için bu etkinliğe ait okunmamış mesaj bildirimlerini okundu yap
    _markChatNotificationsAsRead();
  }

  Future<void> _markChatNotificationsAsRead() async {
    try {
      final unreadNotifs = await FirebaseFirestore.instance
          .collection('notifications')
          .where('toUserId', isEqualTo: widget.currentUser.uid)
          .where('isRead', isEqualTo: false)
          .get();

      for (var doc in unreadNotifs.docs) {
        final d = doc.data();
        if (d['eventId'] == widget.event.id && d['type'] == 'chat_message') {
          doc.reference.update({'isRead': true});
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    if (NotificationService().activeChatEventId == widget.event.id) {
      NotificationService().activeChatEventId = null;
    }
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    _messageController.clear();

    Map<String, dynamic> messageData = {
      'senderId': widget.currentUser.uid,
      'senderName': widget.currentUser.fullName,
      'text': text,
      'timestamp': FieldValue.serverTimestamp(),
    };

    if (_replyingMessage != null) {
      messageData['replyToName'] = _replyingMessage!['senderName'];
      messageData['replyToText'] = _replyingMessage!['text'];
      setState(() => _replyingMessage = null);
    }

    await FirebaseFirestore.instance
        .collection('events')
        .doc(widget.event.id)
        .collection('messages')
        .add(messageData);

    // DİĞER KATILIMCILARA AKILLI BİLDİRİM (AYNI SOHBETTEN OKUNMAMIŞ VARSA TEKRAR ATMAZ)
    _notifyEventParticipants(text);
  }

  Future<void> _notifyEventParticipants(String messageText) async {
    try {
      final doc = await FirebaseFirestore.instance.collection('events').doc(widget.event.id).get();
      if (!doc.exists) return;

      final data = doc.data()!;
      final hostId = data['hostId'] as String? ?? '';
      final List<dynamic> approved = data['approvedUserIds'] as List<dynamic>? ?? [];

      final Set<String> targetUsers = {...approved, hostId};
      targetUsers.remove(widget.currentUser.uid); // Mesajı yazana bildirim gönderme

      final notifTitle = 'Yeni Bir Mesajınız Var! 💬';
      final notifBody = '${widget.currentUser.fullName} ("${widget.event.title}"): $messageText';

      for (String uid in targetUsers) {
        // KONTROL: Bu kullanıcının BU SOHBETTEN okunmamış bir bildirimi zaten var mı?
        final existingUnread = await FirebaseFirestore.instance
            .collection('notifications')
            .where('toUserId', isEqualTo: uid)
            .where('isRead', isEqualTo: false)
            .get();

        final hasUnreadForThisChat = existingUnread.docs.any((doc) {
          final d = doc.data();
          return d['eventId'] == widget.event.id && d['type'] == 'chat_message';
        });

        // Eğer kullanıcı henüz bakmadıysa tekrar tekrar bildirim fırlatma!
        if (hasUnreadForThisChat) {
          continue;
        }

        await FirebaseFirestore.instance.collection('notifications').add({
          'toUserId': uid,
          'title': notifTitle,
          'message': notifBody,
          'body': notifBody,
          'eventId': widget.event.id,
          'type': 'chat_message',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {}
  }

  void _openUserProfileById(String userId) async {
    try {
      if (userId == widget.currentUser.uid) {
        return;
      }
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(userId).get();
      if (!userDoc.exists || userDoc.data() == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kullanıcı profili bulunamadı.')),
        );
        return;
      }
      final user = UserModel.fromMap(userDoc.data()!, userDoc.id);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => UserProfileScreen(user: user),
        ),
      );
    } catch (_) {}
  }

  void _showContextMenu(BuildContext context, Offset tapPosition, String docId, Map<String, dynamic> msg, bool isMe) {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showMenu(
      context: context,
      position: RelativeRect.fromRect(Rect.fromCircle(center: tapPosition, radius: 1), Offset.zero & overlay.size),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      elevation: 4,
      items: [
        PopupMenuItem(
          value: 'reply',
          child: Row(children: [Icon(Icons.reply_rounded, color: _primaryColor, size: 20), const SizedBox(width: 12), const Text('Yanıtla', style: TextStyle(fontWeight: FontWeight.w600))]),
        ),
        if (!isMe)
          PopupMenuItem(
            value: 'profile',
            child: Row(children: [Icon(Icons.person_outline_rounded, color: _primaryColor, size: 20), const SizedBox(width: 12), const Text('Profili Gör', style: TextStyle(fontWeight: FontWeight.w600))]),
          ),
        if (isMe)
          const PopupMenuItem(
            value: 'delete',
            child: Row(children: [Icon(Icons.delete_outline_rounded, color: Colors.red, size: 20), SizedBox(width: 12), Text('Sil', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600))]),
          ),
      ],
    ).then((value) {
      if (value == 'reply') {
        setState(() => _replyingMessage = msg);
      } else if (value == 'delete') {
        FirebaseFirestore.instance.collection('events').doc(widget.event.id).collection('messages').doc(docId).delete();
      } else if (value == 'profile') {
        final senderId = msg['senderId']?.toString();
        if (senderId != null) {
          _openUserProfileById(senderId);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF8F5F3),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.event.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('Grup Sohbeti', style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54)),
          ],
        ),
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.people_alt_outlined),
            tooltip: 'Katılımcılar ve Detay',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EventDetailScreen(
                    event: widget.event,
                    currentUser: widget.currentUser,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _messagesStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) return const Center(child: Text('Mesajlar yüklenemedi.'));
                if (!snapshot.hasData) return Center(child: CircularProgressIndicator(color: _primaryColor));

                final docs = snapshot.data!.docs;
                if (docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded, size: 50, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        Text('Henüz mesaj yok. İlk mesajı sen yaz!', style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final msg = doc.data() as Map<String, dynamic>;
                    final isMe = msg['senderId'] == widget.currentUser.uid;

                    return GestureDetector(
                      onLongPressStart: (details) => _showContextMenu(context, details.globalPosition, doc.id, msg, isMe),
                      child: _buildMessageBubble(msg, isMe, isDark),
                    );
                  },
                );
              },
            ),
          ),

          if (_replyingMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade200,
              child: Row(
                children: [
                  Icon(Icons.reply_rounded, color: _primaryColor, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_replyingMessage!['senderName'] ?? '', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _primaryColor)),
                        Text(_replyingMessage!['text'] ?? '', style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => setState(() => _replyingMessage = null)),
                ],
              ),
            ),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: isDark ? const Color(0xFF1E1E1E) : Colors.white, border: Border(top: BorderSide(color: Colors.grey.shade200))),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      decoration: InputDecoration(
                        hintText: 'Mesaj yaz...',
                        filled: true,
                        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.grey.shade100,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: _primaryColor,
                    child: IconButton(icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20), onPressed: _sendMessage),
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> msg, bool isMe, bool isDark) {
    final senderName = msg['senderName'] ?? 'Kullanıcı';
    final text = msg['text'] ?? '';
    final replyName = msg['replyToName'];
    final replyText = msg['replyToText'];

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isMe ? _primaryColor : (isDark ? const Color(0xFF262626) : Colors.white),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 4, offset: const Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!isMe)
              GestureDetector(
                onTap: () {
                  final senderId = msg['senderId']?.toString();
                  if (senderId != null) _openUserProfileById(senderId);
                },
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        senderName,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: isDark ? Colors.orangeAccent : _primaryColor,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.open_in_new_rounded, size: 11, color: isDark ? Colors.orangeAccent.withValues(alpha: 0.7) : _primaryColor.withValues(alpha: 0.7)),
                    ],
                  ),
                ),
              ),
            if (replyName != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: Colors.black.withOpacity(0.08), borderRadius: BorderRadius.circular(8)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(replyName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                    Text(replyText ?? '', style: const TextStyle(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            Text(text, style: TextStyle(color: isMe ? Colors.white : (isDark ? Colors.white : Colors.black87), fontSize: 14)),
          ],
        ),
      ),
    );
  }
}
