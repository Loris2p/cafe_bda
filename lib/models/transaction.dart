import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/utils.dart';

/// Type de transaction financière.
enum TransactionType { purchase, topUp }

/// Représente une opération (vente ou rechargement) effectuée dans la boutique.
class CafeTransaction {
  final String id;
  
  /// Client concerné.
  final String studentId;
  final String studentName;
  
  /// Administrateur ayant effectué l'opération.
  final String responsibleId;
  final String responsibleName;
  
  /// Quantité (nb produits) pour une vente, ou Montant (€) pour un rechargement.
  final double amount;
  
  /// Montant total TTC en Euros de l'opération.
  final double price;
  
  final TransactionType type;
  
  /// Méthode de règlement (Lydia, Espèces, Crédit, Autre...).
  final String paymentMethod;
  
  /// ID du produit vendu (si type == purchase).
  final String? productId;

  /// Nom du produit vendu (si type == purchase).
  final String? productName;
  
  final DateTime timestamp;

  CafeTransaction({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.responsibleId,
    required this.responsibleName,
    required this.amount,
    required this.price,
    required this.type,
    required this.paymentMethod,
    this.productId,
    this.productName,
    required this.timestamp,
  });

  factory CafeTransaction.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return CafeTransaction(
      id: doc.id,
      studentId: data['studentId'] ?? '',
      studentName: data['studentName'] ?? '',
      responsibleId: data['responsibleId'] ?? '',
      responsibleName: data['responsibleName'] ?? '',
      amount: parseDouble(data['amount']),
      price: parseDouble(data['price']),
      type: data['type'] == 'topUp' ? TransactionType.topUp : TransactionType.purchase,
      paymentMethod: data['paymentMethod'] ?? '',
      productId: data['productId'],
      productName: data['productName'],
      timestamp: parseRequiredFirestoreDate(data['timestamp']),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'studentId': studentId,
      'studentName': studentName,
      'responsibleId': responsibleId,
      'responsibleName': responsibleName,
      'amount': amount,
      'price': price,
      'type': type == TransactionType.topUp ? 'topUp' : 'purchase',
      'paymentMethod': paymentMethod,
      'productId': productId,
      'productName': productName,
      'timestamp': timestamp,
    };
  }
}

/// Résumé du produit le plus consommé par un étudiant.
class FavoriteProduct {
  final String productName;
  final String? productId;
  final int totalCount;

  const FavoriteProduct({
    required this.productName,
    required this.totalCount,
    this.productId,
  });
}

/// Calcule le produit préféré à partir d'une liste de transactions d'un étudiant.
/// Retourne `null` si aucun achat nommé n'est présent.
FavoriteProduct? computeFavoriteProduct(List<CafeTransaction> transactions) {
  final counts = <String, int>{};
  final latestTimestamp = <String, DateTime>{};
  final productIds = <String, String?>{};

  for (final t in transactions) {
    if (t.type != TransactionType.purchase) continue;
    final name = t.productName?.trim();
    if (name == null || name.isEmpty) continue;

    final qty = t.amount.round() > 0 ? t.amount.round() : 1;
    counts[name] = (counts[name] ?? 0) + qty;

    final prevDate = latestTimestamp[name];
    if (prevDate == null || t.timestamp.isAfter(prevDate)) {
      latestTimestamp[name] = t.timestamp;
      productIds[name] = t.productId;
    }
  }

  if (counts.isEmpty) return null;

  String? bestName;
  int bestCount = -1;
  DateTime? bestDate;

  for (final entry in counts.entries) {
    final name = entry.key;
    final count = entry.value;
    final date = latestTimestamp[name]!;

    if (count > bestCount ||
        (count == bestCount && (bestDate == null || date.isAfter(bestDate)))) {
      bestName = name;
      bestCount = count;
      bestDate = date;
    }
  }

  if (bestName == null) return null;

  return FavoriteProduct(
    productName: bestName,
    productId: productIds[bestName],
    totalCount: bestCount,
  );
}
