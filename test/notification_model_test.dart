import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dorduncu/models/notification_model.dart';

void main() {
  group('NotificationModel', () {
    test('fromMap parses type, eventId, senderId and message', () {
      final now = DateTime(2026, 11, 30, 12, 0);
      final model = NotificationModel.fromMap({
        'toUserId': 'user-1',
        'title': 'Yeni Bir Mesajınız Var!',
        'message': 'Merhaba!',
        'type': 'chat_message',
        'eventId': 'event-42',
        'senderId': 'user-2',
        'isRead': false,
        'createdAt': Timestamp.fromDate(now),
      }, 'notif-1');

      expect(model.id, 'notif-1');
      expect(model.toUserId, 'user-1');
      expect(model.title, 'Yeni Bir Mesajınız Var!');
      expect(model.message, 'Merhaba!');
      expect(model.type, 'chat_message');
      expect(model.eventId, 'event-42');
      expect(model.senderId, 'user-2');
      expect(model.isRead, isFalse);
      expect(model.createdAt, now);
    });

    test('fromMap falls back to body when message is absent', () {
      final model = NotificationModel.fromMap({
        'toUserId': 'user-1',
        'title': 'Bildirim',
        'body': 'İçerik metni',
      }, 'notif-2');

      expect(model.message, 'İçerik metni');
      expect(model.type, isNull);
      expect(model.eventId, isNull);
    });
  });
}
