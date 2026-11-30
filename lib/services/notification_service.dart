import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../main.dart';
import '../models/event_model.dart';
import '../models/user_model.dart';
import '../screens/home/event_chat_screen.dart';
import '../screens/home/event_detail_screen.dart';
import 'auth_service.dart';

class NotificationService {
  static final NotificationService _instance =
      NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _appReady = false;
  Map<String, dynamic>? _pendingNavigationData;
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
          AndroidInitializationSettings('@drawable/ic_notification');

      const InitializationSettings initSettings =
          InitializationSettings(android: androidInitSettings);

      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          _handlePayloadString(response.payload);
        },
      );

      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        _handlePayloadString(launchDetails?.notificationResponse?.payload);
      }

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

      // FCM ön plan bildirimleri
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
            notificationsEnabled =
                userDoc.data()?['notificationsEnabled'] ?? true;
          }

          if (!notificationsEnabled) return;

          final payload = _encodePayload(
            type: message.data['type']?.toString() ?? '',
            eventId: message.data['eventId']?.toString() ?? '',
            notificationId: message.data['notificationId']?.toString() ?? '',
          );

          await showLocalNotification(
            title: title,
            body: body,
            payload: payload,
          );
        } catch (e) {
          debugPrint('Bildirim işleme hatası: $e');
        }
      });

      // FCM arka plan/kapalı iken bildirime tıklama
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        _handleTapData(message.data);
      });

      final RemoteMessage? initialMessage = await _fcm.getInitialMessage();
      if (initialMessage != null) {
        _handleTapData(initialMessage.data);
      }

      // Kullanıcı oturum durumunu dinleyerek anlık Firestore bildirim dinleyicisini başlat
      FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user != null) {
          startListeningForUserNotifications(user.uid);
        } else {
          _appReady = false;
          _pendingNavigationData = null;
          _notificationSubscription?.cancel();
          _notificationSubscription = null;
        }
      });
    } catch (e) {
      debugPrint('Bildirim servisi başlatma hatası: $e');
      _initialized = false;
    }
  }

  /// MainNavScreen hazır olduğunda bekleyen bildirim yönlendirmesini çalıştırır.
  Future<void> markAppReadyAndFlushPending() async {
    _appReady = true;
    final pending = _pendingNavigationData;
    _pendingNavigationData = null;
    if (pending != null) {
      await openNotificationTarget(data: pending);
    }
  }

  String _encodePayload({
    required String type,
    required String eventId,
    String notificationId = '',
  }) {
    return jsonEncode({
      'type': type,
      'eventId': eventId,
      'notificationId': notificationId,
    });
  }

  void _handlePayloadString(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        _handleTapData(decoded);
      }
    } catch (e) {
      debugPrint('Bildirim payload çözümleme hatası: $e');
    }
  }

  void _handleTapData(Map<String, dynamic> data) {
    if (!_appReady || navigatorKey.currentState == null) {
      _pendingNavigationData = Map<String, dynamic>.from(data);
      return;
    }
    openNotificationTarget(data: data);
  }

  /// Bildirim verisine göre ilgili sohbet veya etkinlik detay ekranını açar.
  Future<void> openNotificationTarget({
    required Map<String, dynamic> data,
    UserModel? currentUser,
    BuildContext? context,
  }) async {
    try {
      final type = data['type']?.toString() ?? '';
      final eventId = data['eventId']?.toString() ?? '';
      final notificationId = data['notificationId']?.toString() ?? '';

      if (notificationId.isNotEmpty) {
        FirebaseFirestore.instance
            .collection('notifications')
            .doc(notificationId)
            .update({'isRead': true}).catchError((_) {});
      }

      if (eventId.isEmpty) return;

      final user = currentUser ?? await AuthService().getCurrentUserProfile();
      if (user == null) return;

      final eventDoc = await FirebaseFirestore.instance
          .collection('events')
          .doc(eventId)
          .get();
      if (!eventDoc.exists || eventDoc.data() == null) return;

      final event = EventModel.fromMap(eventDoc.data()!, eventDoc.id);

      NavigatorState? navigator;
      if (context != null) {
        if (!context.mounted) return;
        navigator = Navigator.of(context);
      } else {
        navigator = navigatorKey.currentState;
      }
      if (navigator == null) return;

      if (type == 'chat_message') {
        if (EventChatScreen.activeEventId == event.id) return;
        await navigator.push(
          MaterialPageRoute(
            builder: (_) => EventChatScreen(
              event: event,
              currentUser: user,
            ),
          ),
        );
      } else {
        await navigator.push(
          MaterialPageRoute(
            builder: (_) => EventDetailScreen(
              event: event,
              currentUser: user,
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Bildirim yönlendirme hatası: $e');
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

          final type = data['type']?.toString() ?? '';
          final eventId = data['eventId']?.toString() ?? '';

          // Kullanıcı zaten o etkinliğin sohbet ekranındaysa tekrar bildirim gösterme
          if (type == 'chat_message' &&
              eventId.isNotEmpty &&
              EventChatScreen.activeEventId == eventId) {
            continue;
          }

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
          final body =
              data['body']?.toString() ?? data['message']?.toString() ?? '';

          final payload = _encodePayload(
            type: type,
            eventId: eventId,
            notificationId: change.doc.id,
          );

          await showLocalNotification(
            title: title,
            body: body,
            payload: payload,
          );
        }
      }
    });
  }

  Future<void> showLocalNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'high_importance_channel',
      'Yüksek Öncelikli Bildirimler',
      channelDescription: 'Bu kanal etkinlik ve istek bildirimleri içindir.',
      icon: '@drawable/ic_notification',
      largeIcon: DrawableResourceAndroidBitmap('@mipmap/launcher_icon'),
      importance: Importance.max,
      priority: Priority.high,
      color: Color(0xFF6A1221),
    );

    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(android: androidDetails),
      payload: payload,
    );
  }
}
