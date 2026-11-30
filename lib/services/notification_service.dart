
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
import '../screens/home/event_requests_screen.dart';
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
  bool _isNavigating = false;
  StreamSubscription<QuerySnapshot>? _notificationSubscription;

  /// Şu anda açık olan etkinlik sohbetinin ID'si (gereksiz bildirim ve çift ekran açılmasını önler)
  String? activeChatEventId;

  UserModel? _activeUser;
  VoidCallback? _onOpenNotificationsTab;
  Map<String, dynamic>? _pendingNotificationData;

  void setActiveUser(UserModel user, {VoidCallback? onOpenNotificationsTab}) {
    _activeUser = user;
    _onOpenNotificationsTab = onOpenNotificationsTab;

    if (_pendingNotificationData != null) {
      final pending = _pendingNotificationData!;
      _pendingNotificationData = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleIncomingTapData(pending);
      });
    }
  }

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

      // Uygulama kapalıyken yerel bildirime tıklanarak açıldıysa yönlendirmeyi kuyruğa al
      final launchDetails = await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
        _handlePayloadString(launchDetails.notificationResponse?.payload);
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

      // Uygulama arka plandayken FCM bildirimine tıklanınca
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        if (message.data.isNotEmpty) {
          _handleIncomingTapData(Map<String, dynamic>.from(message.data));
        }
      });

      // Uygulama tamamen kapalıyken FCM bildirimine tıklanarak açıldıysa
      final initialMessage = await _fcm.getInitialMessage();
      if (initialMessage != null && initialMessage.data.isNotEmpty) {
        _handleIncomingTapData(Map<String, dynamic>.from(initialMessage.data));
      }

      // FCM bildirimleri (uygulama ön plandayken)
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

          final eventId = message.data['eventId']?.toString();
          final type = message.data['type']?.toString();
          if (type == 'chat_message' && eventId != null && eventId == activeChatEventId) {
            return;
          }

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

          await showLocalNotification(
            title: title,
            body: body,
            payloadData: Map<String, dynamic>.from(message.data),
          );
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
          _activeUser = null;
          _onOpenNotificationsTab = null;
          _pendingNotificationData = null;
          activeChatEventId = null;
        }
      });
    } catch (e) {
      debugPrint('Bildirim servisi başlatma hatası: $e');
      _initialized = false;
    }
  }

  void _handlePayloadString(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        _handleIncomingTapData(decoded);
      } else if (decoded is Map) {
        _handleIncomingTapData(Map<String, dynamic>.from(decoded));
      }
    } catch (e) {
      debugPrint('Bildirim payload ayrıştırma hatası: $e');
    }
  }

  Future<void> _handleIncomingTapData(Map<String, dynamic> data) async {
    final navContext = navigatorKey.currentContext;
    if (_activeUser == null || navContext == null) {
      _pendingNotificationData = data;
      return;
    }

    await navigateFromNotificationData(
      context: navContext,
      data: data,
      currentUser: _activeUser!,
    );
  }

  /// Bildirim verisindeki tür ve kimliklere göre ilgili ekrana yönlendirir.
  Future<void> navigateFromNotificationData({
    required BuildContext context,
    required Map<String, dynamic> data,
    UserModel? currentUser,
    String? notificationId,
  }) async {
    if (_isNavigating) return;
    _isNavigating = true;

    try {
      final navigator = navigatorKey.currentState ?? Navigator.of(context);
      final messenger = ScaffoldMessenger.maybeOf(context) ??
          (navigatorKey.currentContext != null
              ? ScaffoldMessenger.maybeOf(navigatorKey.currentContext!)
              : null);

      final String? docId = notificationId ?? data['notificationId']?.toString();
      if (docId != null && docId.isNotEmpty) {
        FirebaseFirestore.instance
            .collection('notifications')
            .doc(docId)
            .update({'isRead': true})
            .catchError((_) {});
      }

      final resolvedUser = currentUser ?? _activeUser ?? await AuthService().getCurrentUserProfile();
      if (resolvedUser == null) return;

      final String type = data['type']?.toString() ?? '';
      final String eventId = data['eventId']?.toString() ?? '';

      if (type == 'join_request') {
        await navigator.push(
          MaterialPageRoute(
            builder: (_) => EventRequestsScreen(currentUser: resolvedUser),
          ),
        );
        return;
      }

      if (type == 'chat_message') {
        if (eventId.isEmpty) {
          _onOpenNotificationsTab?.call();
          return;
        }
        if (activeChatEventId == eventId) {
          return;
        }
        final event = await _fetchEvent(eventId);
        if (event == null) {
          messenger?.showSnackBar(
            const SnackBar(content: Text('Bu etkinlik artık mevcut değil.')),
          );
          return;
        }
        await navigator.push(
          MaterialPageRoute(
            builder: (_) => EventChatScreen(event: event, currentUser: resolvedUser),
          ),
        );
        return;
      }

      if (eventId.isNotEmpty) {
        final event = await _fetchEvent(eventId);
        if (event == null) {
          messenger?.showSnackBar(
            const SnackBar(content: Text('Bu etkinlik artık mevcut değil.')),
          );
          return;
        }
        await navigator.push(
          MaterialPageRoute(
            builder: (_) => EventDetailScreen(event: event, currentUser: resolvedUser),
          ),
        );
        return;
      }

      _onOpenNotificationsTab?.call();
    } catch (e) {
      debugPrint('Bildirim yönlendirme hatası: $e');
    } finally {
      _isNavigating = false;
    }
  }

  Future<EventModel?> _fetchEvent(String eventId) async {
    final doc = await FirebaseFirestore.instance.collection('events').doc(eventId).get();
    if (!doc.exists || doc.data() == null) return null;
    return EventModel.fromMap(doc.data()!, doc.id);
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

          final type = data['type']?.toString();
          final eventId = data['eventId']?.toString();

          // Kullanıcı zaten o etkinliğin sohbet ekranındaysa bildirim patlatma
          if (type == 'chat_message' && eventId != null && eventId == activeChatEventId) {
            change.doc.reference.update({'isRead': true}).catchError((_) {});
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
          final body = data['body']?.toString() ?? data['message']?.toString() ?? '';

          await showLocalNotification(
            title: title,
            body: body,
            payloadData: {
              'notificationId': change.doc.id,
              'type': ?type,
              'eventId': ?eventId,
              if (data['senderId'] != null) 'senderId': data['senderId'].toString(),
            },
          );
        }
      }
    });
  }

  Future<void> showLocalNotification({
    required String title,
    required String body,
    Map<String, dynamic>? payloadData,
  }) async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'high_importance_channel',
      'Yüksek Öncelikli Bildirimler',
      channelDescription: 'Bu kanal etkinlik ve istek bildirimleri içindir.',
      icon: '@drawable/ic_notification',
      importance: Importance.max,
      priority: Priority.high,
      color: Color(0xFF6A1221),
    );

    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(android: androidDetails),
      payload: payloadData != null ? jsonEncode(payloadData) : null,
    );
  }
}
