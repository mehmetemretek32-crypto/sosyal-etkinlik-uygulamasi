import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../models/user_model.dart';
import '../../models/event_model.dart';
import '../../services/event_service.dart';
import '../../services/notification_service.dart';
import 'event_detail_screen.dart';

class NotificationsScreen extends StatefulWidget {
  final UserModel currentUser;

  const NotificationsScreen({super.key, required this.currentUser});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final Color _primaryColor = const Color(0xFF6A1221);
  final EventService _eventService = EventService();

  Future<void> _markAsRead(String docId) async {
    await FirebaseFirestore.instance.collection('notifications').doc(docId).update({
      'isRead': true,
    });
  }

  Future<void> _deleteNotification(String docId) async {
    await FirebaseFirestore.instance.collection('notifications').doc(docId).delete();
  }

  IconData _notificationIcon(String? type, bool isRead) {
    switch (type) {
      case 'chat_message':
        return isRead ? Icons.chat_bubble_outline_rounded : Icons.chat_bubble_rounded;
      case 'join_request':
        return Icons.group_add_rounded;
      case 'joined':
        return Icons.person_add_alt_1_rounded;
      case 'request_approved':
        return Icons.check_circle_outline_rounded;
      case 'request_rejected':
        return Icons.cancel_outlined;
      case 'event_created':
      case 'new_nearby_event':
        return Icons.event_available_rounded;
      case 'removed_from_event':
        return Icons.person_remove_rounded;
      default:
        return isRead ? Icons.notifications_none_rounded : Icons.notifications_active_rounded;
    }
  }

  Future<void> _clearAllNotifications() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bildirimleri Temizle'),
        content: const Text('Tüm geçmiş bildirimlerini silmek istediğine emin misin?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hepsini Sil', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final docs = await FirebaseFirestore.instance
        .collection('notifications')
        .where('toUserId', isEqualTo: widget.currentUser.uid)
        .get();

    final batch = FirebaseFirestore.instance.batch();
    for (var doc in docs.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tüm bildirimler temizlendi.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF8F5F3),
      appBar: AppBar(
        title: Text('Bildirimler', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 26, color: textColor, letterSpacing: -0.5)),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_rounded, color: Colors.redAccent),
            tooltip: 'Tümünü Temizle',
            onPressed: _clearAllNotifications,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. CANLI KATILIM İSTEKLERİ
            StreamBuilder<List<EventModel>>(
              stream: _eventService.getEventRequests(widget.currentUser.uid),
              builder: (context, reqSnapshot) {
                if (reqSnapshot.hasData && reqSnapshot.data!.isNotEmpty) {
                  final eventsWithRequests = reqSnapshot.data!;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: Colors.orange.withOpacity(0.15), shape: BoxShape.circle),
                              child: const Icon(Icons.mail_outline_rounded, color: Colors.orange, size: 18),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Bekleyen Katılım İstekleri',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: textColor),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ...eventsWithRequests.expand((event) {
                          return event.pendingUserIds.map((applicantUid) {
                            return _buildPendingRequestTile(event, applicantUid, isDark);
                          });
                        }),
                        const Divider(height: 32),
                      ],
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),

            // 2. GEÇMİŞ BİLDİRİMLER (KAYDIRARAK SİLİNEBİLİR)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Geçmiş Bildirimler', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.grey.shade600)),
                  Text('Silmek için kaydır', style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('notifications')
                  .where('toUserId', isEqualTo: widget.currentUser.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Padding(padding: const EdgeInsets.all(20.0), child: Text('Hata: ${snapshot.error}', style: const TextStyle(color: Colors.red))));
                }

                if (!snapshot.hasData) return Center(child: Padding(padding: const EdgeInsets.all(30.0), child: CircularProgressIndicator(color: _primaryColor)));

                final notifications = List<QueryDocumentSnapshot>.from(snapshot.data!.docs);
                notifications.sort((a, b) {
                  final aTime = ((a.data() as Map<String, dynamic>)['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
                  final bTime = ((b.data() as Map<String, dynamic>)['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
                  return bTime.compareTo(aTime);
                });

                if (notifications.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.notifications_off_outlined, size: 50, color: Colors.grey.shade300),
                          const SizedBox(height: 12),
                          Text('Henüz bildirim yok.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey.shade500)),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  itemCount: notifications.length,
                  itemBuilder: (context, index) {
                    final doc = notifications[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final isRead = data['isRead'] ?? false;
                    final title = data['title'] ?? 'Bildirim';
                    final body = data['body'] ?? data['message'] ?? '';
                    final type = data['type']?.toString();
                    final eventId = data['eventId']?.toString() ?? '';
                    final isNavigable = type == 'join_request' || eventId.isNotEmpty;
                    final createdAt = (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();

                    return Dismissible(
                      key: Key(doc.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(16)),
                        alignment: Alignment.centerRight,
                        child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 28),
                      ),
                      onDismissed: (_) => _deleteNotification(doc.id),
                      child: GestureDetector(
                        onTap: () async {
                          if (!isRead) _markAsRead(doc.id);
                          await NotificationService().navigateFromNotificationData(
                            context: context,
                            data: data,
                            currentUser: widget.currentUser,
                            notificationId: doc.id,
                          );
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isRead
                                ? (isDark ? const Color(0xFF1E1E1E) : Colors.white)
                                : (isDark ? _primaryColor.withOpacity(0.15) : _primaryColor.withOpacity(0.05)),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isRead
                                  ? (isDark ? Colors.transparent : Colors.grey.shade200)
                                  : _primaryColor.withOpacity(0.3),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isRead ? (isDark ? const Color(0xFF2A2A2A) : Colors.grey.shade100) : _primaryColor.withOpacity(0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  _notificationIcon(type, isRead),
                                  color: isRead ? Colors.grey.shade500 : _primaryColor,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(title, style: TextStyle(fontWeight: isRead ? FontWeight.w700 : FontWeight.w900, fontSize: 16, color: textColor)),
                                    const SizedBox(height: 4),
                                    Text(body, style: TextStyle(fontSize: 14, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700, height: 1.3)),
                                    const SizedBox(height: 8),
                                    Text(
                                      DateFormat('dd MMM HH:mm', 'tr').format(createdAt),
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade500),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isRead)
                                Container(
                                  width: 10, height: 10,
                                  margin: const EdgeInsets.only(top: 6),
                                  decoration: BoxDecoration(color: _primaryColor, shape: BoxShape.circle),
                                )
                              else if (isNavigable)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400, size: 22),
                                )
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingRequestTile(EventModel event, String applicantUid, bool isDark) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(applicantUid).get(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Padding(padding: EdgeInsets.symmetric(vertical: 8.0), child: LinearProgressIndicator());
        }

        final data = snapshot.data!.data() as Map<String, dynamic>?;
        final applicantName = data?['fullName'] ?? 'Bilinmeyen Kullanıcı';
        final department = data?['department'] ?? 'Bölüm belirtilmemiş';
        final initial = applicantName.isNotEmpty ? applicantName[0].toUpperCase() : '?';

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.orange.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: _primaryColor.withOpacity(0.1),
                radius: 22,
                child: Text(initial, style: TextStyle(color: _primaryColor, fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EventDetailScreen(event: event, currentUser: widget.currentUser),
                      ),
                    );
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RichText(
                        text: TextSpan(
                          style: TextStyle(fontSize: 14, color: isDark ? Colors.white : Colors.black87),
                          children: [
                            TextSpan(text: applicantName, style: const TextStyle(fontWeight: FontWeight.bold)),
                            const TextSpan(text: ' katılım isteği gönderdi.'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Etkinlik: "${event.title}" • $department',
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // REDDET (X)
              InkWell(
                onTap: () async {
                  await _eventService.rejectRequest(event.id, applicantUid, eventTitle: event.title);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$applicantName reddedildi.')));
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.red.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.close_rounded, color: Colors.red, size: 20),
                ),
              ),
              const SizedBox(width: 8),

              // ONAYLA (✓)
              InkWell(
                onTap: () async {
                  await _eventService.approveRequest(event.id, applicantUid, eventTitle: event.title);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$applicantName onaylandı!'), backgroundColor: Colors.green));
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.green.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.check_rounded, color: Colors.green, size: 20),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
