import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationModel {
  final String id;
  final String toUserId; // Bildirimin gideceği kişi (Etkinlik sahibi)
  final String title;
  final String message;
  final String? type;
  final String? eventId;
  final String? senderId;
  final bool isRead;
  final DateTime createdAt;

  NotificationModel({
    required this.id,
    required this.toUserId,
    required this.title,
    required this.message,
    this.type,
    this.eventId,
    this.senderId,
    this.isRead = false,
    required this.createdAt,
  });

  factory NotificationModel.fromMap(Map<String, dynamic> map, String documentId) {
    return NotificationModel(
      id: documentId,
      toUserId: map['toUserId'] ?? '',
      title: map['title'] ?? '',
      message: map['message'] ?? map['body'] ?? '',
      type: map['type']?.toString(),
      eventId: map['eventId']?.toString(),
      senderId: map['senderId']?.toString(),
      isRead: map['isRead'] ?? false,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'toUserId': toUserId,
      'title': title,
      'message': message,
      if (type != null) 'type': type,
      if (eventId != null) 'eventId': eventId,
      if (senderId != null) 'senderId': senderId,
      'isRead': isRead,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}