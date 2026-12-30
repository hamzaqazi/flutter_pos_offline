import 'package:ad_shop_pos/data/services/product_suggestions.dart';
import 'package:ad_shop_pos/data/services/shop_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Built-in lists', () {
    test('every shop type but Other has its own suggestions', () {
      for (final type in ShopType.values) {
        final list = productSuggestionsFor(type);
        if (type == ShopType.other) {
          expect(list, isEmpty);
        } else {
          expect(list.length, greaterThanOrEqualTo(15), reason: type.name);
        }
      }
    });

    test('each suggestion sits in one of its type\'s own categories', () {
      for (final type in ShopType.values) {
        for (final s in productSuggestionsFor(type)) {
          expect(
            type.categories,
            contains(s.category),
            reason: '${type.name}: ${s.name}',
          );
        }
      }
    });

    test('no name is listed twice for a type', () {
      for (final type in ShopType.values) {
        final names = productSuggestionsFor(
          type,
        ).map((s) => s.name.toLowerCase()).toList();
        expect(names.toSet().length, names.length, reason: type.name);
      }
    });

    test('a café gets tea and coffee, a restaurant gets roghni naan', () {
      final cafe = productSuggestionsFor(ShopType.cafe).map((s) => s.name);
      expect(cafe, containsAll(['Doodh patti', 'Cappuccino']));
      final food = productSuggestionsFor(
        ShopType.restaurant,
      ).map((s) => s.name);
      expect(food, contains('Roghni naan'));
    });
  });

  group('Matching what is typed', () {
    List<String> names(String q, {List<String> existing = const []}) =>
        matchProductSuggestions(
          type: ShopType.restaurant,
          query: q,
          existingNames: existing,
          limit: 50,
        ).map((s) => s.name).toList();

    test('an empty name offers the start of the list', () {
      final list = matchProductSuggestions(
        type: ShopType.cafe,
        query: '',
        existingNames: const [],
      );
      expect(list.length, 12);
      expect(list.first.name, 'Doodh patti');
    });

    test('narrows to names with a word starting with what is typed', () {
      expect(names('naan'), ['Roghni naan', 'Plain naan', 'Garlic naan']);
      expect(names('  NAAN '), ['Roghni naan', 'Plain naan', 'Garlic naan']);
    });

    test('word starts come before matches inside a word', () {
      final list = names('ka');
      expect(list.first, 'Chicken karahi');
      // "Seekh kabab" has a word starting "ka" too; "Malai boti" none.
      expect(list, contains('Seekh kabab'));
      expect(list, isNot(contains('Malai boti')));
    });

    test('leaves out what the shop already sells', () {
      expect(names('naan', existing: ['roghni NAAN', 'Plain naan']), [
        'Garlic naan',
      ]);
    });

    test('shows nothing once the name is exactly a suggestion', () {
      expect(names('Roghni naan'), isEmpty);
    });

    test('nothing for Other shop', () {
      expect(
        matchProductSuggestions(
          type: ShopType.other,
          query: '',
          existingNames: const [],
        ),
        isEmpty,
      );
    });
  });

  test('bottled water in a café counts stock; a repair never does', () {
    final water = productSuggestionsFor(
      ShopType.cafe,
    ).firstWhere((s) => s.name == 'Mineral water');
    expect(water.tracksStock, isTrue);
    final repair = productSuggestionsFor(
      ShopType.electronics,
    ).firstWhere((s) => s.name == 'Screen replacement');
    expect(repair.tracksStock, isFalse);
  });
}
