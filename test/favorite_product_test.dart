import 'package:flutter_test/flutter_test.dart';
import 'package:boutique_bda/models/transaction.dart';
import 'package:boutique_bda/models/student.dart';
import 'package:boutique_bda/main.dart';

CafeTransaction _makeTx({
  required TransactionType type,
  String? productName,
  String? productId,
  double amount = 1,
  DateTime? timestamp,
}) {
  return CafeTransaction(
    id: 'tx',
    studentId: '12345',
    studentName: 'Jean Dupont',
    responsibleId: 'resp',
    responsibleName: 'Admin',
    amount: amount,
    price: type == TransactionType.purchase ? 0.50 * amount : amount,
    type: type,
    paymentMethod: 'Crédit',
    productId: productId,
    productName: productName,
    timestamp: timestamp ?? DateTime(2026, 1, 1),
  );
}

void main() {
  group('computeFavoriteProduct', () {
    test('retourne null quand la liste est vide', () {
      expect(computeFavoriteProduct([]), isNull);
    });

    test('ignore les rechargements et les achats sans nom de produit', () {
      final txs = [
        _makeTx(type: TransactionType.topUp, amount: 10),
        _makeTx(type: TransactionType.purchase, productName: null),
        _makeTx(type: TransactionType.purchase, productName: '   '),
      ];

      expect(computeFavoriteProduct(txs), isNull);
    });

    test('cumule les quantités et retourne le produit le plus consommé', () {
      final txs = [
        _makeTx(
          type: TransactionType.purchase,
          productId: 'p1',
          productName: 'Ristretto',
          amount: 1,
          timestamp: DateTime(2026, 1, 1),
        ),
        _makeTx(
          type: TransactionType.purchase,
          productId: 'p2',
          productName: 'Volluto',
          amount: 3,
          timestamp: DateTime(2026, 1, 2),
        ),
        _makeTx(
          type: TransactionType.purchase,
          productId: 'p1',
          productName: 'Ristretto',
          amount: 1,
          timestamp: DateTime(2026, 1, 3),
        ),
        _makeTx(type: TransactionType.topUp, amount: 20),
      ];

      final fav = computeFavoriteProduct(txs);
      expect(fav, isNotNull);
      expect(fav!.productName, 'Volluto');
      expect(fav.productId, 'p2');
      expect(fav.totalCount, 3);
    });

    test('départage une égalité sur la transaction la plus récente', () {
      final txs = [
        _makeTx(
          type: TransactionType.purchase,
          productId: 'p1',
          productName: 'Ristretto',
          amount: 2,
          timestamp: DateTime(2026, 1, 1),
        ),
        _makeTx(
          type: TransactionType.purchase,
          productId: 'p2',
          productName: 'Roma',
          amount: 2,
          timestamp: DateTime(2026, 1, 5),
        ),
      ];

      final fav = computeFavoriteProduct(txs);
      expect(fav, isNotNull);
      expect(fav!.productName, 'Roma');
      expect(fav.totalCount, 2);
    });
  });

  group('TabProvider.openSaleForStudent', () {
    test('bascule sur l\'onglet 1 et consomme l\'étudiant une seule fois', () {
      final provider = TabProvider();
      final student = Student(
        id: '42',
        firstName: 'Alice',
        lastName: 'Martin',
        studentId: '42',
        classGroup: 'ING3',
      );

      var notified = 0;
      provider.addListener(() => notified++);

      provider.openSaleForStudent(student);
      expect(provider.selectedIndex, 1);
      expect(notified, 1);

      final firstConsume = provider.consumePendingSaleStudent();
      expect(firstConsume, same(student));
      expect(notified, 1); // Ne doit pas re-notifier

      expect(provider.consumePendingSaleStudent(), isNull);
    });
  });
}
