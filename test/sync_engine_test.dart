import 'package:agendabrug/models/events.dart';
import 'package:agendabrug/models/settings.dart';
import 'package:agendabrug/services/local/memory_gateway.dart';
import 'package:agendabrug/services/remote/memory_remote.dart';
import 'package:agendabrug/services/remote/remote_calendars.dart';
import 'package:agendabrug/services/sync/sync_engine.dart';
import 'package:agendabrug/services/sync/sync_index.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';

const work = 'https://cloud.example/cal/work/';
const personal = 'https://cloud.example/cal/personal/';

void main() {
  final now = DateTime(2026, 12, 14, 9);
  DateTime at(int day, [int hour = 10, int minute = 0]) => DateTime(2026, 12, day, hour, minute);

  late MemoryLocalGateway local;
  late MemoryRemote remote;
  late MemorySyncIndexStore index;
  late SyncEngine engine;

  const mirror = Settings(workCalendarIds: {'work'}, mirrorCalendarUrl: work);
  const editable = Settings(
    workCalendarIds: {'work'},
    mirrorCalendarUrl: work,
    mirrorEditable: true,
    workTargetCalendarId: 'work',
  );
  const blocks = Settings(
    workCalendarIds: {'work'},
    mirrorCalendarUrl: work,
    workTargetCalendarId: 'work',
    reverse: {personal: ReverseMode.busy},
  );

  Future<SyncReport> sync(Settings s, {DateTime? when}) =>
      withClock(Clock.fixed(when ?? now), () => engine.run(s));

  /// A run right after a run must find nothing to do.
  Future<void> expectSettled(Settings s) async {
    final again = await sync(s);
    expect(again.changes, 0, reason: 'second run should be a no-op');
    expect(again.failures, isEmpty);
  }

  setUp(() {
    local = MemoryLocalGateway();
    remote = MemoryRemote();
    index = MemorySyncIndexStore();
    engine = SyncEngine(local: local, remote: remote, index: index);
  });

  group('mirror: work → Nextcloud', () {
    test('copies events and settles', () async {
      local.add('a', 'Standup', at(15), location: 'Room 1');
      final report = await sync(mirror);

      expect(report.remoteCreated, 1);
      final copy = remote.byTitle(work, 'Standup')!;
      expect(copy.fields.start, at(15).toUtc());
      expect(copy.fields.location, 'Room 1');
      expect(copy.bridgeId, isNotNull);
      await expectSettled(mirror);
    });

    test('filters on participation; declined is left out by default', () async {
      local.add('a', 'Accepted', at(15), participation: Participation.accepted);
      local.add('b', 'Declined', at(15, 12), participation: Participation.declined);
      local.add('c', 'Maybe', at(15, 14), participation: Participation.tentative);
      local.add('d', 'Unanswered', at(15, 16), participation: Participation.needsAction);
      await sync(mirror);

      expect(remote.all(work).map((e) => e.fields.title), {'Accepted', '? Maybe', '? Unanswered'});
      expect(remote.byTitle(work, '? Maybe')!.fields.tentative, isTrue);
      expect(remote.byTitle(work, 'Accepted')!.fields.tentative, isFalse);
      await expectSettled(mirror);
    });

    test('the filter is a setting', () async {
      local.add('a', 'Accepted', at(15), participation: Participation.accepted);
      local.add('b', 'Declined', at(15, 12), participation: Participation.declined);
      local.add('c', 'Unanswered', at(15, 16), participation: Participation.needsAction);
      await sync(mirror.copyWith(include: {Participation.accepted, Participation.declined}));
      expect(remote.all(work).map((e) => e.fields.title), {'Accepted', 'Declined'});

      // Narrowing the filter removes what no longer passes.
      final report = await sync(mirror.copyWith(include: {Participation.accepted}));
      expect(report.remoteDeleted, 1);
      // The report counts every answer, also what the filter leaves out.
      expect(report.meetings, {
        Participation.accepted: 1,
        Participation.declined: 1,
        Participation.needsAction: 1,
      });
      expect(remote.all(work).map((e) => e.fields.title), {'Accepted'});
    });

    test('follows a changed answer', () async {
      local.add('a', 'Review', at(15), participation: Participation.needsAction);
      await sync(mirror);
      expect(remote.byTitle(work, '? Review'), isNotNull);

      local.add('a', 'Review', at(15), participation: Participation.accepted);
      final accepted = await sync(mirror);
      expect(accepted.remoteUpdated, 1);
      expect(remote.all(work).single.fields.title, 'Review');

      local.add('a', 'Review', at(15), participation: Participation.declined);
      final declined = await sync(mirror);
      expect(declined.remoteDeleted, 1);
      expect(remote.all(work), isEmpty);
      await expectSettled(mirror);
    });

    test('events shown as free can be left out', () async {
      local.add('a', 'Daily', at(15), participation: Participation.accepted);
      local.add(
        'b',
        'Optional daily',
        at(15, 12),
        participation: Participation.accepted,
        availability: Availability.free,
      );
      await sync(mirror);
      expect(remote.all(work), hasLength(2));

      final skip = mirror.copyWith(mirrorSkipFree: true);
      final report = await sync(skip);
      expect(report.remoteDeleted, 1);
      expect(remote.all(work).single.fields.title, 'Daily');
      // Left out before the filter, so not counted under an answer either.
      expect(report.meetings, {Participation.accepted: 1});
      await expectSettled(skip);
    });

    test('carries "show as": free, tentative and out of office', () async {
      local.add('a', 'Beschikbaar test', at(15), availability: Availability.free);
      local.add('b', 'Maybe lunch', at(15, 12), availability: Availability.tentative);
      local.add('c', 'Holiday', at(16), availability: Availability.outOfOffice);
      local.add('d', 'Plain', at(17));
      await sync(mirror);

      final free = remote.byTitle(work, 'Beschikbaar test')!;
      expect(free.transparent, isTrue);
      // Tentative by the user's own choice: no "?", that is for unanswered invitations.
      expect(remote.byTitle(work, 'Maybe lunch')!.fields.tentative, isTrue);
      expect(remote.byTitle(work, 'Holiday')!.fields.away, isTrue);
      expect(remote.byTitle(work, 'Plain')!.transparent, isFalse);
      expect(remote.objects[free.href]!.$1, contains('TRANSP:TRANSPARENT'));
      await expectSettled(mirror);

      // Changing it at work follows.
      local.add('a', 'Beschikbaar test', at(15));
      expect((await sync(mirror)).remoteUpdated, 1);
      expect(remote.byTitle(work, 'Beschikbaar test')!.transparent, isFalse);
    });

    test('updates a moved event and removes a deleted one', () async {
      local.add('a', 'Standup', at(15));
      local.add('b', 'Lunch', at(16, 12));
      await sync(mirror);

      local.add('a', 'Standup', at(15, 11));
      local.remove('b');
      final report = await sync(mirror);
      expect(report.remoteUpdated, 1);
      expect(report.remoteDeleted, 1);
      expect(remote.all(work).single.fields.start, at(15, 11).toUtc());
    });

    test('carries only the Teams link out of the notes', () async {
      local.add(
        'a',
        'Call',
        at(15),
        notes: 'Secret agenda.\nJoin: <https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc/0?context=x>\nMore.',
      );
      await sync(mirror);
      final object = remote.objects.values.single.$1;
      expect(
        remote.all(work).single.fields.url,
        'https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc/0?context=x',
      );
      expect(object, isNot(contains('Secret')));
    });

    test('keeps each occurrence of a series apart', () async {
      final first = at(15).millisecondsSinceEpoch;
      final second = at(22).millisecondsSinceEpoch;
      local.add('series', 'Weekly', at(15), occurrenceMs: first);
      local.add('series', 'Weekly', at(22), occurrenceMs: second);
      await sync(mirror);
      expect(remote.all(work), hasLength(2));

      // One occurrence moves; only that one is rewritten.
      local.add('series', 'Weekly', at(22, 15), occurrenceMs: second);
      final report = await sync(mirror);
      expect(report.remoteUpdated, 1);
      expect(report.remoteCreated, 0);
      await expectSettled(mirror);
    });

    test('an edit in Nextcloud is put back when the mirror is read-only', () async {
      local.add('a', 'Standup', at(15));
      await sync(mirror);
      await sync(mirror);
      final copy = remote.all(work).single;
      remote.edit(copy.href, copy.fields.copyWith(title: 'Changed'));

      final report = await sync(mirror);
      expect(report.remoteUpdated, 1);
      expect(remote.all(work).single.fields.title, 'Standup');
      expect(local.byTitle('Standup'), isNotNull);
    });

    test('a copy deleted in Nextcloud returns when the mirror is read-only', () async {
      local.add('a', 'Standup', at(15));
      await sync(mirror);
      remote.objects.clear();
      final report = await sync(mirror);
      expect(report.remoteCreated, 1);
      expect(local.all, hasLength(1));
    });

    test('a lost index adopts the existing copies instead of duplicating', () async {
      local.add('a', 'Standup', at(15));
      local.add('b', 'Lunch', at(16, 12));
      await sync(mirror);
      index.clear();

      final report = await sync(mirror);
      expect(report.remoteCreated, 0);
      expect(remote.all(work), hasLength(2));
      await expectSettled(mirror);
    });

    test('an event that slides out of the window stays as history', () async {
      local.add('a', 'Old', at(10));
      await sync(mirror);
      // A month on, neither side reports the event any more.
      final later = await sync(mirror, when: DateTime(2027, 1, 20));
      expect(later.remoteDeleted, 0);
      expect(remote.all(work), hasLength(1));
    });

    test('refuses to delete most of the mirror in one run', () async {
      for (var i = 0; i < 6; i++) {
        local.add('e$i', 'Event $i', at(15 + i));
      }
      await sync(mirror);
      for (var i = 0; i < 6; i++) {
        local.remove('e$i');
      }

      final report = await sync(mirror);
      expect(report.remoteDeleted, 0);
      expect(remote.all(work), hasLength(6));
      expect(
        report.failures.single.error,
        isA<BridgeException>().having((e) => e.code, 'code', BridgeError.safetyStop),
      );
    });

    test('a source calendar that is switched off takes its copies along', () async {
      for (var i = 0; i < 6; i++) {
        local.add('e$i', 'Event $i', at(15 + i));
      }
      await sync(mirror);
      final report = await sync(mirror.copyWith(workCalendarIds: {}));
      expect(report.failures, isEmpty);
      expect(remote.all(work), isEmpty);
    });
  });

  group('editable mirror: Nextcloud → work', () {
    test('an edit to an own appointment travels back', () async {
      local.add('a', 'Focus', at(15));
      await sync(editable);
      await sync(editable);
      final copy = remote.all(work).single;
      remote.edit(
        copy.href,
        EventFields(title: 'Focus time', start: at(15, 13).toUtc(), end: at(15, 14).toUtc()),
      );

      final report = await sync(editable);
      expect(report.localUpdated, 1);
      expect(local.all.single.fields.title, 'Focus time');
      expect(local.all.single.fields.start, at(15, 13).toUtc());
      await expectSettled(editable);
    });

    test("an edit to someone else's meeting is put back", () async {
      local.add('a', 'Board', at(15), participation: Participation.accepted);
      await sync(editable);
      await sync(editable);
      final copy = remote.all(work).single;
      remote.edit(copy.href, copy.fields.copyWith(title: 'Changed'));

      final report = await sync(editable);
      expect(report.localUpdated, 0);
      expect(report.remoteUpdated, 1);
      expect(local.all.single.fields.title, 'Board');
      expect(remote.all(work).single.fields.title, 'Board');
    });

    test('work wins when both sides changed', () async {
      local.add('a', 'Focus', at(15));
      await sync(editable);
      await sync(editable);
      final copy = remote.all(work).single;
      remote.edit(copy.href, copy.fields.copyWith(title: 'From Nextcloud'));
      local.add('a', 'From work', at(15));

      await sync(editable);
      expect(local.all.single.fields.title, 'From work');
      expect(remote.all(work).single.fields.title, 'From work');
    });

    test('the tentative prefix never reaches the work calendar', () async {
      local.add('a', 'Draft', at(15), participation: Participation.tentative, editable: true);
      await sync(editable);
      await sync(editable);
      final copy = remote.all(work).single;
      expect(copy.fields.title, '? Draft');
      remote.edit(
        copy.href,
        EventFields(title: '? Draft', start: at(15, 13).toUtc(), end: at(15, 14).toUtc()),
      );

      await sync(editable);
      expect(local.all.single.fields.title, 'Draft');
      await expectSettled(editable);
    });

    test('a new event in the mirror calendar is created at work, once', () async {
      final href = remote.add(
        work,
        EventFields(title: 'Dentist', start: at(16).toUtc(), end: at(16, 11).toUtc()),
      );
      final report = await sync(editable);
      expect(report.localCreated, 1);
      expect(report.remoteCreated, 0);
      expect(local.byTitle('Dentist')!.marker, isNotNull);
      await expectSettled(editable);
      expect(remote.all(work), hasLength(1));

      // Changes and deletion follow from Nextcloud.
      remote.edit(
        href,
        EventFields(title: 'Dentist', start: at(17).toUtc(), end: at(17, 11).toUtc()),
      );
      expect((await sync(editable)).localUpdated, 1);
      expect(local.all.single.fields.start, at(17).toUtc());

      remote.objects.remove(href);
      expect((await sync(editable)).localDeleted, 1);
      expect(local.all, isEmpty);
    });

    test('a copy whose identifier changed on the server is found by its marker', () async {
      remote.add(
        work,
        EventFields(title: 'Dentist', start: at(16).toUtc(), end: at(16, 11).toUtc()),
      );
      await sync(editable);
      // Exchange hands the event back under another id.
      final created = local.all.single;
      local.remove(created.key);
      local.put(
        LocalEvent(
          ref: const LocalRef(id: 'server-id', externalId: 'server-id'),
          calendarId: created.calendarId,
          fields: created.fields,
          notes: created.notes,
        ),
      );

      final report = await sync(editable);
      expect(report.changes, 0);
      expect(local.all, hasLength(1));
      expect(remote.all(work), hasLength(1));
    });

    test('deleting the copy of an own appointment deletes it at work', () async {
      local.add('a', 'Focus', at(15));
      local.add('b', 'Board', at(16), participation: Participation.accepted);
      await sync(editable);
      remote.objects.clear();

      final report = await sync(editable);
      expect(report.localDeleted, 1);
      expect(report.remoteCreated, 1);
      expect(local.all.single.fields.title, 'Board');
    });

    test('a lost index adopts the work copy by its marker', () async {
      remote.add(
        work,
        EventFields(title: 'Dentist', start: at(16).toUtc(), end: at(16, 11).toUtc()),
      );
      await sync(editable);
      index.clear();
      final report = await sync(editable);
      expect(report.localCreated, 0);
      expect(report.remoteCreated, 0);
      expect(local.all, hasLength(1));
      expect(remote.all(work), hasLength(1));
    });
  });

  group('reverse: Nextcloud → work', () {
    test('a personal event becomes a block without details', () async {
      remote.add(
        personal,
        EventFields(
          title: 'Dentist',
          start: at(16).toUtc(),
          end: at(16, 11).toUtc(),
          location: 'Main street',
        ),
      );
      final report = await sync(blocks);
      expect(report.localCreated, 1);
      final block = local.all.single;
      expect(block.fields.title, 'Privé');
      expect(block.fields.location, isNull);
      expect(block.fields.start, at(16).toUtc());
      // The block is not mirrored back into Nextcloud.
      expect(report.remoteCreated, 0);
      await expectSettled(blocks);
      expect(remote.all(work), isEmpty);
    });

    test('full mode copies title and location', () async {
      remote.add(
        personal,
        EventFields(
          title: 'Dentist',
          start: at(16).toUtc(),
          end: at(16, 11).toUtc(),
          location: 'Main street',
        ),
      );
      await sync(blocks.copyWith(reverse: {personal: ReverseMode.full}));
      expect(local.all.single.fields.title, 'Dentist');
      expect(local.all.single.fields.location, 'Main street');
    });

    test('follows changes, a new block title and deletion', () async {
      final href = remote.add(
        personal,
        EventFields(title: 'Dentist', start: at(16).toUtc(), end: at(16, 11).toUtc()),
      );
      await sync(blocks);
      remote.edit(
        href,
        EventFields(title: 'Dentist', start: at(17).toUtc(), end: at(17, 11).toUtc()),
      );
      expect((await sync(blocks)).localUpdated, 1);
      expect(local.all.single.fields.start, at(17).toUtc());

      final renamed = blocks.copyWith(busyTitle: 'Busy');
      expect((await sync(renamed)).localUpdated, 1);
      expect(local.all.single.fields.title, 'Busy');
      await expectSettled(renamed);

      remote.objects.remove(href);
      expect((await sync(renamed)).localDeleted, 1);
      expect(local.all, isEmpty);
    });

    test('skips all-day and free events, and what the bridge itself wrote', () async {
      remote.add(
        personal,
        EventFields(
          title: 'Birthday',
          start: DateTime.utc(2026, 12, 16),
          end: DateTime.utc(2026, 12, 17),
          allDay: true,
        ),
      );
      await sync(blocks);
      expect(local.all, isEmpty);

      await sync(blocks.copyWith(skipAllDay: false));
      expect(local.all.single.fields.allDay, isTrue);
    });

    test('free events are skipped unless the setting says otherwise', () async {
      remote.objects['${personal}free.ics'] = (
        'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:f\r\n'
            'DTSTART:20261216T090000Z\r\nDTEND:20261216T100000Z\r\nSUMMARY:Reminder\r\n'
            'TRANSP:TRANSPARENT\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n',
        '"f1"',
      );
      await sync(blocks);
      expect(local.all, isEmpty);

      expect((await sync(blocks.copyWith(skipFree: false))).localCreated, 1);
      await expectSettled(blocks.copyWith(skipFree: false));

      // Back on: the block goes again.
      expect((await sync(blocks)).localDeleted, 1);
    });

    test('blocks can show as out of office, and follow the setting', () async {
      remote.add(
        personal,
        EventFields(title: 'Dentist', start: at(16).toUtc(), end: at(16, 11).toUtc()),
      );
      await sync(blocks);
      expect(local.all.single.fields.outOfOffice, isFalse);

      final away = blocks.copyWith(outOfOffice: true);
      expect((await sync(away)).localUpdated, 1);
      expect(local.all.single.fields.outOfOffice, isTrue);
      await expectSettled(away);

      expect((await sync(blocks)).localUpdated, 1);
      expect(local.all.single.fields.outOfOffice, isFalse);
    });

    test('a write-back leaves the availability of a work appointment alone', () async {
      local.put(
        LocalEvent(
          ref: const LocalRef(id: 'a', externalId: 'a'),
          calendarId: 'work',
          fields: EventFields(
            title: 'Holiday',
            start: at(15).toUtc(),
            end: at(15, 11).toUtc(),
            outOfOffice: true,
          ),
        ),
      );
      await sync(editable);
      await sync(editable);
      final copy = remote.all(work).single;
      remote.edit(copy.href, copy.fields.copyWith(title: 'Holiday!'));
      expect((await sync(editable)).localUpdated, 1);
      expect(local.all.single.fields.title, 'Holiday!');
      expect(local.all.single.fields.outOfOffice, isTrue);
    });

    group('working hours', () {
      // December 2026: the 14th is a Monday, the 19th a Saturday.
      EventFields event(DateTime start, DateTime end) =>
          EventFields(title: 'Private', start: start.toUtc(), end: end.toUtc());

      test('evenings and weekends stay out', () async {
        remote.add(personal, event(at(15, 19), at(15, 22)));
        remote.add(personal, event(at(19, 10), at(19, 12)));
        remote.add(personal, event(at(16, 7), at(16, 8)));
        final report = await sync(blocks);
        expect(report.localCreated, 0);
        expect(local.all, isEmpty);

        // Without the limit all three appear.
        expect((await sync(blocks.copyWith(workHoursOnly: false))).localCreated, 3);
        // And they go again when it is switched back on.
        expect((await sync(blocks)).localDeleted, 3);
      });

      test('an event that sticks out is cut off at the edge', () async {
        remote.add(personal, event(at(15, 17), at(15, 21)));
        remote.add(personal, event(at(16, 6), at(16, 9)));
        await sync(blocks);
        final spans = {
          for (final e in local.all) (e.fields.start.toLocal(), e.fields.end.toLocal()),
        };
        expect(spans, {(at(15, 17), at(15, 18)), (at(16, 8), at(16, 9))});
        await expectSettled(blocks);
      });

      test('days and hours are settings', () async {
        remote.add(personal, event(at(19, 10), at(19, 12)));
        remote.add(personal, event(at(15, 19), at(15, 20)));
        final wide = blocks.copyWith(
          workDays: {1, 2, 3, 4, 5, 6},
          workStartMinutes: 9 * 60,
          workEndMinutes: 19 * 60 + 30,
        );
        await sync(wide);
        final spans = {
          for (final e in local.all) (e.fields.start.toLocal(), e.fields.end.toLocal()),
        };
        expect(spans, {(at(19, 10), at(19, 12)), (at(15, 19), at(15, 19, 30))});

        // Narrowing the hours moves the edge of an existing block.
        final report = await sync(wide.copyWith(workEndMinutes: 19 * 60 + 15));
        expect(report.localUpdated, 1);
      });

      test('an event over several days runs from first to last working hour', () async {
        // Friday 16:00 until Monday 10:00.
        remote.add(personal, event(at(18, 16), at(21, 10)));
        await sync(blocks);
        final block = local.all.single.fields;
        expect(block.start.toLocal(), at(18, 16));
        expect(block.end.toLocal(), at(21, 10));
      });

      test('an all-day event needs a working day', () async {
        final days = blocks.copyWith(skipAllDay: false);
        remote.add(
          personal,
          EventFields(
            title: 'Weekend away',
            start: DateTime.utc(2026, 12, 19),
            end: DateTime.utc(2026, 12, 21),
            allDay: true,
          ),
        );
        await sync(days);
        expect(local.all, isEmpty);
        remote.add(
          personal,
          EventFields(
            title: 'Day off',
            start: DateTime.utc(2026, 12, 18),
            end: DateTime.utc(2026, 12, 19),
            allDay: true,
          ),
        );
        await sync(days);
        expect(local.all.single.fields.allDay, isTrue);
      });

      test('the editable mirror is not limited', () async {
        remote.add(work, event(at(15, 19), at(15, 21)));
        expect((await sync(editable)).localCreated, 1);
      });
    });

    test('a block that was changed or deleted at work is restored', () async {
      remote.add(
        personal,
        EventFields(title: 'Dentist', start: at(16).toUtc(), end: at(16, 11).toUtc()),
      );
      await sync(blocks);
      await sync(blocks);
      final block = local.all.single;
      await local.update(block.ref, block.fields.copyWith(title: 'Edited'));
      expect((await sync(blocks)).localUpdated, 1);
      expect(local.all.single.fields.title, 'Privé');

      local.remove(local.all.single.key);
      expect((await sync(blocks)).localCreated, 1);
      await expectSettled(blocks);
    });

    test('switching a calendar off removes its blocks', () async {
      remote.add(
        personal,
        EventFields(title: 'Dentist', start: at(16).toUtc(), end: at(16, 11).toUtc()),
      );
      await sync(blocks);
      final report = await sync(blocks.copyWith(reverse: {personal: ReverseMode.off}));
      expect(report.localDeleted, 1);
      expect(local.all, isEmpty);
    });

    test('each occurrence of a series becomes its own block', () async {
      remote.objects['${personal}series.ics'] = (
        'BEGIN:VCALENDAR\r\n'
            'BEGIN:VEVENT\r\nUID:s\r\nRECURRENCE-ID:20261215T090000Z\r\n'
            'DTSTART:20261215T090000Z\r\nDTEND:20261215T100000Z\r\nSUMMARY:Gym\r\nEND:VEVENT\r\n'
            'BEGIN:VEVENT\r\nUID:s\r\nRECURRENCE-ID:20261222T090000Z\r\n'
            'DTSTART:20261222T090000Z\r\nDTEND:20261222T100000Z\r\nSUMMARY:Gym\r\nEND:VEVENT\r\n'
            'END:VCALENDAR\r\n',
        '"s1"',
      );
      final report = await sync(blocks);
      expect(report.localCreated, 2);
      await expectSettled(blocks);
    });
  });

  test('both directions together settle', () async {
    local.add('a', 'Standup', at(15), participation: Participation.accepted);
    local.add('b', 'Focus', at(15, 13));
    remote.add(
      personal,
      EventFields(title: 'Dentist', start: at(16).toUtc(), end: at(16, 11).toUtc()),
    );
    remote.add(
      work,
      EventFields(title: 'Planned in Nextcloud', start: at(17).toUtc(), end: at(17, 11).toUtc()),
    );
    final both = editable.copyWith(reverse: {personal: ReverseMode.busy});

    final report = await sync(both);
    expect(report.failures, isEmpty);
    expect(report.remoteCreated, 2);
    expect(report.localCreated, 2);
    await expectSettled(both);
    expect(local.all, hasLength(4));
    expect(remote.all(work), hasLength(3));
    expect(remote.all(personal), hasLength(1));
  });
}
