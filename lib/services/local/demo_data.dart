import '../../models/events.dart';
import 'memory_gateway.dart';

/// Sample events around today, for platforms without a calendar store.
MemoryLocalGateway demoGateway() {
  final now = DateTime.now();
  DateTime day(int offset, int hour) => DateTime(now.year, now.month, now.day + offset, hour);
  return MemoryLocalGateway(
      calendars: const [
        CalendarInfo(id: 'work', name: 'Calendar', account: 'Exchange (demo)', color: '#0A84FF'),
        CalendarInfo(
          id: 'home',
          name: 'Home',
          account: 'iCloud (demo)',
          color: '#34C759',
          outOfOfficeSupported: false,
        ),
      ],
    )
    ..add('demo-1', 'Stand-up', day(1, 9), participation: Participation.accepted)
    ..add('demo-2', 'Design review', day(1, 14), participation: Participation.tentative)
    ..add('demo-3', 'Quarterly kick-off', day(2, 10), participation: Participation.needsAction)
    ..add('demo-4', 'Vendor pitch', day(2, 15), participation: Participation.declined)
    ..add('demo-5', 'Focus time', day(3, 13), length: const Duration(hours: 2))
    ..add(
      'demo-6',
      'Project sync',
      day(4, 11),
      participation: Participation.accepted,
      notes: 'Join: https://teams.microsoft.com/l/meetup-join/19%3ameeting_demo/0?context=demo',
    );
}
