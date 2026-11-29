import 'package:flutter_test/flutter_test.dart';
import 'package:dorduncu/models/event_model.dart';

void main() {
  group('EventModel', () {
    EventModel createEvent({
      required DateTime eventDate,
      int currentCount = 2,
      int maxCapacity = 10,
    }) {
      return EventModel(
        id: 'event-1',
        hostId: 'host-1',
        title: 'Kampüs Buluşması',
        category: 'Sohbet',
        tags: const ['kampüs'],
        isOnline: false,
        locationName: 'ÖYM',
        eventDate: eventDate,
        endDate: eventDate.add(const Duration(hours: 2)),
        maxCapacity: maxCapacity,
        requiresApproval: false,
        currentCount: currentCount,
        approvedUserIds: const ['host-1'],
        pendingUserIds: const [],
        createdAt: DateTime.now(),
      );
    }

    test('isExpired returns true when eventDate is in the past', () {
      final pastEvent = createEvent(
        eventDate: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      expect(pastEvent.isExpired, isTrue);
    });

    test('isExpired returns false when eventDate is in the future', () {
      final upcomingEvent = createEvent(
        eventDate: DateTime.now().add(const Duration(hours: 2)),
      );
      expect(upcomingEvent.isExpired, isFalse);
    });

    test('isFull returns true when currentCount reaches maxCapacity', () {
      final fullEvent = createEvent(
        eventDate: DateTime.now().add(const Duration(hours: 2)),
        currentCount: 10,
        maxCapacity: 10,
      );
      expect(fullEvent.isFull, isTrue);
    });
  });
}
