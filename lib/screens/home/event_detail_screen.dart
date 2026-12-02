import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../../models/event_model.dart';
import '../../models/user_model.dart';
import '../../services/event_service.dart';
import '../../widgets/event_cover_image.dart';
import 'event_requests_screen.dart';
import 'event_chat_screen.dart';
import 'event_location_map_screen.dart';
import 'user_profile_screen.dart';
import 'profile_screen.dart';

class EventDetailScreen extends StatefulWidget {
  final EventModel event;
  final UserModel currentUser;

  const EventDetailScreen({
    super.key,
    required this.event,
    required this.currentUser,
  });

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  final _eventService = EventService();
  final Color _primaryColor = const Color(0xFF6A1221);
  bool _isLoading = false;

  late EventModel _currentEvent;
  late final Stream<DocumentSnapshot> _eventStream;
  String _loadedParticipantsKey = '';
  List<UserModel> _cachedParticipants = [];
  bool _isLoadingParticipants = false;

  @override
  void initState() {
    super.initState();
    _currentEvent = widget.event;
    _eventStream = FirebaseFirestore.instance.collection('events').doc(widget.event.id).snapshots();
    _syncParticipants(_currentEvent.approvedUserIds);
  }

  Future<List<UserModel>> _fetchUsersByIds(List<String> userIds) async {
    final uniqueIds = userIds.toSet().toList();
    if (uniqueIds.isEmpty) return [];

    final List<UserModel> loaded = [];
    for (var i = 0; i < uniqueIds.length; i += 10) {
      final chunk = uniqueIds.sublist(i, (i + 10 > uniqueIds.length) ? uniqueIds.length : i + 10);
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      for (final doc in snap.docs) {
        loaded.add(UserModel.fromMap(doc.data(), doc.id));
      }
    }
    return loaded;
  }

  Future<void> _syncParticipants(List<String> userIds) async {
    final uniqueIds = userIds.toSet().toList();
    final key = uniqueIds.join(',');
    if (key == _loadedParticipantsKey) return;
    _loadedParticipantsKey = key;

    if (uniqueIds.isEmpty) {
      if (mounted) {
        setState(() {
          _cachedParticipants = [];
          _isLoadingParticipants = false;
        });
      }
      return;
    }

    if (mounted && _cachedParticipants.isEmpty && WidgetsBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      setState(() => _isLoadingParticipants = true);
    } else {
      _isLoadingParticipants = _cachedParticipants.isEmpty;
    }

    try {
      final loaded = await _fetchUsersByIds(uniqueIds);
      if (mounted) {
        setState(() {
          _cachedParticipants = loaded;
          _isLoadingParticipants = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingParticipants = false);
      }
    }
  }

  Future<void> _joinEvent() async {
    if (_currentEvent.isExpired) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bu etkinliğin katılma süresi geçmiş.'), backgroundColor: Colors.grey),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _eventService.joinEvent(
        _currentEvent.id,
        widget.currentUser.uid,
        _currentEvent.requiresApproval,
        applicantName: widget.currentUser.fullName,
      );
      setState(() {
        if (_currentEvent.requiresApproval) {
          _currentEvent.pendingUserIds.add(widget.currentUser.uid);
        } else {
          _currentEvent.approvedUserIds.add(widget.currentUser.uid);
        }
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_currentEvent.requiresApproval ? 'Katılım isteği gönderildi!' : 'Etkinliğe katıldın!'), backgroundColor: Colors.green));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Hata: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _leaveEvent() async {
    setState(() => _isLoading = true);
    try {
      await _eventService.leaveEvent(_currentEvent.id, widget.currentUser.uid);
      setState(() {
        _currentEvent.approvedUserIds.remove(widget.currentUser.uid);
        _currentEvent.pendingUserIds.remove(widget.currentUser.uid);
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Etkinlikten ayrıldın.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Hata: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteEvent() async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Etkinliği İptal Et'),
        content: const Text('Bu etkinliği tamamen iptal edip silmek istediğinize emin misiniz?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(context);
              setState(() => _isLoading = true);
              try {
                await FirebaseFirestore.instance.collection('events').doc(_currentEvent.id).delete();
                if (mounted) {
                  Navigator.pop(context);
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Etkinlik başarıyla silindi.')));
                }
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Silme hatası: $e')));
              } finally {
                setState(() => _isLoading = false);
              }
            },
            child: const Text('Evet, Sil', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showEventOptions(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(10))),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.blue.withOpacity(0.1), shape: BoxShape.circle), child: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.blue)),
                  title: Text('Grup Sohbetini Aç', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black)),
                  trailing: Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
                  onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => EventChatScreen(event: _currentEvent, currentUser: widget.currentUser, openedFromDetail: true))); },
                ),
                ListTile(
                  leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: _primaryColor.withOpacity(0.1), shape: BoxShape.circle), child: Icon(Icons.group_add_rounded, color: _primaryColor)),
                  title: Text('Katılım İsteklerini Gör', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black)),
                  subtitle: Text('${_currentEvent.pendingUserIds.length} bekleyen istek var', style: TextStyle(color: Colors.grey.shade500)),
                  trailing: Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
                  onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => EventRequestsScreen(currentUser: widget.currentUser))); },
                ),
                ListTile(
                  leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.red.withOpacity(0.1), shape: BoxShape.circle), child: const Icon(Icons.delete_forever_rounded, color: Colors.red)),
                  title: const Text('Etkinliği İptal Et', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                  subtitle: Text('Etkinliği kalıcı olarak siler', style: TextStyle(color: Colors.grey.shade500)),
                  onTap: _deleteEvent,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeaderImage(String category, double height) {
    return EventCoverImage(
      imageUrl: _currentEvent.coverImage,
      category: category,
      height: height,
      width: double.infinity,
      cacheWidth: 900,
      fallbackIconSize: 50,
    );
  }

  String _monthName(int month) {
    const months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
    return months[month - 1];
  }

  void _openUserProfileById(String userId) async {
    try {
      if (userId == widget.currentUser.uid) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfileScreen(currentUser: widget.currentUser),
          ),
        );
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
      _openUserProfile(user);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Profil açılırken hata oluştu: $e')),
        );
      }
    }
  }

  void _openUserProfile(UserModel user) {
    if (user.uid == widget.currentUser.uid) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfileScreen(currentUser: widget.currentUser),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => UserProfileScreen(user: user),
        ),
      );
    }
  }

  Future<void> _confirmAndRemoveParticipant(BuildContext sheetContext, UserModel user, EventModel liveEvent) async {
    final confirm = await showDialog<bool>(
      context: sheetContext,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Katılımcıyı Çıkar'),
        content: Text('${user.fullName} isimli kullanıcıyı etkinlikten çıkarmak istediğine emin misin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Çıkar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _eventService.removeParticipant(
        liveEvent.id,
        user.uid,
        eventTitle: liveEvent.title,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${user.fullName} etkinlikten çıkarıldı.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Çıkarma işlemi başarısız: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showParticipantsBottomSheet(BuildContext context, Color textColor, Color bgColor, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StreamBuilder<DocumentSnapshot>(
          stream: _eventStream,
          builder: (sheetCtx, eventSnapshot) {
            final liveEvent = (eventSnapshot.hasData &&
                    eventSnapshot.data!.exists &&
                    eventSnapshot.data!.data() != null)
                ? EventModel.fromMap(
                    eventSnapshot.data!.data()! as Map<String, dynamic>,
                    eventSnapshot.data!.id,
                  )
                : _currentEvent;
            final isViewerHost = widget.currentUser.uid == liveEvent.hostId;
            final participantIds = {liveEvent.hostId, ...liveEvent.approvedUserIds}.toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Etkinlik Katılımcıları',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${liveEvent.approvedUserIds.length} kişi onaylı katılıyor',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade500,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, color: textColor),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: FutureBuilder<List<UserModel>>(
                      future: _fetchUsersByIds(participantIds),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                          return Center(child: CircularProgressIndicator(color: _primaryColor));
                        }
                        final users = snapshot.data ?? [];

                        if (users.isEmpty) {
                          return Center(
                            child: Text(
                              'Henüz katılımcı bulunmuyor.',
                              style: TextStyle(color: Colors.grey.shade500),
                            ),
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          itemCount: users.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final user = users[index];
                            final isHostUser = user.uid == liveEvent.hostId;
                            final isMe = user.uid == widget.currentUser.uid;
                            final canRemove = isViewerHost && !isHostUser;

                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _openUserProfile(user);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF252525) : Colors.grey.shade50,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: isDark ? Colors.white10 : Colors.grey.shade200),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 24,
                                        backgroundColor: _primaryColor.withValues(alpha: 0.15),
                                        child: Text(
                                          user.fullName.isNotEmpty ? user.fullName[0].toUpperCase() : '?',
                                          style: TextStyle(
                                            color: _primaryColor,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 18,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    user.fullName,
                                                    style: TextStyle(
                                                      fontWeight: FontWeight.w800,
                                                      fontSize: 15,
                                                      color: textColor,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (isHostUser) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: _primaryColor.withValues(alpha: 0.15),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      'Düzenleyen',
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.bold,
                                                        color: _primaryColor,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                if (isMe) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: Colors.green.withValues(alpha: 0.15),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: const Text(
                                                      'Sen',
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.bold,
                                                        color: Colors.green,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              user.department.isNotEmpty
                                                  ? '${user.department} • ${user.grade}. Sınıf'
                                                  : 'Öğrenci',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey.shade500,
                                                fontWeight: FontWeight.w500,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (canRemove)
                                        IconButton(
                                          tooltip: 'Etkinlikten Çıkar',
                                          icon: const Icon(Icons.person_remove_rounded, color: Colors.redAccent, size: 22),
                                          onPressed: () => _confirmAndRemoveParticipant(sheetCtx, user, liveEvent),
                                        )
                                      else
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          color: Colors.grey.shade400,
                                          size: 22,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final bgColor = isDark ? const Color(0xFF151112) : Colors.white;

    return StreamBuilder<DocumentSnapshot>(
      stream: _eventStream,
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data!.exists && snapshot.data!.data() != null) {
          _currentEvent = EventModel.fromMap(
            snapshot.data!.data()! as Map<String, dynamic>,
            snapshot.data!.id,
          );
          final nextKey = _currentEvent.approvedUserIds.toSet().join(',');
          if (nextKey != _loadedParticipantsKey) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _syncParticipants(_currentEvent.approvedUserIds);
            });
          }
        }

        final isHost = _currentEvent.hostId == widget.currentUser.uid;
        final isApproved = _currentEvent.approvedUserIds.contains(widget.currentUser.uid);
        final isPending = _currentEvent.pendingUserIds.contains(widget.currentUser.uid);

        return Scaffold(
          backgroundColor: bgColor,
          body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            backgroundColor: bgColor,
            elevation: 0,
            leading: Padding(
              padding: const EdgeInsets.all(8.0),
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  decoration: BoxDecoration(color: Colors.black.withOpacity(0.4), shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  _buildHeaderImage(_currentEvent.category, 300),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Colors.black.withOpacity(0.5), Colors.transparent, bgColor],
                        stops: const [0.0, 0.5, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_currentEvent.title, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: textColor, letterSpacing: -0.5, height: 1.1)),
                  const SizedBox(height: 24),

                  _buildListTileInfo(
                    icon: Icons.calendar_month_rounded,
                    title: '${_currentEvent.eventDate.day} ${_monthName(_currentEvent.eventDate.month)} ${DateFormat('yyyy').format(_currentEvent.eventDate)}',
                    subtitle: '${DateFormat('HH:mm').format(_currentEvent.eventDate)} - ${DateFormat('HH:mm').format(_currentEvent.endDate)}',
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),

                  _buildLocationSection(isDark),
                  const SizedBox(height: 32),

                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _openUserProfileById(_currentEvent.hostId),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: isDark ? Colors.transparent : Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: _primaryColor.withValues(alpha: 0.1),
                            child: Text(
                              _currentEvent.hostName.isNotEmpty ? _currentEvent.hostName[0].toUpperCase() : '?',
                              style: TextStyle(color: _primaryColor, fontWeight: FontWeight.w900, fontSize: 22),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Düzenleyen', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade500)),
                                const SizedBox(height: 2),
                                Text(_currentEvent.hostName, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: textColor)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: _primaryColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Profili Gör',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _primaryColor),
                                ),
                                const SizedBox(width: 4),
                                Icon(Icons.arrow_forward_ios_rounded, size: 12, color: _primaryColor),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Text('Katılımcılar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: textColor)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _primaryColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_currentEvent.currentCount} / ${_currentEvent.maxCapacity}',
                              style: TextStyle(fontWeight: FontWeight.w900, color: _primaryColor, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: () => _showParticipantsBottomSheet(context, textColor, bgColor, isDark),
                        icon: Icon(Icons.people_alt_outlined, size: 16, color: _primaryColor),
                        label: Text(
                          'Tümünü Gör',
                          style: TextStyle(fontWeight: FontWeight.bold, color: _primaryColor, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (_isLoadingParticipants && _cachedParticipants.isEmpty)
                    const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
                  else if (_cachedParticipants.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Text('Henüz katılan olmadı.', style: TextStyle(color: Colors.grey.shade500, fontStyle: FontStyle.italic)),
                    )
                  else
                    SizedBox(
                      height: 72,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _cachedParticipants.length,
                        itemBuilder: (context, index) {
                          final user = _cachedParticipants[index];
                          final name = user.fullName.isNotEmpty ? user.fullName : '?';
                          final firstName = name.split(' ').first;

                          return GestureDetector(
                            onTap: () => _openUserProfile(user),
                            child: Container(
                              margin: const EdgeInsets.only(right: 14),
                              child: Column(
                                children: [
                                  CircleAvatar(
                                    radius: 22,
                                    backgroundColor: _primaryColor.withValues(alpha: 0.15),
                                    child: Text(
                                      name[0].toUpperCase(),
                                      style: TextStyle(color: _primaryColor, fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  SizedBox(
                                    width: 54,
                                    child: Text(
                                      firstName,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark ? Colors.white70 : Colors.black87,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                  const SizedBox(height: 100),
                ],
              ),
            ),
          )
        ],
      ),

      bottomSheet: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          border: Border(top: BorderSide(color: isDark ? Colors.transparent : Colors.grey.shade200)),
        ),
        child: SafeArea(
          child: Row(
            children: [
              if (isHost) ...[
                _buildChatIconButton(),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _showEventOptions(context, isDark),
                    style: ElevatedButton.styleFrom(backgroundColor: _primaryColor, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    child: const Text('Etkinliği Yönet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ] else if (isApproved) ...[
                _buildChatIconButton(),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _leaveEvent,
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.red), padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    child: const Text('Ayrıl', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ] else if (isPending) ...[
                Expanded(
                  child: ElevatedButton(
                    onPressed: null,
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    child: const Text('İstek Gönderildi (Beklemede)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  ),
                ),
              ] else ...[
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _joinEvent,
                    style: ElevatedButton.styleFrom(backgroundColor: _primaryColor, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    child: _isLoading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : Text(_currentEvent.requiresApproval ? 'Katılım İsteği Gönder' : 'Hemen Katıl', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ]
            ],
          ),
        ),
      ),
    );
      },
    );
  }

  Widget _buildChatIconButton() {
    return IconButton(
      tooltip: 'Sohbet Odası',
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EventChatScreen(
            event: _currentEvent,
            currentUser: widget.currentUser,
            openedFromDetail: true,
          ),
        ),
      ),
      icon: Icon(Icons.chat_bubble_outline_rounded, color: _primaryColor, size: 28),
    );
  }

  Widget _buildLocationSection(bool isDark) {
    final hasCoordinates =
        !_currentEvent.isOnline && _currentEvent.latitude != null && _currentEvent.longitude != null;

    final tile = _buildListTileInfo(
      icon: _currentEvent.isOnline ? Icons.videocam_rounded : Icons.location_on_rounded,
      title: _currentEvent.locationName,
      subtitle: _currentEvent.isOnline
          ? 'Online Etkinlik'
          : (hasCoordinates ? 'Haritada görmek için dokunun' : 'Sivas Cumhuriyet Üniversitesi'),
      isDark: isDark,
      trailing: hasCoordinates
          ? Icon(Icons.map_outlined, color: _primaryColor, size: 22)
          : null,
    );

    if (_currentEvent.isOnline) return tile;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        if (hasCoordinates) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => EventLocationMapScreen(event: _currentEvent),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bu etkinlik için harita konumu eklenmemiş.')),
          );
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: tile,
      ),
    );
  }

  Widget _buildListTileInfo({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: _primaryColor.withOpacity(0.1), borderRadius: BorderRadius.circular(16)),
          child: Icon(icon, color: _primaryColor, size: 24),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 13, color: Colors.grey.shade500, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing,
        ],
      ],
    );
  }
}
