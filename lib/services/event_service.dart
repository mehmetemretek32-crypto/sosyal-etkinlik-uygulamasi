import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/event_model.dart';

class EventService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Tüm aktif etkinlikleri getir
  Stream<List<EventModel>> getOpenEvents() {
    return _firestore
        .collection('events')
        .snapshots()
        .map((snapshot) => snapshot.docs
        .map((doc) => EventModel.fromMap(doc.data(), doc.id))
        .toList());
  }

  // Yeni etkinlik oluştur
  Future<void> createEvent(EventModel event) async {
    await _firestore.collection('events').add(event.toMap());
  }

  // Etkinliğe katıl (süre, kontenjan ve mükerrer katılım kontrolü ile)
  Future<void> joinEvent(String eventId, String userId, bool requiresApproval, {String? applicantName}) async {
    final docRef = _firestore.collection('events').doc(eventId);
    String? hostIdToNotify;
    String? eventTitleToNotify;
    bool isRequestPending = false;

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists || snapshot.data() == null) {
        throw Exception('Etkinlik bulunamadı.');
      }

      final event = EventModel.fromMap(snapshot.data()!, snapshot.id);

      if (event.isExpired) {
        throw Exception('Bu etkinliğin katılma süresi geçmiş.');
      }

      if (event.hostId == userId || event.approvedUserIds.contains(userId)) {
        return;
      }

      if (event.pendingUserIds.contains(userId)) {
        return;
      }

      if (event.isFull) {
        throw Exception('Etkinlik kontenjanı dolmuş.');
      }

      hostIdToNotify = event.hostId;
      eventTitleToNotify = event.title;

      if (event.requiresApproval || requiresApproval) {
        isRequestPending = true;
        transaction.update(docRef, {
          'pendingUserIds': FieldValue.arrayUnion([userId]),
        });
      } else {
        transaction.update(docRef, {
          'approvedUserIds': FieldValue.arrayUnion([userId]),
          'currentCount': FieldValue.increment(1),
        });
      }
    });

    // Etkinlik sahibine bildirim oluştur
    if (hostIdToNotify != null && hostIdToNotify != userId) {
      final name = applicantName ?? 'Bir kullanıcı';
      final title = isRequestPending ? 'Yeni Katılım İsteği! 📩' : 'Yeni Katılımcı! 🎉';
      final body = isRequestPending
          ? '$name, "$eventTitleToNotify" etkinliğinize katılmak için istek gönderdi.'
          : '$name, "$eventTitleToNotify" etkinliğinize katıldı.';

      await _firestore.collection('notifications').add({
        'toUserId': hostIdToNotify,
        'title': title,
        'message': body,
        'body': body,
        'eventId': eventId,
        'senderId': userId,
        'type': isRequestPending ? 'join_request' : 'joined',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // Etkinlikten ayrıl
  Future<void> leaveEvent(String eventId, String userId) async {
    final docRef = _firestore.collection('events').doc(eventId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists || snapshot.data() == null) {
        return;
      }

      final event = EventModel.fromMap(snapshot.data()!, snapshot.id);

      if (event.approvedUserIds.contains(userId)) {
        transaction.update(docRef, {
          'approvedUserIds': FieldValue.arrayRemove([userId]),
          'currentCount': FieldValue.increment(-1),
        });
      } else if (event.pendingUserIds.contains(userId)) {
        transaction.update(docRef, {
          'pendingUserIds': FieldValue.arrayRemove([userId]),
        });
      }
    });
  }

  // Yönetici tarafından katılımcıyı etkinlikten çıkar
  Future<void> removeParticipant(String eventId, String userId, {String? eventTitle}) async {
    final docRef = _firestore.collection('events').doc(eventId);
    bool wasRemoved = false;
    String resolvedTitle = eventTitle ?? 'Etkinlik';

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists || snapshot.data() == null) {
        return;
      }

      final event = EventModel.fromMap(snapshot.data()!, snapshot.id);
      if (event.title.isNotEmpty) {
        resolvedTitle = event.title;
      }

      if (event.approvedUserIds.contains(userId) && event.hostId != userId) {
        wasRemoved = true;
        transaction.update(docRef, {
          'approvedUserIds': FieldValue.arrayRemove([userId]),
          'currentCount': FieldValue.increment(-1),
        });
      }
    });

    if (wasRemoved) {
      final removedMsg = '"$resolvedTitle" etkinliğinin yöneticisi seni listeden çıkardı.';
      await _firestore.collection('notifications').add({
        'toUserId': userId,
        'title': 'Etkinlikten Çıkarıldın',
        'message': removedMsg,
        'body': removedMsg,
        'eventId': eventId,
        'type': 'removed_from_event',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // --- EKSİK OLAN ONAY VE RED SİSTEMİ FONKSİYONLARI ---

  // Kurucuya ait olan ve onay bekleyen kullanıcısı olan etkinlikleri getir
  Stream<List<EventModel>> getEventRequests(String hostId) {
    return _firestore
        .collection('events')
        .where('hostId', isEqualTo: hostId)
        .snapshots()
        .map((snapshot) => snapshot.docs
        .map((doc) => EventModel.fromMap(doc.data(), doc.id))
        .where((event) => event.pendingUserIds.isNotEmpty)
        .toList());
  }

  // İsteği Onayla (Bekleyenlerden çıkar, Onaylananlara ekle, Sayıyı 1 artır)
  Future<void> approveRequest(String eventId, String userId, {String? eventTitle}) async {
    await _firestore.collection('events').doc(eventId).update({
      'pendingUserIds': FieldValue.arrayRemove([userId]),
      'approvedUserIds': FieldValue.arrayUnion([userId]),
      'currentCount': FieldValue.increment(1),
    });

    final title = eventTitle ?? 'Etkinlik';
    await _firestore.collection('notifications').add({
      'toUserId': userId,
      'title': 'Katılım İsteğin Onaylandı! 🎉',
      'message': '"$title" etkinliğine katılım isteğin onaylandı. Seni aramızda görmekten mutluluk duyuyoruz!',
      'body': '"$title" etkinliğine katılım isteğin onaylandı. Seni aramızda görmekten mutluluk duyuyoruz!',
      'eventId': eventId,
      'type': 'request_approved',
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // İsteği Reddet (Sadece bekleyenlerden çıkar)
  Future<void> rejectRequest(String eventId, String userId, {String? eventTitle}) async {
    await _firestore.collection('events').doc(eventId).update({
      'pendingUserIds': FieldValue.arrayRemove([userId]),
    });

    final title = eventTitle ?? 'Etkinlik';
    await _firestore.collection('notifications').add({
      'toUserId': userId,
      'title': 'Katılım İsteği Bildirimi',
      'message': '"$title" etkinliğine yaptığın katılım isteği maalesef onaylanmadı.',
      'body': '"$title" etkinliğine yaptığın katılım isteği maalesef onaylanmadı.',
      'eventId': eventId,
      'type': 'request_rejected',
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // --- KAYDEDİLENLER (FAVORİLER) SİSTEMİ ---

  // Kullanıcının kaydettiği etkinlik ID'lerini canlı dinle
  Stream<List<String>> getSavedEventIds(String userId) {
    return _firestore.collection('users').doc(userId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return [];
      final List<dynamic>? saved = doc.data()!['savedEventIds'];
      return saved != null ? List<String>.from(saved) : [];
    });
  }

  // Etkinliği kaydet veya kaydı kaldır (Toggle)
  Future<bool> toggleSaveEvent(String userId, String eventId) async {
    final userRef = _firestore.collection('users').doc(userId);
    final doc = await userRef.get();
    final List<dynamic> saved = (doc.data()?['savedEventIds'] as List<dynamic>?) ?? [];
    final isSaved = saved.contains(eventId);

    if (isSaved) {
      await userRef.set({
        'savedEventIds': FieldValue.arrayRemove([eventId]),
      }, SetOptions(merge: true));
      return false;
    } else {
      await userRef.set({
        'savedEventIds': FieldValue.arrayUnion([eventId]),
      }, SetOptions(merge: true));
      return true;
    }
  }
}