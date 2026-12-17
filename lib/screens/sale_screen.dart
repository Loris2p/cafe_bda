import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/student.dart';
import '../models/product.dart';
import '../models/transaction.dart';
import '../models/app_user.dart';
import '../services/firebase_service.dart';
import '../widgets/student_search_delegate.dart';
import '../widgets/product_search_delegate.dart';
import '../main.dart';
import '../core/app_theme.dart';
import '../core/utils.dart';

class SaleScreen extends StatefulWidget {
  final Student? initialStudent;

  const SaleScreen({super.key, this.initialStudent});

  @override
  State<SaleScreen> createState() => _SaleScreenState();
}

class _SaleScreenState extends State<SaleScreen> {
  Student? _selectedStudent;
  Product? _selectedProduct;
  int _quantity = 1;
  String _paymentMethod = 'Crédit';
  final TextEditingController _otherPaymentController = TextEditingController();
  bool _isProcessing = false;

  String _selectedCategoryFilter = 'Tous'; // 'Tous', 'Nespresso', 'Dolce Gusto', 'Thé'

  late Stream<List<Student>> _studentsStream;
  late Stream<List<Product>> _productsStream;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _selectedStudent = widget.initialStudent;
  }

  @override
  void dispose() {
    _otherPaymentController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final firebaseService = Provider.of<FirebaseService>(context);
      _studentsStream = firebaseService.getStudents();
      _productsStream = firebaseService.getProducts();
      _isInitialized = true;
    }

    final pendingStudent = Provider.of<TabProvider>(context).consumePendingSaleStudent();
    if (pendingStudent != null) {
      _selectedStudent = pendingStudent;
    }
  }

  final List<Product> _expressProducts = [
    Product(
      id: '',
      name: 'Café Nespresso (Express)',
      price: 0.50,
      category: ProductCategories.cafe,
      subCategory: ProductCategories.subNespresso,
      trackStock: false,
    ),
    Product(
      id: '',
      name: 'Café Dolce Gusto (Express)',
      price: 0.50,
      category: ProductCategories.cafe,
      subCategory: ProductCategories.subDolceGusto,
      trackStock: false,
    ),
    Product(
      id: '',
      name: 'Thé / Infusion (Express)',
      price: 0.50,
      category: ProductCategories.the,
      subCategory: 'Général',
      trackStock: false,
    ),
  ];

  Future<void> _openProductSearch(List<Product> allProducts) async {
    final result = await showSearch<Product?>(
      context: context,
      delegate: ProductSearchDelegate(allProducts),
    );
    if (result == null || !mounted) return;

    if (result.isOutOfStock) {
      showCustomSnackBar(
        context,
        message: '${result.name} est en rupture totale (ni au bureau, ni en réserve).',
        backgroundColor: Colors.red,
        icon: Icons.cancel,
      );
      return;
    }
    if (result.needsDeskTransfer) {
      _showPromptTransferDialog(context, result);
      return;
    }
    setState(() {
      _selectedProduct = result;
      _quantity = 1;
    });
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

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Product>>(
      stream: _productsStream,
      builder: (context, productSnapshot) {
        final allProducts = productSnapshot.data ?? [];

        Product? activeProduct = _selectedProduct;
        if (activeProduct != null && activeProduct.id.isNotEmpty) {
          final match = allProducts.where((p) => p.id == activeProduct!.id);
          if (match.isNotEmpty) {
            activeProduct = match.first;
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Nouvelle Vente'),
            actions: [
              IconButton(
                tooltip: 'Rechercher un café / thé',
                icon: const Icon(Icons.search),
                onPressed: () => _openProductSearch(allProducts),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 780;
              if (isWide) {
                return _buildDesktopPosLayout(
                  productSnapshot,
                  allProducts,
                  activeProduct,
                  constraints.maxWidth,
                );
              }
              return _buildMobileLayout(
                productSnapshot,
                allProducts,
                activeProduct,
              );
            },
          ),
        );
      },
    );
  }

  // =========================================================================
  // LAYOUT MOBILE (< 780px) : En-tête condensé + Liste compacte + Sticky bar
  // =========================================================================
  Widget _buildMobileLayout(
    AsyncSnapshot<List<Product>> snapshot,
    List<Product> allProducts,
    Product? activeProduct,
  ) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Column(
            children: [
              _buildStudentSelector(compact: true),
              const SizedBox(height: 10),
              _buildPaymentSelector(compact: true),
              if (_paymentMethod == 'Autre') ...[
                const SizedBox(height: 8),
                _buildOtherPaymentField(),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: context.borderColor),
        _buildCatalogToolbar(allProducts, showSearchLabel: false),
        Expanded(
          child: _buildCatalogContent(
            snapshot,
            allProducts,
            activeProduct,
            useTwoColumns: false,
          ),
        ),
        _buildMobileStickyCheckout(activeProduct),
      ],
    );
  }

  // =========================================================================
  // LAYOUT DESKTOP / POS (>= 780px) : Catalogue à gauche | Ticket à droite
  // =========================================================================
  Widget _buildDesktopPosLayout(
    AsyncSnapshot<List<Product>> snapshot,
    List<Product> allProducts,
    Product? activeProduct,
    double maxWidth,
  ) {
    final useTwoColumnsInCatalog = maxWidth >= 1150;
    final panelWidth = (maxWidth * 0.36).clamp(330.0, 420.0);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Colonne gauche : Catalogue produits
        Expanded(
          child: Column(
            children: [
              _buildCatalogToolbar(allProducts, showSearchLabel: true),
              Divider(height: 1, color: context.borderColor),
              Expanded(
                child: _buildCatalogContent(
                  snapshot,
                  allProducts,
                  activeProduct,
                  useTwoColumns: useTwoColumnsInCatalog,
                ),
              ),
            ],
          ),
        ),
        VerticalDivider(width: 1, thickness: 1, color: context.borderColor),
        // Colonne droite : Panneau Caisse / Ticket
        SizedBox(
          width: panelWidth,
          child: _buildDesktopTicketPanel(activeProduct),
        ),
      ],
    );
  }

  Widget _buildDesktopTicketPanel(Product? activeProduct) {
    final primary = Theme.of(context).primaryColor;
    final maxAvailable = (activeProduct != null && activeProduct.trackStock)
        ? activeProduct.stockBureau
        : 999;
    final effectiveQty =
        maxAvailable > 0 ? _quantity.clamp(1, maxAvailable) : 1;
    final total = (activeProduct?.price ?? 0.0) * effectiveQty;
    final canProcess =
        _selectedStudent != null && activeProduct != null && !_isProcessing;
    final navigator = Navigator.of(context);

    String buttonLabel = 'CONFIRMER L\'ACHAT';
    if (_selectedStudent == null && activeProduct == null) {
      buttonLabel = 'CHOISIR CLIENT & PRODUIT';
    } else if (_selectedStudent == null) {
      buttonLabel = 'CHOISIR UN CLIENT';
    } else if (activeProduct == null) {
      buttonLabel = 'CHOISIR UN PRODUIT';
    }

    return Container(
      color: context.surfaceColor,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.point_of_sale, color: primary, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Ticket de vente',
                        style: GoogleFonts.poppins(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: context.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  _buildPanelLabel('Client'),
                  const SizedBox(height: 8),
                  _buildStudentSelector(compact: false),
                  const SizedBox(height: 18),

                  _buildPanelLabel('Mode de règlement'),
                  const SizedBox(height: 8),
                  _buildPaymentSelector(compact: false),
                  if (_paymentMethod == 'Autre') ...[
                    const SizedBox(height: 10),
                    _buildOtherPaymentField(),
                  ],
                  const SizedBox(height: 20),

                  _buildPanelLabel('Produit sélectionné'),
                  const SizedBox(height: 8),
                  if (activeProduct == null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 22,
                      ),
                      decoration: BoxDecoration(
                        color: context.subtleSurfaceColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: context.borderColor),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.coffee_outlined,
                            size: 28,
                            color: context.textMuted,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Cliquez un produit dans le catalogue\nou utilisez la recherche',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: context.textMuted,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: primary.withValues(
                          alpha: context.isDark ? 0.16 : 0.08,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: primary, width: 1.5),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: primary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  _categoryIcon(activeProduct),
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      activeProduct.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: context.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      '${activeProduct.price.toStringAsFixed(2)} € / unité',
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        color: context.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Retirer',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() {
                                  _selectedProduct = null;
                                  _quantity = 1;
                                }),
                                icon: Icon(
                                  Icons.close,
                                  size: 18,
                                  color: context.textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Divider(height: 1, color: context.borderColor),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Quantité',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: context.textSecondary,
                                ),
                              ),
                              _buildQuantityStepper(
                                effectiveQty,
                                maxAvailable,
                                primary,
                              ),
                            ],
                          ),
                          if (activeProduct.trackStock &&
                              effectiveQty >= maxAvailable &&
                              maxAvailable > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Stock bureau max atteint ($maxAvailable dispo)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.orange.shade800,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Pied fixe du panneau droit
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: context.surfaceColor,
              border: Border(top: BorderSide(color: context.borderColor)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total à régler',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: context.textMuted,
                      ),
                    ),
                    Text(
                      '${total.toStringAsFixed(2)} €',
                      style: GoogleFonts.poppins(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _isProcessing
                    ? const CircularProgressIndicator()
                    : ElevatedButton(
                        onPressed: canProcess
                            ? () => _processSale(
                                  navigator,
                                  activeProduct,
                                  effectiveQty,
                                )
                            : null,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 54),
                        ),
                        child: Text(buttonLabel),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // COMPOSANTS PARTAGÉS (CLIENT, PAIEMENT, CATALOGUE, CHECKOUT)
  // =========================================================================
  Widget _buildPanelLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.poppins(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: context.textMuted,
      ),
    );
  }

  Widget _buildOtherPaymentField() {
    return TextField(
      controller: _otherPaymentController,
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        hintText: 'Précisez le moyen de paiement (Ex: Chèque, BDA...)',
        prefixIcon: Icon(Icons.edit_note, size: 20),
      ),
    );
  }

  Widget _buildStudentSelector({required bool compact}) {
    return StreamBuilder<List<Student>>(
      stream: _studentsStream,
      builder: (context, snapshot) {
        final students = snapshot.data ?? [];
        final selected = _selectedStudent;
        final isNegative = selected != null && selected.balance < 0;

        return InkWell(
          onTap: () async {
            final result = await showSearch<Student?>(
              context: context,
              delegate: StudentSearchDelegate(students),
            );
            if (result != null && mounted) {
              setState(() => _selectedStudent = result);
            }
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: compact ? 10 : 12,
            ),
            decoration: BoxDecoration(
              color: compact ? context.surfaceColor : context.subtleSurfaceColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected != null
                    ? Theme.of(context).primaryColor
                    : context.borderColor,
                width: selected != null ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: compact ? 17 : 19,
                  backgroundColor: selected != null
                      ? Theme.of(context).primaryColor
                      : context.surfaceVariantColor,
                  child: Icon(
                    selected != null ? Icons.person : Icons.person_search,
                    size: compact ? 18 : 20,
                    color: selected != null ? Colors.white : context.textMuted,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    selected?.fullName ?? 'Choisir un étudiant',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: selected != null
                          ? context.textPrimary
                          : context.textMuted,
                    ),
                  ),
                ),
                if (selected != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isNegative
                          ? Colors.red.withValues(alpha: 0.15)
                          : Theme.of(context)
                              .primaryColor
                              .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${selected.balance.toStringAsFixed(2)} €',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isNegative
                            ? Colors.red
                            : Theme.of(context).primaryColor,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 4),
                Icon(Icons.chevron_right, size: 20, color: context.textMuted),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaymentSelector({required bool compact}) {
    final methods = ['Crédit', 'Espèces', 'Lydia', 'Autre'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.surfaceVariantColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: methods.map((m) {
          final isSelected = _paymentMethod == m;
          return Expanded(
            child: InkWell(
              onTap: () => setState(() => _paymentMethod = m),
              borderRadius: BorderRadius.circular(11),
              child: Container(
                padding: EdgeInsets.symmetric(
                  vertical: compact ? 8 : 10,
                  horizontal: 4,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? context.surfaceColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: context.isDark ? 0.2 : 0.05,
                            ),
                            blurRadius: 4,
                          ),
                        ]
                      : [],
                ),
                child: Center(
                  child: Text(
                    m,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : context.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCatalogToolbar(
    List<Product> allProducts, {
    required bool showSearchLabel,
  }) {
    final primary = Theme.of(context).primaryColor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('Tous', Icons.apps),
                  const SizedBox(width: 6),
                  _buildFilterChip('Nespresso', Icons.coffee),
                  const SizedBox(width: 6),
                  _buildFilterChip('Dolce Gusto', Icons.coffee_maker),
                  const SizedBox(width: 6),
                  _buildFilterChip('Thé', Icons.emoji_food_beverage),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: () => _openProductSearch(allProducts),
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: showSearchLabel ? 12 : 9,
                  vertical: 9,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search, size: 19, color: primary),
                    if (showSearchLabel) ...[
                      const SizedBox(width: 6),
                      Text(
                        'Rechercher',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, IconData icon) {
    final isSelected = _selectedCategoryFilter == label;
    final theme = Theme.of(context);
    return FilterChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selected: isSelected,
      showCheckmark: false,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: isSelected ? Colors.white : context.textSecondary,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: isSelected ? Colors.white : context.textSecondary,
            ),
          ),
        ],
      ),
      selectedColor: theme.primaryColor,
      backgroundColor: context.surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isSelected ? theme.primaryColor : context.strongBorderColor,
        ),
      ),
      onSelected: (_) => setState(() => _selectedCategoryFilter = label),
    );
  }

  Widget _buildCatalogContent(
    AsyncSnapshot<List<Product>> snapshot,
    List<Product> allProducts,
    Product? activeProduct, {
    required bool useTwoColumns,
  }) {
    if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }

    final available = allProducts.where((p) => p.isAvailable).toList();
    final filtered = available.where((p) {
      if (_selectedCategoryFilter == 'Nespresso') {
        return p.subCategory == ProductCategories.subNespresso;
      }
      if (_selectedCategoryFilter == 'Dolce Gusto') {
        return p.subCategory == ProductCategories.subDolceGusto;
      }
      if (_selectedCategoryFilter == 'Thé') {
        return p.category == ProductCategories.the;
      }
      return true;
    }).toList();

    final bureauProducts = filtered
        .where((p) => !p.isOutOfStock && !p.needsDeskTransfer)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final reserveProducts = filtered
        .where((p) => p.needsDeskTransfer)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      children: [
        _buildExpressSalesSection(activeProduct),
        const SizedBox(height: 6),
        if (bureauProducts.isEmpty && reserveProducts.isEmpty && snapshot.hasData)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'Aucun produit disponible dans cette sélection.',
                style: GoogleFonts.poppins(color: context.textMuted),
              ),
            ),
          )
        else ...[
          if (bureauProducts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Aucun produit en stock au bureau dans cette catégorie.',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: context.textMuted,
                  ),
                ),
              ),
            )
          else if (useTwoColumns)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 10,
                mainAxisExtent: 64,
              ),
              itemCount: bureauProducts.length,
              itemBuilder: (context, index) =>
                  _buildCompactProductTile(bureauProducts[index], activeProduct),
            )
          else
            ...bureauProducts.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildCompactProductTile(p, activeProduct),
                )),
          if (reserveProducts.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildReserveExpander(reserveProducts),
          ],
        ],
      ],
    );
  }

  Widget _buildCompactProductTile(Product p, Product? activeProduct) {
    final isSelected = activeProduct?.id == p.id && p.id.isNotEmpty;
    final primary = Theme.of(context).primaryColor;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedProduct = p;
          _quantity = 1;
        });
      },
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? primary.withValues(alpha: context.isDark ? 0.22 : 0.10)
              : context.surfaceColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? primary : context.borderColor,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isSelected ? primary : primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _categoryIcon(p),
                size: 18,
                color: isSelected ? Colors.white : primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: context.textPrimary,
                    ),
                  ),
                  Text(
                    '${p.subCategory} · ${p.price.toStringAsFixed(2)} €',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: context.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _buildStockBadge(p),
            if (isSelected) ...[
              const SizedBox(width: 6),
              Icon(Icons.check_circle, size: 19, color: primary),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuantityStepper(int effectiveQty, int maxAvailable, Color primary) {
    return Container(
      decoration: BoxDecoration(
        color: context.surfaceVariantColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: effectiveQty > 1
                ? () => setState(() => _quantity = effectiveQty - 1)
                : null,
            icon: const Icon(Icons.remove, size: 18),
            color: primary,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$effectiveQty',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: context.textPrimary,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: effectiveQty < maxAvailable
                ? () => setState(() => _quantity = effectiveQty + 1)
                : null,
            icon: const Icon(Icons.add, size: 18),
            color: primary,
          ),
        ],
      ),
    );
  }

  Widget _buildMobileStickyCheckout(Product? activeProduct) {
    final primary = Theme.of(context).primaryColor;
    final navigator = Navigator.of(context);

    return Container(
      decoration: BoxDecoration(
        color: context.surfaceColor,
        border: Border(top: BorderSide(color: context.borderColor)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.25 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: activeProduct == null
              ? Row(
                  children: [
                    Icon(
                      Icons.touch_app_outlined,
                      size: 20,
                      color: context.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Sélectionnez un produit dans la liste ou via la recherche',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: context.textMuted,
                        ),
                      ),
                    ),
                  ],
                )
              : Builder(
                  builder: (context) {
                    final maxAvailable = activeProduct.trackStock
                        ? activeProduct.stockBureau
                        : 999;
                    final effectiveQty =
                        maxAvailable > 0 ? _quantity.clamp(1, maxAvailable) : 1;
                    final total = activeProduct.price * effectiveQty;
                    final canProcess = _selectedStudent != null && !_isProcessing;

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    activeProduct.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: context.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    activeProduct.trackStock &&
                                            effectiveQty >= maxAvailable &&
                                            maxAvailable > 0
                                        ? 'Stock bureau max atteint ($maxAvailable)'
                                        : '${activeProduct.price.toStringAsFixed(2)} € / unité',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: activeProduct.trackStock &&
                                              effectiveQty >= maxAvailable &&
                                              maxAvailable > 0
                                          ? Colors.orange.shade800
                                          : context.textMuted,
                                      fontWeight: activeProduct.trackStock &&
                                              effectiveQty >= maxAvailable &&
                                              maxAvailable > 0
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _buildQuantityStepper(
                              effectiveQty,
                              maxAvailable,
                              primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Total',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    color: context.textMuted,
                                  ),
                                ),
                                Text(
                                  '${total.toStringAsFixed(2)} €',
                                  style: GoogleFonts.poppins(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: primary,
                                    height: 1.1,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: _isProcessing
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : ElevatedButton(
                                      onPressed: canProcess
                                          ? () => _processSale(
                                                navigator,
                                                activeProduct,
                                                effectiveQty,
                                              )
                                          : null,
                                      style: ElevatedButton.styleFrom(
                                        minimumSize:
                                            const Size(double.infinity, 48),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                      ),
                                      child: Text(
                                        _selectedStudent == null
                                            ? 'CHOISIR UN CLIENT'
                                            : 'CONFIRMER',
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _buildExpressSalesSection(Product? activeProduct) {
    final isExpressSelected =
        _expressProducts.any((p) => p.name == activeProduct?.name);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        dense: true,
        initiallyExpanded: isExpressSelected,
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: const EdgeInsets.only(bottom: 4),
        leading: Icon(Icons.bolt, color: Colors.grey.shade500, size: 16),
        title: Text(
          'Vente express (rush uniquement)',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _expressProducts.map((p) {
                final isSelected = activeProduct?.name == p.name;
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(
                    '${p.name.replaceAll(' (Express)', '')} · ${p.price.toStringAsFixed(2)} €',
                    style: const TextStyle(fontSize: 11),
                  ),
                  selected: isSelected,
                  onSelected: (_) => setState(() {
                    _selectedProduct = p;
                    _quantity = 1;
                  }),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReserveExpander(List<Product> reserveProducts) {
    final isDark = context.isDark;
    final amberFg = isDark ? Colors.amber.shade300 : Colors.amber.shade900;

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Material(
        color: isDark
            ? Colors.amber.withValues(alpha: 0.12)
            : Colors.amber.shade50,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isDark
                ? Colors.amber.withValues(alpha: 0.35)
                : Colors.amber.shade200,
          ),
        ),
        child: ExpansionTile(
          dense: true,
          leading: Icon(Icons.inventory_2, color: amberFg, size: 20),
          title: Text(
            'En réserve (${reserveProducts.length})',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: amberFg,
            ),
          ),
          subtitle: Text(
            'Bureau vide : passer au stock pour vendre',
            style: TextStyle(fontSize: 11, color: amberFg),
          ),
          children: reserveProducts.map((p) {
            final boxSize = p.standardBoxSize.clamp(1, p.stockReserve);
            return ListTile(
              dense: true,
              title: Text(
                p.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              subtitle: Text(
                '${p.stockReserve} en réserve · ${p.price.toStringAsFixed(2)} €',
                style: const TextStyle(fontSize: 11),
              ),
              trailing: TextButton.icon(
                onPressed: () => _quickTransfer(p, boxSize),
                icon: const Icon(Icons.move_to_inbox, size: 16),
                label: Text('+$boxSize au stock'),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildStockBadge(Product p) {
    if (!p.trackStock) return const SizedBox.shrink();
    final isDark = context.isDark;
    final isLow = p.isLowStock;

    final badgeBg = isLow
        ? (isDark
            ? Colors.orange.withValues(alpha: 0.2)
            : Colors.orange.shade100)
        : (isDark ? Colors.blue.withValues(alpha: 0.2) : Colors.blue.shade50);
    final badgeFg = isLow
        ? (isDark ? Colors.orange.shade300 : Colors.orange.shade900)
        : (isDark ? Colors.blue.shade200 : Colors.blue.shade900);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '${p.stockBureau} dispo',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: badgeFg,
        ),
      ),
    );
  }

  Future<void> _quickTransfer(Product p, int boxSize) async {
    try {
      await context
          .read<FirebaseService>()
          .transferStock(productId: p.id, quantity: boxSize);
      if (!mounted) return;
      showCustomSnackBar(
        context,
        message: '${p.name} : +$boxSize passé(s) au stock du bureau.',
        backgroundColor: Colors.green,
        icon: Icons.check_circle,
      );
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(
          context,
          message: 'Erreur transfert : $e',
          backgroundColor: Colors.red,
        );
      }
    }
  }

  void _showPromptTransferDialog(BuildContext context, Product p) {
    final boxSize = p.standardBoxSize.clamp(1, p.stockReserve);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Row(
          children: [
            Icon(Icons.move_to_inbox, color: Colors.amber.shade800, size: 28),
            const SizedBox(width: 12),
            const Expanded(child: Text('Bureau vide')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Il n\'y a plus de ${p.name} au bureau, mais il en reste ${p.stockReserve} en réserve.',
              style: GoogleFonts.poppins(fontSize: 14),
            ),
            const SizedBox(height: 12),
            Text(
              'Transférer une boîte (+$boxSize) au bureau maintenant pour débloquer la vente ?',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final service = context.read<FirebaseService>();
                await service.transferStock(productId: p.id, quantity: boxSize);

                if (!ctx.mounted) return;
                Navigator.pop(ctx);

                if (mounted) {
                  setState(() {
                    _selectedProduct = p.copyWith(
                      stockBureau: p.stockBureau + boxSize,
                      stockReserve: p.stockReserve - boxSize,
                    );
                    _quantity = 1;
                  });
                  showCustomSnackBar(
                    context,
                    message: 'Boîte de $boxSize dosette(s) transférée au bureau.',
                    backgroundColor: Colors.green,
                    icon: Icons.check_circle,
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  showCustomSnackBar(
                    context,
                    message: 'Erreur transfert : $e',
                    backgroundColor: Colors.red,
                  );
                }
              }
            },
            child: Text('Transférer +$boxSize et vendre'),
          ),
        ],
      ),
    );
  }

  Future<void> _processSale(
    NavigatorState navigator,
    Product product,
    int quantity,
  ) async {
    if (_selectedStudent == null) return;

    final firebaseService = context.read<FirebaseService>();
    final isConnected = await firebaseService.isConnected();

    if (!mounted) return;
    if (!isConnected) {
      showCustomSnackBar(
        context,
        message: 'Aucune connexion Internet. Transaction impossible.',
        backgroundColor: Colors.orange,
        icon: Icons.wifi_off,
      );
      return;
    }

    setState(() => _isProcessing = true);
    final totalPrice = product.price * quantity;

    if (_paymentMethod == 'Crédit' && _selectedStudent!.balance < totalPrice) {
      setState(() => _isProcessing = false);
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 30),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Solde insuffisant', overflow: TextOverflow.visible),
              ),
            ],
          ),
          content: Text(
            'Le solde de ${_selectedStudent!.fullName} va devenir négatif (${(_selectedStudent!.balance - totalPrice).toStringAsFixed(2)} €).\nVoulez-vous quand même valider cette vente ?',
            style: GoogleFonts.poppins(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
              child: const Text('Valider'),
            ),
          ],
        ),
      );

      if (confirm != true) return;
      if (!mounted) return;
      setState(() => _isProcessing = true);
    }

    try {
      if (!mounted) return;
      final user = Provider.of<AppUser?>(context, listen: false);

      String finalPaymentMethod = _paymentMethod;
      if (_paymentMethod == 'Autre') {
        final reason = _otherPaymentController.text.trim();
        finalPaymentMethod = 'Autre${reason.isNotEmpty ? " ($reason)" : ""}';
      }

      final transaction = CafeTransaction(
        id: '',
        studentId: _selectedStudent!.id,
        studentName: _selectedStudent!.fullName,
        responsibleId: user?.id ?? 'unknown',
        responsibleName: user?.displayName ?? user?.email ?? 'Anonyme',
        amount: quantity.toDouble(),
        price: totalPrice,
        type: TransactionType.purchase,
        paymentMethod: finalPaymentMethod,
        productId: product.id.isNotEmpty ? product.id : null,
        productName: product.name,
        timestamp: DateTime.now(),
      );

      await firebaseService.addTransaction(transaction);

      if (!mounted) return;

      final shouldStay = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 30),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Vente Validée', overflow: TextOverflow.visible),
              ),
            ],
          ),
          content: Text(
            'La vente de ${product.name} (x$quantity) pour ${_selectedStudent!.fullName} a été enregistrée avec succès.',
            style: GoogleFonts.poppins(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Retour à l\'accueil'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Nouvelle Vente'),
            ),
          ],
        ),
      );

      if (!mounted) return;

      setState(() {
        _selectedProduct = null;
        _selectedStudent = null;
        _quantity = 1;
      });

      if (shouldStay != true) {
        if (navigator.canPop()) {
          navigator.pop();
        } else {
          context.read<TabProvider>().setTab(0);
        }
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(
          context,
          message: 'Erreur : $e',
          backgroundColor: Colors.red,
          icon: Icons.error_outline,
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }
}
