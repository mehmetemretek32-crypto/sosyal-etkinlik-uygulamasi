
import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class NotificationService {
  static final NotificationService _instance =
  NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
  FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  StreamSubscription<QuerySnapshot>? _notificationSubscription;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      NotificationSettings fcmSettings = await _fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (fcmSettings.authorizationStatus ==
          AuthorizationStatus.authorized) {
        debugPrint('Bildirim izni başarıyla alındı!');

        String? token = await _fcm.getToken();
        debugPrint('FCM Cihaz Token: $token');
      }

      const AndroidInitializationSettings androidInitSettings =
      AndroidInitializationSettings('@mipmap/ic_launcher');

      const InitializationSettings initSettings =
      InitializationSettings(android: androidInitSettings);

      await _localNotifications.initialize(
        settings: initSettings,
      );

      const AndroidNotificationChannel channel =
      AndroidNotificationChannel(
        'high_importance_channel',
        'Yüksek Öncelikli Bildirimler',
        description: 'Bu kanal etkinlik hatırlatmaları içindir.',
        importance: Importance.max,
      );

      await _localNotifications
          .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);

      // FCM bildirimleri
      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        try {
          final notification = message.notification;

          final String title =
              notification?.title ??
                  message.data['title']?.toString() ??
                  '';

          final String body =
              notification?.body ??
                  message.data['message']?.toString() ??
                  message.data['body']?.toString() ??
                  '';

          if (title.isEmpty && body.isEmpty) return;

          final user = FirebaseAuth.instance.currentUser;
          bool notificationsEnabled = true;

          if (user != null) {
            final userDoc = await FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .get();
            notificationsEnabled = userDoc.data()?['notificationsEnabled'] ?? true;
          }

          if (!notificationsEnabled) return;

          await showLocalNotification(title: title, body: body);
        } catch (e) {
          debugPrint('Bildirim işleme hatası: $e');
        }
      });

      // Kullanıcı oturum durumunu dinleyerek anlık Firestore bildirim dinleyicisini başlat
      FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user != null) {
          startListeningForUserNotifications(user.uid);
        } else {
          _notificationSubscription?.cancel();
          _notificationSubscription = null;
        }
      });
    } catch (e) {
      debugPrint('Bildirim servisi başlatma hatası: $e');
      _initialized = false;
    }
  }

  // İstek veya bildirim Firestore'a düştüğü anda anında yerel bildirim gösterme
  void startListeningForUserNotifications(String userId) {
    _notificationSubscription?.cancel();
    bool isFirstSnapshot = true;

    _notificationSubscription = FirebaseFirestore.instance
        .collection('notifications')
        .where('toUserId', isEqualTo: userId)
        .snapshots()
        .listen((snapshot) async {
      // Uygulama ilk açıldığında geçmiş bildirimleri tekrar tekrar patlatmamak için ilk snapshot'ı atlıyoruz
      if (isFirstSnapshot) {
        isFirstSnapshot = false;
        return;
      }

      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data == null) continue;

          // Eğer zaten okunmuşsa gösterme
          if (data['isRead'] == true) continue;

          // Bildirim ayarını kontrol et
          try {
            final userDoc = await FirebaseFirestore.instance
                .collection('users')
                .doc(userId)
                .get();
            final enabled = userDoc.data()?['notificationsEnabled'] ?? true;
            if (!enabled) continue;
          } catch (_) {}

          final title = data['title']?.toString() ?? 'Yeni Bildirim';
          final body = data['body']?.toString() ?? data['message']?.toString() ?? '';

          await showLocalNotification(title: title, body: body);
        }
      }
    });
  }

  Future<void> showLocalNotification({required String title, required String body}) async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'high_importance_channel',
      'Yüksek Öncelikli Bildirimler',
      channelDescription: 'Bu kanal etkinlik ve istek bildirimleri içindir.',
      icon: '@mipmap/ic_launcher',
      importance: Importance.max,
      priority: Priority.high,
      color: Color(0xFF6A1221),
    );

    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(android: androidDetails),
    );
  }
}
