import 'package:cloud_firestore/cloud_firestore.dart';

import 'day_key.dart';
import 'events.dart';

class WaterStore implements EventRepository<Water> {
  WaterStore(this.owner);
  final DocumentReference<Map<String, dynamic>>? owner;
  final _memory = MemoryRepository<Water>();
  static const standard = 250;
  int _quick = standard;
  int get quick => _quick;
  int _sequence = 0;
  Future<void> load() async {
    final ref = owner;
    if (ref == null) return;
    final doc = await ref
        .collection('preferences')
        .doc('water')
        .get(const GetOptions(source: Source.server));
    _quick = doc.data()?['ml'] as int? ?? standard;
  }

  Future<void> configure(int ml) async {
    if (ml <= 0 || ml > 999999) throw ArgumentError.value(ml);
    await owner?.collection('preferences').doc('water').set({'ml': ml});
    _quick = ml;
  }

  CollectionReference<Map<String, dynamic>> _events(DayKey day) =>
      owner!.collection('days').doc(day.toString()).collection('events');

  Water draft(DayKey day, DiaryClock clock) {
    final now = clock.now();
    final offset = clock.offset ?? now.toLocal().timeZoneOffset;
    final id = owner == null ? 'local-${_sequence++}' : _events(day).doc().id;
    return Water(id, day, ml: quick, recordedAt: now, offset: offset);
  }

  @override
  Future<List<Water>> read(DayKey day) async {
    final entries = owner == null
        ? [...await _memory.read(day)]
        : (await _events(day)
                  .where('type', isEqualTo: 'water')
                  .get(const GetOptions(source: Source.server)))
              .docs
              .map((doc) {
                final data = doc.data();
                return Water(
                  doc.id,
                  day,
                  ml: data['ml'] as int,
                  recordedAt: (data['recordedAt'] as Timestamp).toDate(),
                  offset: Duration(minutes: data['offsetMinutes'] as int),
                );
              })
              .toList();
    entries.sort((a, b) => b.recordedUtc.compareTo(a.recordedUtc));
    return entries;
  }

  @override
  Future<void> put(Water event, {bool replace = false}) async {
    if (replace) throw UnsupportedError('Water entries are immutable');
    if (owner == null) return _memory.put(event);
    final doc = _events(event.day).doc(event.id);
    await owner!.firestore.runTransaction((tx) async {
      if (!(await tx.get(doc)).exists) {
        tx.set(doc, {
          'type': 'water',
          'ml': event.ml,
          'recordedAt': Timestamp.fromDate(event.recordedUtc),
          'offsetMinutes': event.offset.inMinutes,
        });
      }
    });
  }

  @override
  Future<void> remove(DayKey day, String id) =>
      owner == null ? _memory.remove(day, id) : _events(day).doc(id).delete();
}
