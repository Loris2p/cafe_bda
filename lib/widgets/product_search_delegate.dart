import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/product.dart';
import '../core/app_theme.dart';

/// Normalise une chaîne (minuscules + accents courants retirés) pour la recherche.
String normalizeSearchText(String input) {
  const Map<String, String> replacements = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'á': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'í': 'i',
    'ô': 'o',
    'ö': 'o',
    'ó': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ú': 'u',
    'ç': 'c',
    'œ': 'oe',
    'æ': 'ae',
  };

  final buffer = StringBuffer();
  for (final char in input.toLowerCase().split('')) {
    buffer.write(replacements[char] ?? char);
  }
  return buffer.toString();
}

/// Filtre les produits disponibles selon [query] et les trie :
/// 1. En stock au bureau (ordre alphabétique)
/// 2. En réserve uniquement (`needsDeskTransfer`, ordre alphabétique)
/// Les produits indisponibles (`!isAvailable`) ou en rupture totale (`isOutOfStock`) sont exclus.
List<Product> filterAndSortProductsForSearch(
  List<Product> products,
  String query,
) {
  final normalizedQuery = normalizeSearchText(query.trim());

  final filtered = products.where((p) {
    if (!p.isAvailable || p.isOutOfStock) return false;
    if (normalizedQuery.isEmpty) return true;

    return normalizeSearchText(p.name).contains(normalizedQuery) ||
        normalizeSearchText(p.category).contains(normalizedQuery) ||
        normalizeSearchText(p.subCategory).contains(normalizedQuery);
  }).toList();

  filtered.sort((a, b) {
    if (a.needsDeskTransfer != b.needsDeskTransfer) {
      return a.needsDeskTransfer ? 1 : -1;
    }
    return normalizeSearchText(a.name).compareTo(normalizeSearchText(b.name));
  });

  return filtered;
}

class ProductSearchDelegate extends SearchDelegate<Product?> {
  final List<Product> products;

  ProductSearchDelegate(this.products)
      : super(searchFieldLabel: 'Rechercher un café, thé...');

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear),
          onPressed: () => query = '',
        ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null),
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    final results = filterAndSortProductsForSearch(products, query);

    // Auto-sélection si un seul résultat disponible directement au bureau
    if (results.length == 1 && !results.first.needsDeskTransfer) {
      final product = results.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        close(context, product);
      });
      return const Center(child: CircularProgressIndicator());
    }

    return _buildList(context, results);
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    final results = filterAndSortProductsForSearch(products, query);
    return _buildList(context, results);
  }

  IconData _categoryIcon(Product p) {
    if (p.category == ProductCategories.the) {
      return Icons.emoji_food_beverage;
    }
    if (p.subCategory == ProductCategories.subDolceGusto) {
      return Icons.coffee_maker;
    }
    return Icons.coffee;
  }

  Widget _buildList(BuildContext context, List<Product> results) {
    if (results.isEmpty) {
      return Center(
        child: Text(
          'Aucun produit trouvé.',
          style: GoogleFonts.poppins(color: context.textMuted),
        ),
      );
    }

    final isDark = context.isDark;

    return ListView.separated(
      itemCount: results.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: context.borderColor),
      itemBuilder: (context, index) {
        final p = results[index];
        final needsTransfer = p.needsDeskTransfer;

        return ListTile(
          leading: CircleAvatar(
            backgroundColor: needsTransfer
                ? (isDark
                    ? Colors.amber.withValues(alpha: 0.2)
                    : Colors.amber.shade100)
                : Theme.of(context).primaryColor.withValues(alpha: 0.15),
            child: Icon(
              _categoryIcon(p),
              size: 20,
              color: needsTransfer
                  ? (isDark ? Colors.amber.shade300 : Colors.amber.shade900)
                  : Theme.of(context).primaryColor,
            ),
          ),
          title: Text(
            p.name,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              color: context.textPrimary,
            ),
          ),
          subtitle: Text(
            '${p.subCategory} · ${p.price.toStringAsFixed(2)} €',
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: context.textMuted,
            ),
          ),
          trailing: _buildStockPill(context, p),
          onTap: () => close(context, p),
        );
      },
    );
  }

  Widget _buildStockPill(BuildContext context, Product p) {
    if (!p.trackStock) return const SizedBox.shrink();
    final isDark = context.isDark;

    if (p.needsDeskTransfer) {
      final amberFg = isDark ? Colors.amber.shade300 : Colors.amber.shade900;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.amber.withValues(alpha: 0.2)
              : Colors.amber.shade100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inventory_2, size: 12, color: amberFg),
            const SizedBox(width: 4),
            Text(
              'Réserve (${p.stockReserve})',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: amberFg,
              ),
            ),
          ],
        ),
      );
    }

    final isLow = p.isLowStock;
    final bg = isLow
        ? (isDark
            ? Colors.orange.withValues(alpha: 0.2)
            : Colors.orange.shade100)
        : (isDark ? Colors.blue.withValues(alpha: 0.2) : Colors.blue.shade50);
    final fg = isLow
        ? (isDark ? Colors.orange.shade300 : Colors.orange.shade900)
        : (isDark ? Colors.blue.shade200 : Colors.blue.shade900);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '${p.stockBureau} dispo',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }
}
