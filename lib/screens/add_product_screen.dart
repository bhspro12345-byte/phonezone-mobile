import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/app_models.dart';
import '../services/api_service.dart';
import '../widgets/barcode_scanner_modal.dart';

class AddProductScreen extends StatefulWidget {
  final ProductItem? product;
  const AddProductScreen({super.key, this.product});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final ApiService _apiService = ApiService();
  final ImagePicker _picker = ImagePicker();
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _referenceController = TextEditingController();
  final _purchaseController = TextEditingController();
  final _sellingController = TextEditingController();
  final _minSellingController = TextEditingController();
  final _stockController = TextEditingController();
  final _minStockController = TextEditingController(text: '5');
  final _tvaController = TextEditingController(text: '0');
  final _baseUnitLabelController = TextEditingController();

  String _unit = 'PIECE';
  final List<ProductPackagingItem> _packagings = [];

  List<CategoryItem> _categories = const [];
  int? _categoryId;
  bool _loadingCategories = true;
  bool _submitting = false;
  bool _deleting = false;
  String? _error;
  String? _photoPath;
  File? _pendingPhoto;

  bool get _isEdit => widget.product != null;

  double get _purchasePriceVal => _parseNumber(_purchaseController.text) ?? 0.0;
  double get _sellingPriceVal => _parseNumber(_sellingController.text) ?? 0.0;
  double get _tvaRateVal => _parseNumber(_tvaController.text) ?? 0.0;
  double get _tvaAmountVal => _sellingPriceVal * (_tvaRateVal / 100);
  double get _sellingTtcVal => _sellingPriceVal * (1 + (_tvaRateVal / 100));
  double get _profitVal => _sellingPriceVal - _purchasePriceVal;
  double get _marginVal => _sellingPriceVal > 0 ? (_profitVal / _sellingPriceVal) * 100 : 0.0;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _purchaseController.addListener(_onPriceChanged);
    _sellingController.addListener(_onPriceChanged);
    _tvaController.addListener(_onPriceChanged);

    final p = widget.product;
    if (p != null) {
      _nameController.text = p.name;
      _barcodeController.text = p.barcode ?? '';
      _referenceController.text = p.reference ?? '';
      _purchaseController.text = _fmt(p.purchasePrice);
      _sellingController.text = _fmt(p.sellingPrice);
      _minSellingController.text = _fmt(p.minSellingPrice);
      _stockController.text = _fmt(p.stockQuantity);
      _minStockController.text = _fmt(p.minStockAlert);
      _tvaController.text = _fmt(p.tvaRate);
      _categoryId = p.categoryId;
      _unit = p.unit;
      _baseUnitLabelController.text = p.baseUnitLabel ?? '';
      _packagings.addAll(p.packagings);
      _photoPath = p.imagePath;
    }
  }

  void _onPriceChanged() {
    if (mounted) setState(() {});
  }

  String _fmt(double v) {
    final s = v.toStringAsFixed(3);
    return s.endsWith('.000') ? v.toStringAsFixed(0) : s;
  }

  @override
  void dispose() {
    _purchaseController.removeListener(_onPriceChanged);
    _sellingController.removeListener(_onPriceChanged);
    _tvaController.removeListener(_onPriceChanged);

    _nameController.dispose();
    _barcodeController.dispose();
    _referenceController.dispose();
    _purchaseController.dispose();
    _sellingController.dispose();
    _minSellingController.dispose();
    _stockController.dispose();
    _minStockController.dispose();
    _tvaController.dispose();
    _baseUnitLabelController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final categories = await _apiService.fetchCategories();
    if (mounted) {
      setState(() {
        _categories = categories;
        _loadingCategories = false;
      });
    }
  }

  double? _parseNumber(String text) {
    final clean = text.trim().replaceAll(',', '.');
    if (clean.isEmpty) return null;
    return double.tryParse(clean);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: source,
        imageQuality: 92,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (photo != null && mounted) {
        setState(() {
          _pendingPhoto = File(photo.path);
          _photoPath = null;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'accéder à la caméra')),
        );
      }
    }
  }

  Future<String?> _uploadPendingPhoto() async {
    if (_pendingPhoto == null) return _photoPath;
    final path = await _apiService.uploadProductPhoto(_pendingPhoto!);
    if (path == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Échec de l\'envoi de la photo au PC')),
      );
    }
    return path;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final purchasePrice = _parseNumber(_purchaseController.text) ?? 0.0;
    final sellingPrice = _parseNumber(_sellingController.text) ?? 0.0;
    final minSellingPrice = _parseNumber(_minSellingController.text) ?? 0.0;

    if (purchasePrice > 0) {
      if (sellingPrice < purchasePrice) {
        setState(() => _error = 'Vente à perte interdite : le prix de vente ne peut pas être inférieur au prix d\'achat (${purchasePrice.toStringAsFixed(3)} DT).');
        return;
      }
      if (minSellingPrice > 0 && minSellingPrice < purchasePrice) {
        setState(() => _error = 'Vente à perte interdite : le prix minimum ne peut pas être inférieur au prix d\'achat (${purchasePrice.toStringAsFixed(3)} DT).');
        return;
      }
    }

    if (_submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final photoPath = await _uploadPendingPhoto();
    final name = _nameController.text.trim();
    final barcode = _barcodeController.text.trim();
    final reference = _referenceController.text.trim();

    Map<String, dynamic> result;
    if (_isEdit) {
      result = await _apiService.updateProduct(
        widget.product!.id,
        name: name,
        barcode: barcode,
        reference: reference,
        categoryId: _categoryId,
        purchasePrice: _parseNumber(_purchaseController.text),
        sellingPrice: _parseNumber(_sellingController.text),
        minSellingPrice: _parseNumber(_minSellingController.text),
        minStockAlert: _parseNumber(_minStockController.text),
        tvaRate: _parseNumber(_tvaController.text),
        unit: _unit,
        baseUnitLabel: _baseUnitLabelController.text.trim(),
        packagings: _packagings,
        imagePath: photoPath,
      );
    } else {
      result = await _apiService.addProduct(
        name: name,
        barcode: barcode,
        reference: reference,
        categoryId: _categoryId,
        purchasePrice: _parseNumber(_purchaseController.text) ?? 0,
        sellingPrice: _parseNumber(_sellingController.text) ?? 0,
        minSellingPrice: _parseNumber(_minSellingController.text) ?? 0,
        stockQuantity: _parseNumber(_stockController.text) ?? 0,
        minStockAlert: _parseNumber(_minStockController.text) ?? 0,
        tvaRate: _parseNumber(_tvaController.text) ?? 0,
        unit: _unit,
        baseUnitLabel: _baseUnitLabelController.text.trim(),
        packagings: _packagings,
        imagePath: photoPath,
      );
    }

    if (!mounted) return;
    setState(() => _submitting = false);

    if (result['success'] == true) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _error = result['error']?.toString() ?? 'Erreur lors de l\'enregistrement');
  }

  Future<void> _openPackagingDialog({int? editIndex, ProductPackagingItem? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final factorCtrl = TextEditingController(
      text: existing != null ? existing.conversionFactor.toString() : '',
    );
    final priceCtrl = TextEditingController(
      text: existing != null ? existing.sellingPrice.toStringAsFixed(3) : '',
    );
    final barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
    final dlgKey = GlobalKey<FormState>();

    final saved = await showDialog<ProductPackagingItem>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text(
          existing == null ? 'Ajouter un mode de vente' : 'Modifier mode de vente',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
        ),
        content: Form(
          key: dlgKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: _dialogDecoration('Nom (ex: Paquet, EN KG) *'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Nom requis' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: factorCtrl,
                  style: const TextStyle(color: Colors.white),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _dialogDecoration('Facteur conversion (ex: 20 ou 0.8) *'),
                  validator: (v) {
                    final d = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                    return (d == null || d <= 0) ? 'Facteur > 0 requis' : null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: priceCtrl,
                  style: const TextStyle(color: Colors.white),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _dialogDecoration('Prix vente HT (DT) *'),
                  validator: (v) {
                    final d = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                    return (d == null || d < 0) ? 'Prix invalide' : null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: barcodeCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: _dialogDecoration('Code-barres (optionnel)'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Annuler', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4F46E5)),
            onPressed: () {
              if (!dlgKey.currentState!.validate()) return;
              final factor = double.parse(factorCtrl.text.trim().replaceAll(',', '.'));
              final price = double.parse(priceCtrl.text.trim().replaceAll(',', '.'));
              Navigator.of(ctx).pop(ProductPackagingItem(
                id: existing?.id,
                name: nameCtrl.text.trim(),
                conversionFactor: factor,
                sellingPrice: price,
                barcode: barcodeCtrl.text.trim().isEmpty ? null : barcodeCtrl.text.trim(),
              ));
            },
            child: const Text('Enregistrer', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (saved != null && mounted) {
      setState(() {
        if (editIndex != null) {
          _packagings[editIndex] = saved;
        } else {
          _packagings.add(saved);
        }
      });
    }
  }

  Future<void> _adjustStock() async {
    final newStockController = TextEditingController(text: _stockController.text);
    final reasonController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final newStock = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text(
          'Ajuster le stock',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: newStockController,
                style: const TextStyle(color: Colors.white),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (v) => (double.tryParse((v ?? '').trim().replaceAll(',', '.')) == null)
                    ? 'Stock invalide'
                    : null,
                decoration: _dialogDecoration('Nouveau stock *'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: reasonController,
                style: const TextStyle(color: Colors.white),
                decoration: _dialogDecoration('Motif (ex: inventaire)'),
                textInputAction: TextInputAction.done,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Annuler', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4F46E5)),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(double.parse(newStockController.text.trim().replaceAll(',', '.')));
              }
            },
            child: const Text('Valider', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (newStock == null || !mounted) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final result = await _apiService.adjustStock(
      widget.product!.id,
      newStock,
      reasonController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (result['success'] == true) {
      _stockController.text = newStock.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Stock corrigé ✅'),
          backgroundColor: Color(0xFF065F46),
        ),
      );
    } else {
      setState(() => _error = result['error']?.toString() ?? 'Erreur lors du stock');
    }
  }

  InputDecoration _dialogDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
      filled: true,
      fillColor: const Color(0xFF0F172A),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
    );
  }

  Future<void> _deleteProduct() async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text(
          'Supprimer ce produit ?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
        ),
        content: const Text(
          'Le produit sera retiré du catalogue (désactivé). Les ventes passées ne sont pas affectées.',
          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler', style: TextStyle(color: Color(0xFF94A3B8))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFBE123C)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _deleting = true;
      _error = null;
    });
    final result = await _apiService.deleteProduct(widget.product!.id);
    if (!mounted) return;
    setState(() => _deleting = false);
    if (result['success'] == true) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _error = result['error']?.toString() ?? 'Impossible de supprimer');
  }

  @override
  Widget build(BuildContext context) {
    final canWrite = _apiService.currentUser?.isAdmin == true;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        elevation: 0,
        title: Text(
          _isEdit ? 'Modifier le Produit' : 'Nouveau Produit',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('Nom du produit *'),
                    _field(
                      controller: _nameController,
                      hint: 'Ex: Chargeur Samsung 25W',
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Le nom est obligatoire' : null,
                    ),
                    const SizedBox(height: 16),
                    _label('Code-barres'),
                    _field(
                      controller: _barcodeController,
                      hint: 'Ex: 6094912907619',
                      textInputAction: TextInputAction.next,
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.qr_code_scanner, color: Color(0xFF818CF8)),
                        tooltip: 'Scanner le code-barres',
                        onPressed: () async {
                          final scanned = await BarcodeScannerModal.scan(context, title: 'Scanner code-barres');
                          if (scanned != null && scanned.isNotEmpty && mounted) {
                            setState(() {
                              _barcodeController.text = scanned;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    _label('Référence'),
                    _field(
                      controller: _referenceController,
                      hint: 'Ex: ACC-CHG-25W',
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 16),
                    _label('Catégorie'),
                    _categoryDropdown(),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Prix achat (DT)'),
                              _field(
                                controller: _purchaseController,
                                hint: '0.000',
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Prix vente HT *'),
                              _field(
                                controller: _sellingController,
                                hint: 'Ex: 39.000',
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                validator: (v) {
                                  final clean = (v ?? '').trim().replaceAll(',', '.');
                                  final val = double.tryParse(clean);
                                  if (clean.isEmpty || val == null || val < 0) return 'Prix invalide';
                                  if (_purchasePriceVal > 0 && val < _purchasePriceVal) {
                                    return 'Vente à perte interdite (min ${_purchasePriceVal.toStringAsFixed(3)} DT)';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Taux TVA (%)'),
                              _field(
                                controller: _tvaController,
                                hint: '0',
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Raccourcis TVA'),
                              Row(
                                children: [0, 7, 19].map((rate) {
                                  final isSelected = _tvaRateVal == rate.toDouble();
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: InkWell(
                                      onTap: () => setState(() => _tvaController.text = rate.toString()),
                                      borderRadius: BorderRadius.circular(8),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 150),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: isSelected ? const Color(0xFF4F46E5) : const Color(0xFF0F172A),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: isSelected ? const Color(0xFF6366F1) : const Color(0xFF334155),
                                          ),
                                        ),
                                        child: Text(
                                          '$rate%',
                                          style: TextStyle(
                                            color: isSelected ? Colors.white : const Color(0xFF94A3B8),
                                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // ─── Realtime Tax & Margin Live Summary Card ───────────────
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF1E1B4B).withValues(alpha: 0.8),
                            const Color(0xFF0F172A),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF4338CA)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.calculate_outlined, color: Color(0xFF818CF8), size: 18),
                              const SizedBox(width: 8),
                              const Text(
                                'Calculs Automatiques (HT / TTC & Marge)',
                                style: TextStyle(
                                  color: Color(0xFFC7D2FE),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _calcStat('Vente HT', '${_sellingPriceVal.toStringAsFixed(3)} DT'),
                              _calcStat('TVA (${_tvaRateVal.toStringAsFixed(0)}%)', '${_tvaAmountVal.toStringAsFixed(3)} DT'),
                              _calcStat('Vente TTC', '${_sellingTtcVal.toStringAsFixed(3)} DT', isHighlight: true),
                            ],
                          ),
                          const Divider(color: Color(0xFF312E81), height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _calcStat('Achat HT', '${_purchasePriceVal.toStringAsFixed(3)} DT'),
                              _calcStat('Profit HT', '${_profitVal.toStringAsFixed(3)} DT', color: _profitVal >= 0 ? const Color(0xFF34D399) : const Color(0xFFF87171)),
                              _calcStat('Marge Brute', '${_marginVal.toStringAsFixed(1)} %', color: _marginVal >= 0 ? const Color(0xFF34D399) : const Color(0xFFF87171)),
                            ],
                          ),
                          if (_purchasePriceVal > 0 && _profitVal < 0) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFEF4444)),
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444), size: 18),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Vente à perte interdite ! Le prix de vente est inférieur au prix d\'achat.',
                                      style: TextStyle(color: Color(0xFFFCA5A5), fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Prix min. vente (DT)'),
                              _field(
                                controller: _minSellingController,
                                hint: '0.000',
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                validator: (v) {
                                  final clean = (v ?? '').trim().replaceAll(',', '.');
                                  if (clean.isEmpty) return null;
                                  final val = double.tryParse(clean);
                                  if (val == null || val < 0) return 'Prix min invalide';
                                  if (_purchasePriceVal > 0 && val > 0 && val < _purchasePriceVal) {
                                    return 'Prix min < achat (${_purchasePriceVal.toStringAsFixed(3)} DT)';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Seuil alerte stock'),
                              _field(
                                controller: _minStockController,
                                hint: '5',
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (!_isEdit) ...[
                      const SizedBox(height: 16),
                      _label('Stock initial *'),
                      _field(
                        controller: _stockController,
                        hint: 'Ex: 10',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        validator: (v) =>
                            (v == null || (double.tryParse(v.trim().replaceAll(',', '.')) ?? -1) < 0)
                                ? 'Stock invalide'
                                : null,
                      ),
                    ],
                    if (_isEdit) ...[
                      const SizedBox(height: 16),
                      _label('Stock actuel'),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.inventory_2, color: Color(0xFF818CF8), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${_stockController.text} unités',
                                style: const TextStyle(color: Colors.white, fontSize: 14),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _submitting ? null : _adjustStock,
                              icon: const Icon(Icons.edit_note, size: 16),
                              label: const Text('Ajuster'),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF818CF8),
                                padding: EdgeInsets.zero,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    // ─── Unité de base & Conditionnements ───────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Unité de base *'),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: ['PIECE', 'KG', 'LITRE', 'METRE'].contains(_unit) ? _unit : 'PIECE',
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF1E293B),
                                    style: const TextStyle(color: Colors.white, fontSize: 14),
                                    items: const [
                                      DropdownMenuItem(value: 'PIECE', child: Text('Pièce (pcs)')),
                                      DropdownMenuItem(value: 'KG', child: Text('Kilogramme (kg)')),
                                      DropdownMenuItem(value: 'LITRE', child: Text('Litre (L)')),
                                      DropdownMenuItem(value: 'METRE', child: Text('Mètre (m)')),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) setState(() => _unit = v);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label('Libellé unité (opt.)'),
                              _field(
                                controller: _baseUnitLabelController,
                                hint: 'Ex: cigarette, canette',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _label('Autres modes de vente'),
                        TextButton.icon(
                          onPressed: () => _openPackagingDialog(),
                          icon: const Icon(Icons.add_circle_outline, size: 18),
                          label: const Text('Ajouter'),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF818CF8),
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                    if (_packagings.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'Aucun conditionnement (vente en unité de base uniquement).',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                        ),
                      )
                    else
                      ..._packagings.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final pp = entry.value;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF334155)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      pp.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      '× ${pp.conversionFactor} · ${pp.sellingPrice.toStringAsFixed(3)} DT${pp.barcode != null && pp.barcode!.isNotEmpty ? ' · ${pp.barcode}' : ''}',
                                      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit, color: Color(0xFF818CF8), size: 18),
                                onPressed: () => _openPackagingDialog(editIndex: idx, existing: pp),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Color(0xFFF87171), size: 18),
                                onPressed: () => setState(() => _packagings.removeAt(idx)),
                              ),
                            ],
                          ),
                        );
                      }),
                    const SizedBox(height: 16),
                    _label('Photo du produit'),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          if (_pendingPhoto != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(
                                _pendingPhoto!,
                                width: 52,
                                height: 52,
                                fit: BoxFit.cover,
                              ),
                            )
                          else if (_photoPath != null && _photoPath!.isNotEmpty)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                _apiService.getImageUrl(_photoPath) ?? _photoPath!,
                                width: 52,
                                height: 52,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 52,
                                  height: 52,
                                  color: const Color(0xFF1E293B),
                                  child: const Icon(Icons.image, color: Color(0xFF818CF8)),
                                ),
                              ),
                            )
                          else
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E293B),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFF334155)),
                              ),
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                                color: Color(0xFF475569),
                                size: 20,
                              ),
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _pendingPhoto != null
                                  ? 'Photo prête à être envoyée'
                                  : (_photoPath != null
                                      ? 'Photo enregistrée'
                                      : 'Aucune photo attachée'),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Prendre une photo',
                            onPressed: _submitting ? null : () => _pickPhoto(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt, color: Color(0xFF818CF8)),
                          ),
                          IconButton(
                            tooltip: 'Galerie',
                            onPressed: _submitting ? null : () => _pickPhoto(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library, color: Color(0xFF818CF8)),
                          ),
                          if (_photoPath != null || _pendingPhoto != null)
                            IconButton(
                              tooltip: 'Retirer la photo',
                              onPressed: _submitting
                                  ? null
                                  : () => setState(() {
                                        _photoPath = null;
                                        _pendingPhoto = null;
                                      }),
                              icon: const Icon(Icons.close, color: Color(0xFFF43F5E), size: 18),
                            ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4C1D24),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFBE123C)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Color(0xFFF43F5E), size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _error!,
                                style: const TextStyle(color: Color(0xFFFFE4E6), fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (canWrite)
                      SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF4F46E5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: (_submitting || _deleting) ? null : _submit,
                          icon: _submitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Icon(Icons.check, color: Colors.white),
                          label: Text(
                            _submitting ? 'Enregistrement...' : (_isEdit ? 'Enregistrer les Modifications' : 'Enregistrer le Produit'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    if (_isEdit && canWrite) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFF87171),
                            side: const BorderSide(color: const Color(0xFF7F1D1D)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _deleting ? null : _deleteProduct,
                          icon: _deleting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Color(0xFFF87171), strokeWidth: 2),
                                )
                              : const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Supprimer le Produit'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Les prix sont en DT. Le produit sera enregistré directement dans BlueLedger.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF94A3B8),
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    Widget? suffixIcon,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
        filled: true,
        fillColor: const Color(0xFF0F172A),
        suffixIcon: suffixIcon,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF4F46E5), width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFBE123C)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFBE123C), width: 2),
        ),
        errorStyle: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 11),
      ),
    );
  }

  Widget _categoryDropdown() {
    if (_loadingCategories) {
      return Container(
        padding: const EdgeInsets.all(14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(color: Color(0xFF6366F1), strokeWidth: 2),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonFormField<int>(
        initialValue: _categoryId,
        isExpanded: true,
        dropdownColor: const Color(0xFF1E293B),
        style: const TextStyle(color: Colors.white, fontSize: 14),
        iconEnabledColor: const Color(0xFF818CF8),
        decoration: InputDecoration(
          hintText: _categories.isEmpty ? 'Aucune catégorie' : 'Choisir une catégorie (optionnel)',
          hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
        ),
        items: _categories
            .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)))
            .toList(),
        onChanged: _categories.isEmpty
            ? null
            : (v) => setState(() => _categoryId = v),
      ),
    );
  }

  Widget _calcStat(String label, String value, {Color? color, bool isHighlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isHighlight ? const Color(0xFFA5B4FC) : const Color(0xFF94A3B8),
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color ?? (isHighlight ? const Color(0xFF34D399) : Colors.white),
            fontSize: isHighlight ? 13 : 12,
            fontWeight: isHighlight ? FontWeight.w900 : FontWeight.bold,
          ),
        ),
      ],
    );
  }
}


