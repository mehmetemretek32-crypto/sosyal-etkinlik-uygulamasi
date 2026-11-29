import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../main.dart';
import '../auth/login_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final Color _primaryColor = const Color(0xFF6A1221); // İMZA BORDO
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  bool _notificationsEnabled = true;
  bool _showAcademicInfo = true;
  bool _showProfileToAttendees = true;
  bool _allowMessages = true;
  bool _isLoadingSettings = true;

  @override
  void initState() {
    super.initState();
    _loadUserSettings();
  }

  Future<void> _loadUserSettings() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _isLoadingSettings = false);
      return;
    }

    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      final data = doc.data();
      if (data != null && mounted) {
        final privacy = (data['privacySettings'] as Map<String, dynamic>?) ?? {};
        setState(() {
          _notificationsEnabled = data['notificationsEnabled'] ?? true;
          _showAcademicInfo = privacy['showAcademicInfo'] ?? true;
          _showProfileToAttendees = privacy['showProfileToAttendees'] ?? true;
          _allowMessages = privacy['allowMessages'] ?? true;
        });
      }
    } catch (_) {
      // Varsayılan değerlerle devam et
    } finally {
      if (mounted) setState(() => _isLoadingSettings = false);
    }
  }

  Future<void> _saveUserSetting(Map<String, dynamic> data) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    await _firestore.collection('users').doc(uid).set(data, SetOptions(merge: true));
  }

  void _showSnackBar(String message, {Color? backgroundColor}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<void> _toggleNotifications(bool value) async {
    setState(() => _notificationsEnabled = value);
    try {
      await _saveUserSetting({'notificationsEnabled': value});
      await FirebaseMessaging.instance.setAutoInitEnabled(value);
      _showSnackBar(
        value ? 'Bildirimler açıldı.' : 'Bildirimler kapatıldı.',
        backgroundColor: value ? Colors.green : Colors.grey.shade700,
      );
    } catch (e) {
      if (mounted) setState(() => _notificationsEnabled = !value);
      _showSnackBar('Bildirim ayarı kaydedilemedi: $e', backgroundColor: Colors.red);
    }
  }

  Future<void> _updateThemeMode(ThemeMode mode) async {
    themeNotifier.value = mode;
    final modeValue = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    try {
      await _saveUserSetting({'themeMode': modeValue});
    } catch (_) {}
    if (mounted) setState(() {});
  }

  String _themeModeLabel(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.dark => 'Karanlık mod açık',
      ThemeMode.system => 'Sistem temasına göre ayarlanır',
      ThemeMode.light => 'Aydınlık mod açık',
    };
  }

  void _showThemePickerSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Tema Seçimi',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                _buildThemeOption(
                  sheetContext,
                  title: 'Aydınlık Mod',
                  icon: Icons.light_mode_rounded,
                  mode: ThemeMode.light,
                ),
                _buildThemeOption(
                  sheetContext,
                  title: 'Karanlık Mod',
                  icon: Icons.dark_mode_rounded,
                  mode: ThemeMode.dark,
                ),
                _buildThemeOption(
                  sheetContext,
                  title: 'Sistem Teması',
                  icon: Icons.phone_android_rounded,
                  mode: ThemeMode.system,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildThemeOption(
    BuildContext sheetContext, {
    required String title,
    required IconData icon,
    required ThemeMode mode,
  }) {
    final selected = themeNotifier.value == mode;
    return ListTile(
      leading: Icon(icon, color: selected ? _primaryColor : Colors.grey),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          color: selected ? _primaryColor : null,
        ),
      ),
      trailing: selected ? Icon(Icons.check_circle_rounded, color: _primaryColor) : null,
      onTap: () async {
        Navigator.pop(sheetContext);
        await _updateThemeMode(mode);
      },
    );
  }

  Future<void> _showChangePasswordDialog() async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      _showSnackBar('Kullanıcı oturumu bulunamadı.', backgroundColor: Colors.red);
      return;
    }

    final formKey = GlobalKey<FormState>();
    final currentPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    bool obscureCurrent = true;
    bool obscureNew = true;
    bool isSubmitting = false;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text('Şifre Değiştir', style: TextStyle(fontWeight: FontWeight.w900)),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: currentPassCtrl,
                        obscureText: obscureCurrent,
                        decoration: InputDecoration(
                          labelText: 'Mevcut Şifre',
                          suffixIcon: IconButton(
                            icon: Icon(obscureCurrent ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setDialogState(() => obscureCurrent = !obscureCurrent),
                          ),
                        ),
                        validator: (v) => v == null || v.isEmpty ? 'Mevcut şifrenizi girin' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: newPassCtrl,
                        obscureText: obscureNew,
                        decoration: InputDecoration(
                          labelText: 'Yeni Şifre',
                          suffixIcon: IconButton(
                            icon: Icon(obscureNew ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setDialogState(() => obscureNew = !obscureNew),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Yeni şifreyi girin';
                          if (v.length < 6) return 'Şifre en az 6 karakter olmalı';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: confirmPassCtrl,
                        obscureText: obscureNew,
                        decoration: const InputDecoration(labelText: 'Yeni Şifre (Tekrar)'),
                        validator: (v) {
                          if (v != newPassCtrl.text) return 'Şifreler eşleşmiyor';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  setDialogState(() => isSubmitting = true);
                                  try {
                                    await _auth.sendPasswordResetEmail(email: user.email!);
                                    if (!dialogContext.mounted) return;
                                    Navigator.pop(dialogContext);
                                    _showSnackBar(
                                      '${user.email} adresine şifre sıfırlama bağlantısı gönderildi.',
                                      backgroundColor: Colors.green,
                                    );
                                  } catch (e) {
                                    setDialogState(() => isSubmitting = false);
                                    _showSnackBar('E-posta gönderilemedi: $e', backgroundColor: Colors.red);
                                  }
                                },
                          child: Text(
                            'E-postama sıfırlama bağlantısı gönder',
                            style: TextStyle(color: _primaryColor, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(dialogContext),
                  child: const Text('İptal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: _primaryColor),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() => isSubmitting = true);
                          try {
                            final credential = EmailAuthProvider.credential(
                              email: user.email!,
                              password: currentPassCtrl.text,
                            );
                            await user.reauthenticateWithCredential(credential);
                            await user.updatePassword(newPassCtrl.text);
                            if (!dialogContext.mounted) return;
                            Navigator.pop(dialogContext);
                            _showSnackBar('Şifreniz başarıyla güncellendi!', backgroundColor: Colors.green);
                          } on FirebaseAuthException catch (e) {
                            setDialogState(() => isSubmitting = false);
                            final msg = switch (e.code) {
                              'wrong-password' || 'invalid-credential' => 'Mevcut şifre hatalı.',
                              'weak-password' => 'Yeni şifre çok zayıf.',
                              'requires-recent-login' => 'Güvenlik nedeniyle tekrar giriş yapmanız gerekiyor.',
                              _ => 'Şifre güncellenemedi: ${e.message ?? e.code}',
                            };
                            _showSnackBar(msg, backgroundColor: Colors.red);
                          } catch (e) {
                            setDialogState(() => isSubmitting = false);
                            _showSnackBar('Bir hata oluştu: $e', backgroundColor: Colors.red);
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Güncelle', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );

    currentPassCtrl.dispose();
    newPassCtrl.dispose();
    confirmPassCtrl.dispose();
  }

  void _showPrivacyAndSecuritySheet() {
    final user = _auth.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> updatePrivacy(String key, bool value) async {
              setState(() {
                if (key == 'showAcademicInfo') _showAcademicInfo = value;
                if (key == 'showProfileToAttendees') _showProfileToAttendees = value;
                if (key == 'allowMessages') _allowMessages = value;
              });
              setSheetState(() {});
              try {
                await _saveUserSetting({
                  'privacySettings': {
                    'showAcademicInfo': _showAcademicInfo,
                    'showProfileToAttendees': _showProfileToAttendees,
                    'allowMessages': _allowMessages,
                  }
                });
              } catch (e) {
                _showSnackBar('Gizlilik ayarı kaydedilemedi.', backgroundColor: Colors.red);
              }
            }

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Gizlilik ve Güvenlik',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF282828) : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            user?.emailVerified == true ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                            color: user?.emailVerified == true ? Colors.green : Colors.orange,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user?.email ?? 'Bilinmeyen e-posta',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  user?.emailVerified == true
                                      ? 'Kampüs e-postası doğrulandı'
                                      : 'E-posta doğrulaması bekleniyor',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: _primaryColor,
                      title: const Text('Bölüm ve Sınıf Bilgimi Göster', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('Profilinde akademik bilgilerin görünsün'),
                      value: _showAcademicInfo,
                      onChanged: (v) => updatePrivacy('showAcademicInfo', v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: _primaryColor,
                      title: const Text('Katılımcılara Profilimi Göster', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('Katıldığın etkinliklerde diğer kullanıcılar profilini görebilir'),
                      value: _showProfileToAttendees,
                      onChanged: (v) => updatePrivacy('showProfileToAttendees', v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: _primaryColor,
                      title: const Text('Etkinlik Mesajlarına İzin Ver', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('Etkinlik organizatörleri sana ulaşabilsin'),
                      value: _allowMessages,
                      onChanged: (v) => updatePrivacy('allowMessages', v),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showHelpCenterSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final messageCtrl = TextEditingController();
    bool isSending = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade400,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Yardım Merkezi',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 12),
                      const ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text('Etkinliğe nasıl katılırım?', style: TextStyle(fontWeight: FontWeight.bold)),
                        children: [
                          Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Keşfet ekranındaki etkinlik kartında bulunan "Etkinliğe Katıl" veya "Katılım İsteği Gönder" butonuna dokunarak doğrudan katılabilirsin.',
                            ),
                          ),
                        ],
                      ),
                      const ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text('Süresi geçen etkinlikler neden gri?', style: TextStyle(fontWeight: FontWeight.bold)),
                        children: [
                          Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Başlangıç saati geçmiş etkinliklerin katılım süresi dolduğu için buton gri renkte görünür ve yeni katılım isteği gönderilemez.',
                            ),
                          ),
                        ],
                      ),
                      const ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text('Etkinlik nasıl oluştururum?', style: TextStyle(fontWeight: FontWeight.bold)),
                        children: [
                          Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Alt menünün ortasındaki "+" butonuna dokunarak kategori, konum, tarih ve kontenjan bilgilerini belirleyip etkinlik oluşturabilirsin.',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text('Bize Ulaş', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: messageCtrl,
                        maxLines: 3,
                        decoration: InputDecoration(
                          hintText: 'Sorununu veya önerini yaz...',
                          filled: true,
                          fillColor: isDark ? const Color(0xFF282828) : Colors.grey.shade100,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final uri = Uri(
                                  scheme: 'mailto',
                                  path: 'destek@dorduncu.app',
                                  queryParameters: {'subject': 'dördünCü Destek Talebi'},
                                );
                                if (await canLaunchUrl(uri)) {
                                  await launchUrl(uri);
                                } else {
                                  _showSnackBar('E-posta uygulaması açılamadı.');
                                }
                              },
                              icon: const Icon(Icons.email_outlined, size: 18),
                              label: const Text('E-posta'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primaryColor,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: isSending
                                  ? null
                                  : () async {
                                      final text = messageCtrl.text.trim();
                                      if (text.isEmpty) {
                                        _showSnackBar('Lütfen bir mesaj yazın.');
                                        return;
                                      }
                                      setSheetState(() => isSending = true);
                                      try {
                                        await _firestore.collection('support_tickets').add({
                                          'userId': _auth.currentUser?.uid,
                                          'email': _auth.currentUser?.email,
                                          'message': text,
                                          'status': 'open',
                                          'createdAt': FieldValue.serverTimestamp(),
                                        });
                                        if (!sheetContext.mounted) return;
                                        Navigator.pop(sheetContext);
                                        _showSnackBar(
                                          'Destek talebiniz alındı, teşekkürler!',
                                          backgroundColor: Colors.green,
                                        );
                                      } catch (e) {
                                        setSheetState(() => isSending = false);
                                        _showSnackBar('Gönderilemedi: $e', backgroundColor: Colors.red);
                                      }
                                    },
                              icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                              label: Text(
                                isSending ? 'Gönderiliyor...' : 'Gönder',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(messageCtrl.dispose);
  }

  void _showTermsDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Kullanım Koşulları', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '1. Kampüs Doğrulaması',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                'dördünCü yalnızca Sivas Cumhuriyet Üniversitesi öğrenci ve mensuplarının güvenli sosyal etkinlikler düzenlemesi için tasarlanmıştır.',
              ),
              SizedBox(height: 12),
              Text(
                '2. Topluluk Kuralları',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                'Etkinliklerde ve sohbet alanlarında saygılı iletişim esastır. Spam, taciz veya yanıltıcı etkinlik paylaşımı yasaktır.',
              ),
              SizedBox(height: 12),
              Text(
                '3. Veri ve Gizlilik',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                'Profil ve gizlilik tercihleriniz yalnızca uygulama içi etkinlik eşleşmeleri ve bildirimler amacıyla kullanılır. Hesabınızı dilediğiniz zaman silebilirsiniz.',
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _primaryColor),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Anladım', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAppVersionDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('dördünCü Hakkında', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sürüm: v1.0.0 (Beta)', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Text('Sivas Cumhuriyet Üniversitesi kampüs içi sosyal etkinlik ve buluşma platformu.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('Kapat', style: TextStyle(color: _primaryColor, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final passwordCtrl = TextEditingController();
    bool isDeleting = false;

    await showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Hesabı Sil', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Hesabınızı ve tüm verilerinizi kalıcı olarak silmek istediğinize emin misiniz? Bu işlem geri alınamaz.',
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: passwordCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Onaylamak için şifrenizi girin',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: isDeleting ? null : () => Navigator.pop(dialogContext),
                child: const Text('İptal'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red, elevation: 0),
                onPressed: isDeleting
                    ? null
                    : () async {
                        if (passwordCtrl.text.isEmpty) {
                          _showSnackBar('Lütfen şifrenizi girin.', backgroundColor: Colors.orange);
                          return;
                        }
                        setDialogState(() => isDeleting = true);
                        try {
                          if (user.email != null) {
                            final cred = EmailAuthProvider.credential(
                              email: user.email!,
                              password: passwordCtrl.text,
                            );
                            await user.reauthenticateWithCredential(cred);
                          }
                          await _firestore.collection('users').doc(user.uid).delete();
                          await user.delete();
                          if (!mounted) return;
                          Navigator.pushAndRemoveUntil(
                            this.context,
                            MaterialPageRoute(builder: (_) => const LoginScreen()),
                            (route) => false,
                          );
                        } on FirebaseAuthException catch (e) {
                          setDialogState(() => isDeleting = false);
                          final msg = (e.code == 'wrong-password' || e.code == 'invalid-credential')
                              ? 'Şifre hatalı.'
                              : 'Hesap silinemedi: ${e.message ?? e.code}';
                          _showSnackBar(msg, backgroundColor: Colors.red);
                        } catch (e) {
                          setDialogState(() => isDeleting = false);
                          _showSnackBar('Hesap silinirken hata oluştu: $e', backgroundColor: Colors.red);
                        }
                      },
                child: isDeleting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('Evet, Sil', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );

    passwordCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      appBar: AppBar(
        title: Text('Ayarlar', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: textColor, letterSpacing: -0.5)),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textColor, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoadingSettings
          ? Center(child: CircularProgressIndicator(color: _primaryColor))
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              children: [
                // HESAP BÖLÜMÜ
                _buildSectionHeader('Hesap', isDark),
                _buildSettingsGroup(
                  isDark: isDark,
                  children: [
                    _buildSettingsTile(
                      icon: Icons.lock_outline_rounded,
                      title: 'Şifre Değiştir',
                      isDark: isDark,
                      onTap: _showChangePasswordDialog,
                    ),
                    _buildDivider(isDark),
                    _buildSettingsTile(
                      icon: Icons.security_rounded,
                      title: 'Gizlilik ve Güvenlik',
                      isDark: isDark,
                      onTap: _showPrivacyAndSecuritySheet,
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // UYGULAMA BÖLÜMÜ
                _buildSectionHeader('Uygulama', isDark),
                _buildSettingsGroup(
                  isDark: isDark,
                  children: [
                    _buildSettingsTile(
                      icon: Icons.notifications_none_rounded,
                      title: 'Bildirimler',
                      isDark: isDark,
                      trailing: Switch(
                        value: _notificationsEnabled,
                        activeThumbColor: _primaryColor,
                        onChanged: _toggleNotifications,
                      ),
                      onTap: () => _toggleNotifications(!_notificationsEnabled),
                    ),
                    _buildDivider(isDark),
                    ValueListenableBuilder<ThemeMode>(
                      valueListenable: themeNotifier,
                      builder: (context, mode, _) {
                        return _buildSettingsTile(
                          icon: Icons.dark_mode_outlined,
                          title: 'Karanlık Mod',
                          subtitle: _themeModeLabel(mode),
                          isDark: isDark,
                          trailing: Switch(
                            value: mode == ThemeMode.dark || (mode == ThemeMode.system && isDark),
                            activeThumbColor: _primaryColor,
                            onChanged: (val) => _updateThemeMode(val ? ThemeMode.dark : ThemeMode.light),
                          ),
                          onTap: _showThemePickerSheet,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // DESTEK BÖLÜMÜ
                _buildSectionHeader('Destek & Hakkında', isDark),
                _buildSettingsGroup(
                  isDark: isDark,
                  children: [
                    _buildSettingsTile(
                      icon: Icons.help_outline_rounded,
                      title: 'Yardım Merkezi',
                      isDark: isDark,
                      onTap: _showHelpCenterSheet,
                    ),
                    _buildDivider(isDark),
                    _buildSettingsTile(
                      icon: Icons.description_outlined,
                      title: 'Kullanım Koşulları',
                      isDark: isDark,
                      onTap: _showTermsDialog,
                    ),
                    _buildDivider(isDark),
                    _buildSettingsTile(
                      icon: Icons.info_outline_rounded,
                      title: 'Uygulama Sürümü',
                      subtitle: 'v1.0.0 (Beta)',
                      isDark: isDark,
                      trailing: const SizedBox(),
                      onTap: _showAppVersionDialog,
                    ),
                  ],
                ),
                const SizedBox(height: 40),

                // TEHLİKELİ BÖLGE
                _buildSettingsGroup(
                  isDark: isDark,
                  children: [
                    _buildSettingsTile(
                      icon: Icons.person_off_outlined,
                      title: 'Hesabımı Sil',
                      titleColor: Colors.red,
                      iconColor: Colors.red,
                      isDark: isDark,
                      trailing: const SizedBox(),
                      onTap: _deleteAccount,
                    ),
                  ],
                ),
                const SizedBox(height: 40),
              ],
            ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 12),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: _primaryColor,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildSettingsGroup({required List<Widget> children, required bool isDark}) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.transparent : Colors.grey.shade200),
        boxShadow: [
          if (!isDark) BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    String? subtitle,
    Color? titleColor,
    Color? iconColor,
    required bool isDark,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: (iconColor ?? (isDark ? Colors.white : Colors.black)).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconColor ?? (isDark ? Colors.white : Colors.black87), size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: titleColor ?? (isDark ? Colors.white : Colors.black87),
        ),
      ),
      subtitle: subtitle != null
          ? Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade500))
          : null,
      trailing: trailing ?? Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }

  Widget _buildDivider(bool isDark) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 60,
      endIndent: 16,
      color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100,
    );
  }
}
