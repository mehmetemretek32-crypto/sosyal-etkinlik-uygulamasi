import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../models/user_model.dart';
import '../../models/event_model.dart';
import '../../services/event_service.dart';
import '../auth/login_screen.dart';
import 'edit_profile_screen.dart';
import 'settings_screen.dart';
import 'saved_events_screen.dart';
import 'event_detail_screen.dart';

class ProfileScreen extends StatelessWidget {
  final UserModel currentUser;

  const ProfileScreen({super.key, required this.currentUser});

  String get _calculatedAge {
    if (currentUser.birthDate == null) return 'Belirtilmedi';
    final today = DateTime.now();
    int age = today.year - currentUser.birthDate!.year;
    if (today.month < currentUser.birthDate!.month ||
        (today.month == currentUser.birthDate!.month && today.day < currentUser.birthDate!.day)) {
      age--;
    }
    return age.toString();
  }

  Future<void> _signOut(BuildContext context) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Çıkış Yap', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        content: const Text('Hesabından çıkış yapmak istediğine emin misin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('İptal', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, elevation: 0),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (!context.mounted) return;
              Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (route) => false);
            },
            child: const Text('Çıkış Yap', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = const Color(0xFF6A1221);
    final bgColor = isDark ? const Color(0xFF121212) : const Color(0xFFFAFAFA);
    final textColor = isDark ? Colors.white : Colors.black87;

    String initials = '';
    if (currentUser.fullName.isNotEmpty) {
      var nameParts = currentUser.fullName.trim().split(' ');
      if (nameParts.length > 1) {
        initials = '${nameParts[0][0]}${nameParts[1][0]}'.toUpperCase();
      } else {
        initials = nameParts[0][0].toUpperCase();
      }
    }

    return Scaffold(
      backgroundColor: bgColor,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 280.0,
            pinned: true,
            backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            elevation: 0,
            actions: [
              IconButton(
                icon: Icon(Icons.edit_outlined, color: isDark ? Colors.white : Colors.black87),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditProfileScreen(currentUser: currentUser))),
              ),
              const SizedBox(width: 8),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          primaryColor.withOpacity(0.8),
                          primaryColor.withOpacity(0.4),
                          Colors.orange.withOpacity(0.3)
                        ],
                      ),
                    ),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 40),
                      Container(
                        width: 100, height: 100,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 10)],
                        ),
                        child: Center(
                          child: Text(initials, style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: primaryColor)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(currentUser.fullName, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.5)),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.location_on_outlined, color: Colors.white70, size: 16),
                          SizedBox(width: 4),
                          Text('Sivas Cumhuriyet Üniversitesi', style: TextStyle(fontSize: 14, color: Colors.white70, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Container(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: StreamBuilder<List<EventModel>>(
                stream: EventService().getOpenEvents(),
                builder: (context, snapshot) {
                  final events = snapshot.data ?? [];

                  final hostedCount = events
                      .where((e) => e.hostId == currentUser.uid)
                      .length;

                  final joinedCount = events
                      .where((e) =>
                  e.hostId != currentUser.uid &&
                      e.approvedUserIds.contains(currentUser.uid))
                      .length;

                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildStatItem('Katılım', '$joinedCount', textColor, isDark),
                      _buildStatDivider(),
                      _buildStatItem('Düzenlenen', '$hostedCount', textColor, isDark),
                    ],
                  );
                },
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Hakkımda', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: textColor)),
                      TextButton.icon(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditProfileScreen(currentUser: currentUser))),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Düzenle'),
                        style: TextButton.styleFrom(foregroundColor: primaryColor),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  Wrap(
                    spacing: 8, runSpacing: 8,
                    children: [
                      _buildInfoChip(Icons.school_outlined, currentUser.department.isNotEmpty ? currentUser.department : 'Bölüm Yok', isDark),
                      _buildInfoChip(Icons.menu_book_outlined, '${currentUser.grade}. Sınıf', isDark),
                      _buildInfoChip(Icons.cake_outlined, '$_calculatedAge Yaşında', isDark),
                      _buildInfoChip(Icons.person_outline, currentUser.gender, isDark),
                    ],
                  ),
                  const SizedBox(height: 16),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? Colors.white12 : Colors.grey.shade200),
                    ),
                    child: Text(
                      currentUser.bio.isNotEmpty ? currentUser.bio : 'Henüz kendinden bahsetmedin. "Düzenle" butonuna basarak bir biyografi ekleyebilirsin!',
                      style: TextStyle(
                        fontSize: 15, height: 1.5,
                        fontStyle: currentUser.bio.isEmpty ? FontStyle.italic : FontStyle.normal,
                        color: currentUser.bio.isEmpty ? Colors.grey : (isDark ? Colors.white70 : Colors.black87),
                      ),
                    ),
                  ),

                  const SizedBox(height: 32),

                  Row(
                    children: [
                      Text('İlgi Alanları', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: textColor)),
                      const SizedBox(width: 8),
                      const Icon(Icons.auto_awesome_rounded, color: Colors.amber, size: 20),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (currentUser.interests.isNotEmpty)
                    Wrap(
                      spacing: 8, runSpacing: 8,
                      children: currentUser.interests.map((interest) => _buildInterestChip(interest, isDark)).toList(),
                    )
                  else
                    const Text('Henüz ilgi alanı eklenmedi.', style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)),

                  const SizedBox(height: 36),

                  Row(
                    children: [
                      Icon(Icons.history_rounded, color: primaryColor, size: 22),
                      const SizedBox(width: 8),
                      Text('Geçmiş Etkinliklerim', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: textColor)),
                    ],
                  ),
                  const SizedBox(height: 12),

                  StreamBuilder<List<EventModel>>(
                    stream: EventService().getOpenEvents(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) return const Center(child: Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()));

                      final now = DateTime.now();
                      final pastEvents = snapshot.data!.where((event) {
                        final isMyEvent = event.hostId == currentUser.uid || event.approvedUserIds.contains(currentUser.uid);
                        return isMyEvent && event.eventDate.isBefore(now);
                      }).toList();

                      pastEvents.sort((a, b) => b.eventDate.compareTo(a.eventDate));

                      if (pastEvents.isEmpty) {
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: isDark ? Colors.white12 : Colors.grey.shade200),
                          ),
                          child: Center(
                            child: Text('Henüz tamamlanmış bir etkinliğin bulunmuyor.', style: TextStyle(color: Colors.grey.shade500, fontSize: 13, fontWeight: FontWeight.w500)),
                          ),
                        );
                      }

                      return Column(
                        children: pastEvents.map((event) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: isDark ? Colors.white12 : Colors.grey.shade200),
                            ),
                            child: ListTile(
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EventDetailScreen(event: event, currentUser: currentUser))),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              leading: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(color: Colors.grey.withOpacity(0.12), shape: BoxShape.circle),
                                child: const Icon(Icons.check_circle_outline_rounded, color: Colors.grey, size: 22),
                              ),
                              title: Text(event.title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isDark ? Colors.white : Colors.black87), maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                '${DateFormat('dd MMM yyyy', 'tr').format(event.eventDate)} • ${event.locationName}',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                                maxLines: 1,
                              ),
                              trailing: Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),

                  const SizedBox(height: 36),

                  Text('Hesap Yönetimi', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: textColor)),
                  const SizedBox(height: 16),

                  _buildMeetupStyleCard(
                    title: 'Kaydedilen Etkinlikler',
                    subtitle: 'Favoriye aldığın etkinlikleri incele',
                    icon: Icons.bookmark_rounded,
                    iconBgColor: const Color(0xFF8672D3),
                    isDark: isDark,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SavedEventsScreen(currentUser: currentUser))),
                  ),

                  _buildMeetupStyleCard(
                    title: 'Ayarlar',
                    subtitle: 'Hesap tercihleri ve bildirimler',
                    icon: Icons.settings_rounded,
                    iconBgColor: const Color(0xFFD3A272),
                    isDark: isDark,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                  ),

                  const SizedBox(height: 24),

                  Center(
                    child: TextButton(
                      onPressed: () => _signOut(context),
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
                      child: const Text('Hesaptan Çıkış Yap', style: TextStyle(color: Colors.redAccent, fontSize: 15, fontWeight: FontWeight.bold)),
                    ),
                  ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color textColor, bool isDark) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: textColor)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 13, color: isDark ? Colors.white60 : Colors.black54, fontWeight: FontWeight.w500)),
      ],
    );
  }

  Widget _buildStatDivider() {
    return Container(height: 30, width: 1, color: Colors.grey.withOpacity(0.2));
  }

  Widget _buildInfoChip(IconData icon, String label, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2C2C2C) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.grey.shade500),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : Colors.black87)),
        ],
      ),
    );
  }

  Widget _buildInterestChip(String label, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white12 : Colors.grey.shade300),
      ),
      child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.white70 : Colors.black87)),
    );
  }

  Widget _buildMeetupStyleCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconBgColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.transparent : Colors.grey.shade200),
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 44, height: 44,
          decoration: BoxDecoration(color: iconBgColor.withOpacity(0.15), shape: BoxShape.circle),
          child: Icon(icon, color: iconBgColor, size: 24),
        ),
        title: Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: isDark ? Colors.white : Colors.black87)),
        subtitle: Text(subtitle, style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
        trailing: Icon(Icons.arrow_forward_ios_rounded, color: Colors.grey.shade400, size: 16),
      ),
    );
  }
}
