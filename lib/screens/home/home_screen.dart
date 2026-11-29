import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';

import '../../models/event_model.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../services/event_service.dart';
import 'event_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _authService = AuthService();
  final _eventService = EventService();

  UserModel? _currentUser;
  bool _isLoading = true;

  final Color _primaryColor = const Color(0xFF6A1221);

  @override
  void initState() {
    super.initState();
    _loadUser();
    _checkLocationPermission();
  }

  Future<void> _checkLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      await Geolocator.requestPermission();
    }
  }

  Future<void> _loadUser() async {
    final user = await _authService.getCurrentUserProfile();
    if (mounted) {
      setState(() {
        _currentUser = user;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isLoading || _currentUser == null) {
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF151112) : const Color(0xFFF8F5F3),
        body: Center(child: CircularProgressIndicator(color: _primaryColor)),
      );
    }

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF151112) : const Color(0xFFF8F5F3),
      body: SafeArea(
        child: StreamBuilder<List<EventModel>>(
          stream: _eventService.getOpenEvents(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Etkinlikler yüklenirken bir hata oluştu.', style: TextStyle(color: isDark ? Colors.white70 : Colors.black87)));
            }

            if (!snapshot.hasData) {
              return Center(child: CircularProgressIndicator(color: _primaryColor));
            }

            final now = DateTime.now();

            final myActiveEvents = snapshot.data!.where((event) {
              final isMyEvent = event.hostId == _currentUser!.uid || event.approvedUserIds.contains(_currentUser!.uid);
              final isOngoing = !event.eventDate.isBefore(now);
              return isMyEvent && isOngoing;
            }).toList();

            myActiveEvents.sort((a, b) => a.eventDate.compareTo(b.eventDate));

            return RefreshIndicator(
              color: _primaryColor,
              onRefresh: () async {
                setState(() {});
                await Future.delayed(const Duration(milliseconds: 500));
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 35),
                children: [
                  _buildTopBar(isDark),
                  const SizedBox(height: 24),
                  _buildWelcomeSection(isDark),
                  const SizedBox(height: 24),

                  if (myActiveEvents.isNotEmpty)
                    _buildFeaturedEvent(myActiveEvents.first, isDark),

                  if (myActiveEvents.isNotEmpty)
                    const SizedBox(height: 30),

                  _buildSectionTitle(
                    title: 'Mevcut Etkinliklerim',
                    subtitle: myActiveEvents.isEmpty
                        ? 'Şu anda katıldığın veya düzenlediğin aktif bir etkinlik yok'
                        : '${myActiveEvents.length} aktif etkinliğin bulunuyor',
                    isDark: isDark,
                  ),

                  const SizedBox(height: 14),

                  if (myActiveEvents.isEmpty)
                    _buildEmptyState(
                      message: 'Aktif bir etkinliğin bulunmuyor.',
                      subtitle: 'Keşfet bölümünden yeni etkinliklere katılabilir veya kendin oluşturabilirsin.',
                      icon: Icons.event_available_outlined,
                      isDark: isDark,
                    )
                  else
                    ...myActiveEvents.map(
                          (event) => _buildModernEventCard(event, isDark),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: _primaryColor.withOpacity(0.1), borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.school_rounded, color: _primaryColor, size: 22),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cumhuriyet Üniversitesi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: isDark ? Colors.white : Colors.black87)),
                Text('Sosyal Kampüs', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: isDark ? Colors.white54 : Colors.grey.shade600)),
              ],
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: Colors.green.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
          child: Row(
            children: [
              Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              const Text('Kampüs Aktif', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWelcomeSection(bool isDark) {
    final firstName = _currentUser!.fullName.trim().split(' ').first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Merhaba, $firstName 👋', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: isDark ? Colors.white : Colors.black87, letterSpacing: -0.5)),
        const SizedBox(height: 6),
        Text('Bugün kampüste senin için neler var göz at!', style: TextStyle(fontSize: 14, color: isDark ? Colors.white60 : Colors.grey.shade600, height: 1.3)),
      ],
    );
  }

  Widget _buildSectionTitle({required String title, required String subtitle, required bool isDark}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: isDark ? Colors.white : Colors.black87, letterSpacing: -0.3)),
        const SizedBox(height: 4),
        Text(subtitle, style: TextStyle(fontSize: 13, color: isDark ? Colors.white54 : Colors.grey.shade600)),
      ],
    );
  }

  Widget _buildFeaturedEvent(EventModel event, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF241C1D) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
        boxShadow: [
          if (!isDark) BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 15, offset: const Offset(0, 6)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EventDetailScreen(event: event, currentUser: _currentUser!))),
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: _buildEventImage(event.category, width: 80, height: 80),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: _primaryColor.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                        child: Text('En Yakın Etkinliğin', style: TextStyle(color: _primaryColor, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 6),
                      Text(event.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: isDark ? Colors.white : Colors.black87), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text(DateFormat('d MMMM • HH:mm', 'tr').format(event.eventDate), style: TextStyle(fontSize: 12, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernEventCard(EventModel event, bool isDark) {
    final isHost = event.hostId == _currentUser!.uid;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF241C1D) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
        boxShadow: [
          if (!isDark) BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EventDetailScreen(event: event, currentUser: _currentUser!))),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: _buildEventImage(event.category, width: 64, height: 64),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (isHost)
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: Colors.blue.withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
                              child: const Text('Senin', style: TextStyle(color: Colors.blue, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          Expanded(
                            child: Text(event.title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: isDark ? Colors.white : Colors.black87), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(DateFormat('d MMMM yyyy • HH:mm', 'tr').format(event.eventDate), style: TextStyle(fontSize: 12, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(event.locationName, style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState({required String message, required String subtitle, required IconData icon, required bool isDark}) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF241C1D) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(message, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(subtitle, style: TextStyle(fontSize: 13, color: isDark ? Colors.white54 : Colors.grey.shade600), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildEventImage(String category, {required double height, double? width}) {
    final cat = category.toLowerCase();
    String url = 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?auto=format&fit=crop&w=800&q=80';
    IconData fallbackIcon = Icons.celebration_rounded;

    if (cat.contains('spor') || cat.contains('futbol')) {
      url = 'https://images.unsplash.com/photo-1461896836934-ffe607ba8211?auto=format&fit=crop&w=800&q=80';
      fallbackIcon = Icons.fitness_center_rounded;
    } else if (cat.contains('müzik') || cat.contains('konser')) {
      url = 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?auto=format&fit=crop&w=800&q=80';
      fallbackIcon = Icons.music_note_rounded;
    } else if (cat.contains('eğitim') || cat.contains('seminer')) {
      url = 'https://images.unsplash.com/photo-1523240795612-9a054b0db644?auto=format&fit=crop&w=800&q=80';
      fallbackIcon = Icons.school_rounded;
    } else if (cat.contains('oyun')) {
      url = 'https://images.unsplash.com/photo-1511512578047-dfb367046420?auto=format&fit=crop&w=800&q=80';
      fallbackIcon = Icons.sports_esports_rounded;
    } else if (cat.contains('yemek') || cat.contains('kahve')) {
      url = 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?auto=format&fit=crop&w=800&q=80';
      fallbackIcon = Icons.restaurant_rounded;
    }

    return Image.network(
      url,
      height: height,
      width: width ?? double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          height: height,
          width: width ?? double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_primaryColor, _primaryColor.withOpacity(0.7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Center(child: Icon(fallbackIcon, color: Colors.white70, size: 28)),
        );
      },
    );
  }
}
