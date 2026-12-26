import 'package:cloud_firestore/cloud_firestore.dart';

import 'day_key.dart';
import 'events.dart';

class FirestoreDishes implements EventRepository<Dish> {
  FirestoreDishes(this.owner);
  final DocumentReference<Map<String, dynamic>> owner;
  CollectionReference<Map<String, dynamic>> _dishes(DayKey day) =>
      owner.collection('days').doc(day.toString()).collection('dishes');

  @override
  Future<List<Dish>> read(DayKey day) async {
    final snapshot = await _dishes(day)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs
        .map((doc) => decode(doc.id, day, doc.data()))
        .toList(growable: false);
  }

  static Dish decode(String id, DayKey day, Map<String, dynamic> data) => Dish(
    id,
    day,
    meal: Meal.values.byName(data['meal'] as String),
    title: data['title'] as String,
    kcal: (data['kcal'] as num).toDouble(),
    proteinG: (data['proteinG'] as num).toDouble(),
    carbsG: (data['carbsG'] as num).toDouble(),
    fatG: (data['fatG'] as num).toDouble(),
  );
  static Map<String, Object> encode(Dish dish) => {
    'meal': dish.meal.name,
    'title': dish.title,
    'kcal': dish.kcal,
    'proteinG': dish.proteinG,
    'carbsG': dish.carbsG,
    'fatG': dish.fatG,
  };
  @override
  Future<void> put(Dish event, {bool replace = false}) async {
    if (replace) {
      throw UnsupportedError('Saved dishes are read-only');
    }
    final doc = _dishes(event.day).doc(event.id);
    final fields = encode(event);
    await owner.firestore.runTransaction((tx) async {
      final old = await tx.get(doc);
      if (!old.exists) {
        tx.set(doc, fields);
      } else if (fields.entries.any((e) => old.data()![e.key] != e.value)) {
        throw StateError('Conflicting dish ID');
      }
    });
  }

  @override
  Future<void> remove(DayKey day, String id) => _dishes(day).doc(id).delete();
}
