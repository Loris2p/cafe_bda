import 'package:flutter_test/flutter_test.dart';
import 'package:boutique_bda/models/product.dart';
import 'package:boutique_bda/widgets/product_search_delegate.dart';

void main() {
  final sampleProducts = [
    Product(
      id: '1',
      name: 'Ristretto',
      price: 0.50,
      category: ProductCategories.cafe,
      subCategory: ProductCategories.subNespresso,
      stockBureau: 12,
      stockReserve: 20,
    ),
    Product(
      id: '2',
      name: 'Arpeggio',
      price: 0.50,
      category: ProductCategories.cafe,
      subCategory: ProductCategories.subNespresso,
      stockBureau: 0,
      stockReserve: 10,
    ),
    Product(
      id: '3',
      name: 'Thé Vert Menthe',
      price: 0.50,
      category: ProductCategories.the,
      subCategory: 'Thé Vert',
      stockBureau: 8,
      stockReserve: 0,
    ),
    Product(
      id: '4',
      name: 'Cappuccino',
      price: 0.60,
      category: ProductCategories.cafe,
      subCategory: ProductCategories.subDolceGusto,
      stockBureau: 5,
      stockReserve: 16,
    ),
    Product(
      id: '5',
      name: 'Rupture Totale',
      price: 0.50,
      category: ProductCategories.cafe,
      subCategory: ProductCategories.subNespresso,
      stockBureau: 0,
      stockReserve: 0,
    ),
    Product(
      id: '6',
      name: 'Produit Masqué',
      price: 0.50,
      isAvailable: false,
      category: ProductCategories.cafe,
      subCategory: ProductCategories.subNespresso,
      stockBureau: 10,
      stockReserve: 10,
    ),
  ];

  group('normalizeSearchText', () {
    test('normalizes case and French accents', () {
      expect(normalizeSearchText('Thé Épicé À l\'Âme'), 'the epice a l\'ame');
      expect(normalizeSearchText('Café Crème'), 'cafe creme');
      expect(normalizeSearchText('Cœur'), 'coeur');
    });
  });

  group('filterAndSortProductsForSearch', () {
    test('excludes unavailable and out-of-stock products', () {
      final results = filterAndSortProductsForSearch(sampleProducts, '');
      final ids = results.map((p) => p.id).toList();

      expect(ids, isNot(contains('5')));
      expect(ids, isNot(contains('6')));
      expect(results.length, 4);
    });

    test('places bureau products before reserve products alphabetically', () {
      final results = filterAndSortProductsForSearch(sampleProducts, '');
      final names = results.map((p) => p.name).toList();

      // En bureau : Cappuccino, Ristretto, Thé Vert Menthe (ordre alpha)
      // Puis en réserve : Arpeggio
      expect(names, ['Cappuccino', 'Ristretto', 'Thé Vert Menthe', 'Arpeggio']);
    });

    test('matches accent-insensitive queries on name and category', () {
      final theResults = filterAndSortProductsForSearch(sampleProducts, 'the');
      expect(theResults.map((p) => p.name), ['Thé Vert Menthe']);

      final cafeResults = filterAndSortProductsForSearch(sampleProducts, 'cafe');
      expect(cafeResults.map((p) => p.name), ['Cappuccino', 'Ristretto', 'Arpeggio']);
    });

    test('matches queries on subCategory', () {
      final dolceResults = filterAndSortProductsForSearch(sampleProducts, 'dolce');
      expect(dolceResults.map((p) => p.name), ['Cappuccino']);
    });
  });
}
