import 'package:flutter/material.dart';
import '../../models/event_model.dart';
import '../../models/user_model.dart';
import '../../services/event_service.dart';
import 'event_detail_screen.dart';

class SavedEventsScreen extends StatefulWidget {
  final UserModel currentUser;

  const SavedEventsScreen({super.key, required this.currentUser});

  @override
  State<SavedEventsScreen> createState() => _SavedEventsScreenState();
}

class _SavedEventsScreenState extends State<SavedEventsScreen> {
  final EventService _eventService = EventService();
  final Color _primaryColor = const Color(0xFF6A1221);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: Text(
          'Kaydedilenler',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: textColor,
            letterSpacing: -0.5,
          ),
        ),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textColor, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      // Kullanıcının kayıtlı ID listesini dinliyoruz
      body: StreamBuilder<List<String>>(
        stream: _eventService.getSavedEventIds(widget.currentUser.uid),
        builder: (context, savedSnapshot) {
          if (savedSnapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: _primaryColor));
          }

          final savedIds = savedSnapshot.data ?? [];

          if (savedIds.isEmpty) {
            return _buildEmptyState(textColor, isDark);
          }

          // Kayıtlı ID'ler ile tüm açık etkinlikleri eşleştiriyoruz
          return StreamBuilder<List<EventModel>>(
            stream: _eventService.getOpenEvents(),
            builder: (context, eventSnapshot) {
              if (eventSnapshot.connectionState == ConnectionState.waiting) {
                return Center(child: CircularProgressIndicator(color: _primaryColor));
              }

              final allEvents = eventSnapshot.data ?? [];
              final savedEvents = allEvents.where((e) => savedIds.contains(e.id)).toList();

              if (savedEvents.isEmpty) {
                return _buildEmptyState(textColor, isDark);
              }

              return ListView.builder(
                padding: const EdgeInsets.only(top: 10, bottom: 40),
                itemCount: savedEvents.length,
                itemBuilder: (context, index) {
                  final event = savedEvents[index];
                  return _buildSavedEventCard(event, isDark);
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildEmptyState(Color textColor, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.bookmark_border_rounded, size: 60, color: Colors.grey.shade400),
          ),
          const SizedBox(height: 20),
          Text(
            'Henüz etkinlik kaydetmedin',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: textColor),
          ),
          const SizedBox(height: 8),
          Text(
            'Keşfet bölümünden kalp veya kaydet butonuna dokunarak\nilgini çeken etkinlikleri buraya ekleyebilirsin.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  Widget _buildSavedEventCard(EventModel event, bool isDark) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EventDetailScreen(event: event, currentUser: widget.currentUser),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
          ],
          border: isDark ? Border.all(color: Colors.white12) : null,
        ),
        child: Row(
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.horizontal(left: Radius.circular(20)),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
                child: _fallbackImage(event.category),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: isDark ? Colors.white : Colors.black87,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          event.isOnline ? Icons.videocam_rounded : Icons.location_on_rounded,
                          size: 14,
                          color: _primaryColor,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            event.locationName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: Icon(Icons.bookmark_rounded, color: _primaryColor, size: 26),
              tooltip: 'Kaydı Kaldır',
              onPressed: () async {
                await _eventService.toggleSaveEvent(widget.currentUser.uid, event.id);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Etkinlik kaydedilenlerden çıkarıldı.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackImage(String category) {
    final value = category.toLowerCase();
    String assetPath = 'assets/images/event_general.jpg';
    IconData fallbackIcon = Icons.celebration_rounded;

    if (value.contains('spor') || value.contains('futbol')) {
      assetPath = 'assets/images/event_sports.jpg';
      fallbackIcon = Icons.fitness_center_rounded;
    } else if (value.contains('müzik') || value.contains('konser')) {
      assetPath = 'assets/images/event_music.jpg';
      fallbackIcon = Icons.music_note_rounded;
    } else if (value.contains('sinema') || value.contains('film')) {
      assetPath = 'assets/images/event_cinema.jpg';
      fallbackIcon = Icons.movie_rounded;
    } else if (value.contains('oyun')) {
      assetPath = 'assets/images/event_game.jpg';
      fallbackIcon = Icons.sports_esports_rounded;
    } else if (value.contains('kahve') || value.contains('sohbet')) {
      assetPath = 'assets/images/event_coffee.jpg';
      fallbackIcon = Icons.coffee_rounded;
    }

    return Image.asset(
      assetPath,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => Container(
        color: _primaryColor,
        child: Center(
          child: Icon(fallbackIcon, color: Colors.white70, size: 28),
        ),
      ),
    );
  }
}
