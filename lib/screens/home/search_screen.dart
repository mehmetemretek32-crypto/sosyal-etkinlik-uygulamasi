import 'package:flutter/material.dart';
import '../../models/event_model.dart';
import '../../models/user_model.dart';
import '../../services/event_service.dart';
import 'event_detail_screen.dart';
import 'events_map_screen.dart';

class CategoryItem {
  final String name;
  final IconData icon;

  CategoryItem(this.name, this.icon);
}

class SearchScreen extends StatefulWidget {
  final UserModel currentUser;

  const SearchScreen({super.key, required this.currentUser});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _eventService = EventService();
  final Color _primaryColor = const Color(0xFF6A1221);

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  String _selectedCategory = 'Tüm Etkinlikler';

  // --- FİLTRE DEĞİŞKENLERİ ---
  bool _filterOnlineOnly = false;
  bool _filterOfflineOnly = false;
  bool _filterAvailableOnly = false; // Kontenjanı dolmamış
  bool _filterUpcomingOnly = false;  // Tarihi geçmemiş
  String _sortBy = 'date_asc'; // date_asc | date_desc | capacity

  bool get _hasActiveFilter =>
      _filterOnlineOnly ||
      _filterOfflineOnly ||
      _filterAvailableOnly ||
      _filterUpcomingOnly ||
      _sortBy != 'date_asc';

  final List<CategoryItem> _categories = [
    CategoryItem('Tüm Etkinlikler', Icons.explore_rounded),
    CategoryItem('Eğlence', Icons.celebration_rounded),
    CategoryItem('Spor', Icons.emoji_events_rounded),
    CategoryItem('Eğitim', Icons.school_rounded),
    CategoryItem('Oyun', Icons.sports_esports_rounded),
    CategoryItem('Sohbet', Icons.forum_rounded),
    CategoryItem('Yemek', Icons.restaurant_rounded),
    CategoryItem('Kültür', Icons.palette_rounded),
    CategoryItem('Müzik', Icons.music_note_rounded),
  ];

  final Set<String> _savedEventIds = {};
  final Set<String> _joiningEventIds = {};

  @override
  void initState() {
    super.initState();
    _loadSavedEvents();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim();
      });
    });
  }

  void _loadSavedEvents() {
    _eventService.getSavedEventIds(widget.currentUser.uid).listen((ids) {
      if (mounted) {
        setState(() {
          _savedEventIds.clear();
          _savedEventIds.addAll(ids);
        });
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _toggleSave(String eventId) async {
    final isSaved = await _eventService.toggleSaveEvent(widget.currentUser.uid, eventId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isSaved ? 'Etkinlik kaydedildi!' : 'Etkinlik kaydedilenlerden çıkarıldı.'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _shareEvent(EventModel event) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Etkinlik bağlantısı kopyalandı!'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _primaryColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        )
    );
  }

  Future<void> _handleDirectJoin(EventModel event) async {
    if (event.isExpired || event.isFull || _joiningEventIds.contains(event.id)) {
      return;
    }

    setState(() => _joiningEventIds.add(event.id));
    try {
      await _eventService.joinEvent(
        event.id,
        widget.currentUser.uid,
        event.requiresApproval,
        applicantName: widget.currentUser.fullName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            event.requiresApproval
                ? 'Katılım isteği gönderildi!'
                : 'Etkinliğe katıldın!',
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _joiningEventIds.remove(event.id));
      }
    }
  }

  // FİLTRE BOTTOM SHEET
  void _showFilterSheet() {
    bool tempOnline = _filterOnlineOnly;
    bool tempOffline = _filterOfflineOnly;
    bool tempAvailable = _filterAvailableOnly;
    bool tempUpcoming = _filterUpcomingOnly;
    String tempSort = _sortBy;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Widget filterChip(String label, bool value, VoidCallback onTap) {
              return GestureDetector(
                onTap: onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: value ? _primaryColor : (isDark ? const Color(0xFF2A2A2A) : Colors.grey.shade100),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: value ? _primaryColor : (isDark ? Colors.white12 : Colors.grey.shade300)),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: value ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              );
            }

            Widget sortChip(String label, String value) {
              return filterChip(label, tempSort == value, () => setSheetState(() => tempSort = value));
            }

            return Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(2))),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Filtrele', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: isDark ? Colors.white : Colors.black)),
                      TextButton(
                        onPressed: () => setSheetState(() {
                          tempOnline = false; tempOffline = false;
                          tempAvailable = false; tempUpcoming = false;
                          tempSort = 'date_asc';
                        }),
                        child: Text('Sıfırla', style: TextStyle(color: _primaryColor, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text('Etkinlik Türü', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: isDark ? Colors.white70 : Colors.black54)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    children: [
                      filterChip('🌐  Çevrimiçi', tempOnline, () => setSheetState(() { tempOnline = !tempOnline; if (tempOnline) tempOffline = false; })),
                      filterChip('📍  Yüz Yüze', tempOffline, () => setSheetState(() { tempOffline = !tempOffline; if (tempOffline) tempOnline = false; })),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text('Durum', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: isDark ? Colors.white70 : Colors.black54)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    children: [
                      filterChip('✅  Yer Var', tempAvailable, () => setSheetState(() => tempAvailable = !tempAvailable)),
                      filterChip('⏰  Yaklaşan', tempUpcoming, () => setSheetState(() => tempUpcoming = !tempUpcoming)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text('Sıralama', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: isDark ? Colors.white70 : Colors.black54)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    children: [
                      sortChip('📅  En Yakın', 'date_asc'),
                      sortChip('🕐  En Yeni', 'date_desc'),
                      sortChip('💺  En Çok Yer', 'capacity'),
                    ],
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _filterOnlineOnly = tempOnline;
                          _filterOfflineOnly = tempOffline;
                          _filterAvailableOnly = tempAvailable;
                          _filterUpcomingOnly = tempUpcoming;
                          _sortBy = tempSort;
                        });
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryColor,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      child: const Text('Uygula', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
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

  // YEREL GÖRSELLER İÇİN GÜVENLİ FONKSİYON
  String _getImageForCategory(String category) {    final value = category.toLowerCase();
    if (value.contains('spor') || value.contains('futbol')) return 'assets/images/event_sports.jpg';
    if (value.contains('müzik') || value.contains('konser')) return 'assets/images/event_music.jpg';
    if (value.contains('sinema') || value.contains('film')) return 'assets/images/event_cinema.jpg';
    if (value.contains('oyun')) return 'assets/images/event_game.jpg';
    if (value.contains('kahve') || value.contains('sohbet')) return 'assets/images/event_coffee.jpg';
    return 'assets/images/event_general.jpg';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black;
    final bgColor = isDark ? const Color(0xFF121212) : const Color(0xFFFAFAFA);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: [
                          if (!isDark) BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))
                        ],
                        border: isDark ? Border.all(color: Colors.white12) : null,
                      ),
                      child: TextField(
                        controller: _searchController,
                        style: TextStyle(color: textColor, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(
                          hintText: 'Kampüste etkinlik ara...',
                          hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 15, fontWeight: FontWeight.normal),
                          prefixIcon: Icon(Icons.search_rounded, color: Colors.grey.shade500),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                      boxShadow: [
                        if (!isDark) BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))
                      ],
                      border: isDark ? Border.all(color: Colors.white12) : null,
                    ),
                    child: IconButton(
                      icon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(Icons.tune_rounded, color: _hasActiveFilter ? _primaryColor : textColor),
                          if (_hasActiveFilter)
                            Positioned(
                              right: -2, top: -2,
                              child: Container(
                                width: 8, height: 8,
                                decoration: BoxDecoration(color: _primaryColor, shape: BoxShape.circle),
                              ),
                            ),
                        ],
                      ),
                      onPressed: _showFilterSheet,
                    ),
                  )
                ],
              ),
            ),

            SizedBox(
              height: 44,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final category = _categories[index];
                  final isSelected = _selectedCategory == category.name;

                  return GestureDetector(
                    onTap: () => setState(() => _selectedCategory = category.name),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: isSelected ? _primaryColor : (isDark ? const Color(0xFF1E1E1E) : Colors.white),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: isSelected ? _primaryColor : (isDark ? Colors.white12 : Colors.grey.shade300),
                          width: 1.5,
                        ),
                        boxShadow: isSelected
                            ? [BoxShadow(color: _primaryColor.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))]
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            category.icon,
                            size: 18,
                            color: isSelected ? Colors.white : (isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            category.name,
                            style: TextStyle(
                              color: isSelected ? Colors.white : (isDark ? Colors.grey.shade300 : Colors.black87),
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 12),
            Divider(height: 1, color: isDark ? Colors.white.withOpacity(0.05) : Colors.grey.shade200),

            Expanded(
              child: StreamBuilder<List<EventModel>>(
                stream: _eventService.getOpenEvents(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) return const Center(child: Text('Hata oluştu.'));
                  if (!snapshot.hasData) return Center(child: CircularProgressIndicator(color: _primaryColor));

                  final activeEvents = snapshot.data!.where((event) {
                    // Arama çubuğu filtresi
                    bool matchesSearch = _searchQuery.isEmpty || event.title.toLowerCase().contains(_searchQuery.toLowerCase());

                    // Kategori filtresi
                    bool matchesCategory = _selectedCategory == 'Tüm Etkinlikler' ||
                        event.category.trim().toLowerCase() == _selectedCategory.trim().toLowerCase();

                    // Gelişmiş filtreler
                    if (_filterOnlineOnly && !event.isOnline) return false;
                    if (_filterOfflineOnly && event.isOnline) return false;
                    if (_filterAvailableOnly && event.isFull) return false;
                    if (_filterUpcomingOnly && event.isExpired) return false;

                    return matchesSearch && matchesCategory;
                  }).toList();

                  // Sıralama
                  activeEvents.sort((a, b) {
                    if (_sortBy == 'date_desc') return b.eventDate.compareTo(a.eventDate);
                    if (_sortBy == 'capacity') return (b.maxCapacity - b.currentCount).compareTo(a.maxCapacity - a.currentCount);
                    // date_asc: önce aktif, sonra geçmiş
                    if (a.isExpired != b.isExpired) return a.isExpired ? 1 : -1;
                    return a.eventDate.compareTo(b.eventDate);
                  });

                  if (activeEvents.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_off_rounded, size: 60, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          Text('Bu kategoride etkinlik bulunamadı.', style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.bold, fontSize: 16)),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.only(top: 20, bottom: 80),
                    itemCount: activeEvents.length,
                    itemBuilder: (context, index) {
                      return _buildPremiumEventCard(activeEvents[index], isDark);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => EventsMapScreen(currentUser: widget.currentUser)));
        },
        backgroundColor: _primaryColor,
        elevation: 4,
        icon: const Icon(Icons.map_rounded, color: Colors.white),
        label: const Text('Haritayı Gör', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  Widget _buildPremiumEventCard(EventModel event, bool isDark) {
    final isSaved = _savedEventIds.contains(event.id);
    final seatsLeft = event.maxCapacity - event.currentCount;
    final isFull = seatsLeft <= 0;
    final isExpired = event.isExpired;

    // YENİ GÜVENLİ RESİM SEÇİCİ (NoSuchMethodError Çözümü)
    String? imageUrl;
    try {
      // Eğer modelinde coverImage varsa onu almaya çalış
      // ignore: avoid_dynamic_calls
      imageUrl = (event as dynamic).coverImage;
    } catch (_) {
      // Modelde henüz yoksa yerel resmi kullanmak için null bırak
    }

    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EventDetailScreen(event: event, currentUser: widget.currentUser))),
      child: Container(
        margin: const EdgeInsets.only(left: 16, right: 16, bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 200,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // RESİM GÖSTERİMİ (Güvenli Yöntem)
                    ColorFiltered(
                      colorFilter: isExpired
                          ? const ColorFilter.mode(Colors.grey, BlendMode.saturation)
                          : const ColorFilter.mode(Colors.transparent, BlendMode.multiply),
                      child: imageUrl != null && imageUrl.startsWith('http')
                          ? Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Image.asset(_getImageForCategory(event.category), fit: BoxFit.cover),
                            )
                          : Image.asset(
                              _getImageForCategory(event.category),
                              fit: BoxFit.cover,
                            ),
                    ),

                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withOpacity(0.4),
                            Colors.transparent,
                            Colors.black.withOpacity(0.2),
                          ],
                        ),
                      ),
                    ),

                    Positioned(
                      top: 16, left: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: isExpired ? Colors.grey.shade800.withValues(alpha: 0.85) : Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isExpired
                                  ? Icons.schedule_rounded
                                  : (isFull ? Icons.block_rounded : Icons.info_outline_rounded),
                              color: isExpired
                                  ? Colors.grey.shade300
                                  : (isFull ? Colors.redAccent : Colors.white),
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isExpired
                                  ? 'Katılma Süresi Geçti'
                                  : (isFull ? 'Dolu' : '$seatsLeft kişilik yer kaldı'),
                              style: TextStyle(
                                color: isExpired ? Colors.grey.shade200 : Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    Positioned(
                      top: 12, right: 12,
                      child: Row(
                        children: [
                          _buildOverlayIconBtn(Icons.ios_share_rounded, () => _shareEvent(event)),
                          const SizedBox(width: 8),
                          _buildOverlayIconBtn(
                            isSaved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                () => _toggleSave(event.id),
                            iconColor: isSaved ? Colors.redAccent : Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            Text(
              event.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: isExpired
                    ? Colors.grey
                    : (isDark ? Colors.white : Colors.black),
                letterSpacing: -0.5,
                height: 1.2,
              ),
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                Text(
                  '${_monthName(event.eventDate.month)} ${event.eventDate.day} • ${event.eventDate.hour.toString().padLeft(2, '0')}:${event.eventDate.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey.shade500),
                ),
                Text(' • ', style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.bold)),
                Icon(event.isOnline ? Icons.videocam_rounded : Icons.location_on_rounded, size: 16, color: isDark ? Colors.white70 : Colors.grey.shade700),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    event.locationName,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: isDark ? Colors.white70 : Colors.grey.shade800),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                Text(
                  'Düzenleyen: ${event.hostName}',
                  style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                ),
                Text(' • ', style: TextStyle(color: Colors.grey.shade500)),
                Text(
                  event.hostRating.toStringAsFixed(1),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.grey.shade300 : Colors.grey.shade700),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.star_rounded, size: 14, color: Colors.amber),
              ],
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                _buildAttendeesAvatars(event.currentCount, isDark),
                const SizedBox(width: 10),
                Text(
                  '${event.currentCount} kişi gidiyor',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                ),
              ],
            ),

            const SizedBox(height: 12),

            _buildCardJoinButton(event, isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildCardJoinButton(EventModel event, bool isDark) {
    final isHost = event.hostId == widget.currentUser.uid;
    final isApproved = event.approvedUserIds.contains(widget.currentUser.uid);
    final isPending = event.pendingUserIds.contains(widget.currentUser.uid);
    final isExpired = event.isExpired;
    final isFull = event.isFull;
    final isJoining = _joiningEventIds.contains(event.id);

    void openDetails() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EventDetailScreen(event: event, currentUser: widget.currentUser),
        ),
      );
    }

    if (isHost) {
      return Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton.icon(
          onPressed: openDetails,
          icon: Icon(Icons.settings_outlined, size: 15, color: _primaryColor),
          label: Text(
            'Yönet',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _primaryColor),
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(color: _primaryColor.withValues(alpha: 0.5)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }

    if (isApproved) {
      return Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton.icon(
          onPressed: openDetails,
          icon: const Icon(Icons.check_circle_rounded, size: 15, color: Colors.green),
          label: const Text(
            'Katıldın',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.green),
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(color: Colors.green.withValues(alpha: 0.5)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }

    if (isExpired) {
      return Align(
        alignment: Alignment.centerRight,
        child: ElevatedButton.icon(
          onPressed: null,
          icon: Icon(
            Icons.event_busy_rounded,
            size: 15,
            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
          ),
          label: Text(
            'Süresi Geçti',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
            ),
          ),
          style: ElevatedButton.styleFrom(
            disabledBackgroundColor: isDark ? const Color(0xFF2B2B2B) : Colors.grey.shade300,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }

    if (isPending) {
      return Align(
        alignment: Alignment.centerRight,
        child: ElevatedButton.icon(
          onPressed: null,
          icon: const Icon(Icons.hourglass_top_rounded, size: 15, color: Colors.orange),
          label: const Text(
            'Onay Bekleniyor',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.orange),
          ),
          style: ElevatedButton.styleFrom(
            disabledBackgroundColor: isDark ? const Color(0xFF2A241A) : Colors.orange.shade50,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }

    if (isFull) {
      return Align(
        alignment: Alignment.centerRight,
        child: ElevatedButton.icon(
          onPressed: null,
          icon: Icon(Icons.block_rounded, size: 15, color: Colors.grey.shade600),
          label: Text(
            'Kontenjan Doldu',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.grey.shade600),
          ),
          style: ElevatedButton.styleFrom(
            disabledBackgroundColor: isDark ? const Color(0xFF2B2B2B) : Colors.grey.shade300,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerRight,
      child: ElevatedButton.icon(
        onPressed: isJoining ? null : () => _handleDirectJoin(event),
        icon: isJoining
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
              )
            : Icon(
                event.requiresApproval ? Icons.send_rounded : Icons.add_circle_outline_rounded,
                size: 15,
                color: Colors.white,
              ),
        label: Text(
          isJoining
              ? 'İşleniyor...'
              : (event.requiresApproval ? 'İstek Gönder' : 'Katıl'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.white),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _primaryColor,
          disabledBackgroundColor: _primaryColor.withValues(alpha: 0.6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  Widget _buildOverlayIconBtn(IconData icon, VoidCallback onTap, {Color iconColor = Colors.white}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.4),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
    );
  }

  Widget _buildAttendeesAvatars(int count, bool isDark) {
    int displayCount = count > 3 ? 3 : count;
    if (displayCount == 0) return const SizedBox();

    return SizedBox(
      width: (displayCount * 22.0) + 8.0,
      height: 28,
      child: Stack(
        children: List.generate(displayCount, (index) {
          return Positioned(
            left: index * 16.0,
            child: Container(
              width: 28, height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _primaryColor.withOpacity(0.8 - (index * 0.2)),
                border: Border.all(color: isDark ? const Color(0xFF121212) : const Color(0xFFFAFAFA), width: 2),
              ),
              child: const Center(
                child: Text('?', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          );
        }),
      ),
    );
  }

  String _monthName(int month) {
    const months = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
    return months[month - 1];
  }
}