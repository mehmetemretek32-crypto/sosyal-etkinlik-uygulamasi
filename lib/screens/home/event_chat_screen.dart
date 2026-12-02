import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../models/event_model.dart';
import '../../models/user_model.dart';
import '../../services/notification_service.dart';
import 'user_profile_screen.dart';
import 'event_detail_screen.dart';

class EventChatScreen extends StatefulWidget {
  final EventModel event;
  final UserModel currentUser;
  final bool openedFromDetail;

  const EventChatScreen({
    super.key,
    required this.event,
    required this.currentUser,
    this.openedFromDetail = false,
  });

  @override
  State<EventChatScreen> createState() => _EventChatScreenState();
}

class _EventChatScreenState extends State<EventChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final FocusNode _messageFocusNode = FocusNode();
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
    _messageFocusNode.dispose();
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
        _messageFocusNode.requestFocus();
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

  void _goToEventDetail() {
    if (widget.openedFromDetail) {
      Navigator.pop(context);
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => EventDetailScreen(
          event: widget.event,
          currentUser: widget.currentUser,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF8F5F3),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          tooltip: 'Etkinliğe Git',
          onPressed: _goToEventDetail,
        ),
        title: GestureDetector(
          onTap: _goToEventDetail,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.event.title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                'Grup Sohbeti • ${DateFormat('d MMM HH:mm', 'tr').format(widget.event.eventDate)}',
                style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        elevation: 0,
        foregroundColor: isDark ? Colors.white : Colors.black87,
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.people_alt_outlined),
            tooltip: 'Katılımcılar ve Detay',
            onPressed: _goToEventDetail,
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

                    return _SwipeToReplyWrapper(
                      key: ValueKey(doc.id),
                      primaryColor: _primaryColor,
                      onReply: () {
                        setState(() => _replyingMessage = msg);
                        _messageFocusNode.requestFocus();
                      },
                      child: GestureDetector(
                        onLongPressStart: (details) => _showContextMenu(context, details.globalPosition, doc.id, msg, isMe),
                        child: _buildMessageBubble(msg, isMe, isDark),
                      ),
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
                      focusNode: _messageFocusNode,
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

  String _formatMessageTime(dynamic rawTimestamp) {
    if (rawTimestamp is! Timestamp) return '';
    final dt = rawTimestamp.toDate().toLocal();
    final now = DateTime.now();
    final isSameDay = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    return isSameDay ? DateFormat('HH:mm').format(dt) : DateFormat('dd.MM HH:mm').format(dt);
  }

  Widget _buildMessageBubble(Map<String, dynamic> msg, bool isMe, bool isDark) {
    final senderName = msg['senderName'] ?? 'Kullanıcı';
    final text = msg['text'] ?? '';
    final replyName = msg['replyToName'];
    final replyText = msg['replyToText'];
    final timeText = _formatMessageTime(msg['timestamp']);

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
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isMe ? Colors.black.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                  border: Border(
                    left: BorderSide(
                      color: isMe ? Colors.white70 : _primaryColor,
                      width: 3,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      replyName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        color: isMe ? Colors.white : _primaryColor,
                      ),
                    ),
                    Text(
                      replyText ?? '',
                      style: TextStyle(
                        fontSize: 11,
                        color: isMe ? Colors.white70 : (isDark ? Colors.white70 : Colors.black87),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            Text(text, style: TextStyle(color: isMe ? Colors.white : (isDark ? Colors.white : Colors.black87), fontSize: 14)),
            if (timeText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                timeText,
                style: TextStyle(
                  fontSize: 10,
                  color: isMe ? Colors.white70 : Colors.grey.shade500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SwipeToReplyWrapper extends StatefulWidget {
  final Widget child;
  final Color primaryColor;
  final VoidCallback onReply;

  const _SwipeToReplyWrapper({
    super.key,
    required this.child,
    required this.primaryColor,
    required this.onReply,
  });

  @override
  State<_SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<_SwipeToReplyWrapper>
    with SingleTickerProviderStateMixin {
  static const double _maxOffset = 76.0;
  static const double _triggerThreshold = 46.0;

  double _rawDrag = 0.0;
  double _dragOffset = 0.0;
  bool _triggeredHaptic = false;

  late final AnimationController _resetController;
  Animation<double>? _resetAnimation;

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        if (_resetAnimation != null) {
          setState(() => _dragOffset = _resetAnimation!.value);
        }
      });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_resetController.isAnimating) {
      _resetController.stop();
    }
    final nextRaw = (_rawDrag + details.delta.dx).clamp(0.0, 180.0);
    // Sona yaklaştıkça yavaşlayan dirençli kaydırma (WhatsApp hissi)
    final nextOffset = (nextRaw / (nextRaw + 55.0)) * _maxOffset;

    if (nextOffset >= _triggerThreshold && !_triggeredHaptic) {
      _triggeredHaptic = true;
      HapticFeedback.lightImpact();
    } else if (nextOffset < _triggerThreshold) {
      _triggeredHaptic = false;
    }

    setState(() {
      _rawDrag = nextRaw;
      _dragOffset = nextOffset;
    });
  }

  void _onDragEnd() {
    if (_dragOffset >= _triggerThreshold) {
      widget.onReply();
    }
    _rawDrag = 0.0;
    _triggeredHaptic = false;

    _resetAnimation = Tween<double>(
      begin: _dragOffset,
      end: 0.0,
    ).animate(CurvedAnimation(
      parent: _resetController,
      curve: Curves.easeOutCubic,
    ));
    _resetController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_dragOffset / _triggerThreshold).clamp(0.0, 1.0);
    final isReady = _dragOffset >= _triggerThreshold;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: (_) => _onDragEnd(),
      onHorizontalDragCancel: _onDragEnd,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dragOffset > 2)
            Positioned(
              left: 8,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.65 + (0.35 * progress),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isReady
                          ? widget.primaryColor.withValues(alpha: 0.22)
                          : widget.primaryColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.reply_rounded,
                      color: widget.primaryColor,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
