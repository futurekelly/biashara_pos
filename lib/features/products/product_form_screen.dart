import 'dart:io';
import 'dart:math';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:drift/drift.dart' as drift;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/app_database.dart';
import '../../core/providers/providers.dart';
import '../../core/widgets/common_widgets.dart';
import '../../l10n/app_localizations.dart';

/// Add / edit a product or a service. Price is whole TSh.
///
/// - Products: stock, low-stock alert, photo, barcode.
/// - Services: no stock, no photo, no barcode — a duration instead.
/// Fields adapt to the type; the form never asks for what the type does
/// not need. Categories come from the managed list (Products → Categories)
/// plus a free-text custom name.
class ProductFormScreen extends ConsumerStatefulWidget {
  final int? productId;

  const ProductFormScreen({this.productId, super.key});

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _cost = TextEditingController();
  final _stock = TextEditingController();
  final _lowStock = TextEditingController();
  final _category = TextEditingController();
  final _barcode = TextEditingController();
  final _duration = TextEditingController();
  bool _isService = false;
  int? _categoryId;
  String? _imagePath;
  Product? _loaded;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // Rebuild the barcode preview as the value is typed or scanned in.
    _barcode.addListener(() {
      if (mounted) setState(() {});
    });
    _load();
  }

  Future<void> _load() async {
    final id = widget.productId;
    if (id == null) {
      setState(() {
        _stock.text = '0';
        _lowStock.text = '5';
        _category.text = 'General';
        _loading = false;
      });
      return;
    }
    final product = await ref.read(productRepositoryProvider).getById(id);
    if (product != null && mounted) {
      setState(() {
        _loaded = product;
        _name.text = product.name;
        _price.text = (product.priceMinor ~/ 100).toString();
        _cost.text = product.costPriceMinor == null
            ? ''
            : (product.costPriceMinor! ~/ 100).toString();
        _stock.text = product.stock.toString();
        _lowStock.text = product.lowStockThreshold.toString();
        _category.text = product.category;
        _categoryId = product.categoryId;
        _barcode.text = product.barcode ?? '';
        _duration.text = product.duration ?? '';
        _isService = product.isService;
        _imagePath = product.imagePath;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _cost.dispose();
    _stock.dispose();
    _lowStock.dispose();
    _category.dispose();
    _barcode.dispose();
    _duration.dispose();
    super.dispose();
  }

  /// Generates a unique Code 128 value: 'BC' + milliseconds + 4 random
  /// digits. Checked against the local database for collisions.
  Future<void> _generateBarcode() async {
    final existing =
        await ref.read(productRepositoryProvider).getProducts();
    final taken = existing.map((p) => p.barcode).toSet();
    final rand = Random();
    String code;
    do {
      code =
          'BC${DateTime.now().millisecondsSinceEpoch}${rand.nextInt(10000).toString().padLeft(4, '0')}';
    } while (taken.contains(code));
    setState(() => _barcode.text = code);
  }

  Future<void> _scanBarcode() async {
    final code = await context.push<String>('/scan');
    if (code != null && code.isNotEmpty && mounted) {
      setState(() => _barcode.text = code);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() => _imagePath = picked.path);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.imagePickerError)),
        );
      }
    }
  }

  Future<void> _chooseImageSource() async {
    final l10n = AppLocalizations.of(context)!;
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.productPhoto),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(ImageSource.camera),
            child: Text(l10n.takePhoto),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(ImageSource.gallery),
            child: Text(l10n.chooseGallery),
          ),
        ],
      ),
    );
    if (source != null) await _pickImage(source);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context)!;
    final categoryName =
        _category.text.trim().isEmpty ? 'General' : _category.text.trim();
    final data = ProductsCompanion(
      name: drift.Value(_name.text.trim()),
      priceMinor: drift.Value((int.tryParse(_price.text) ?? 0) * 100),
      costPriceMinor: drift.Value(
        _cost.text.trim().isEmpty
            ? null
            : (int.tryParse(_cost.text) ?? 0) * 100,
      ),
      stock: drift.Value(_isService ? 0 : (int.tryParse(_stock.text) ?? 0)),
      lowStockThreshold:
          drift.Value(int.tryParse(_lowStock.text) ?? 5),
      category: drift.Value(categoryName),
      categoryId: drift.Value(_categoryId),
      isService: drift.Value(_isService),
      duration: drift.Value(
        _isService && _duration.text.trim().isNotEmpty
            ? _duration.text.trim()
            : null,
      ),
      imagePath: drift.Value(_isService ? null : _imagePath),
      barcode: drift.Value(
        _isService || _barcode.text.trim().isEmpty
            ? null
            : _barcode.text.trim(),
      ),
    );
    if (_loaded == null) {
      await ref.read(productRepositoryProvider).insertProduct(
            ProductsCompanion.insert(
              name: data.name.value,
              priceMinor: data.priceMinor.value,
              costPriceMinor: data.costPriceMinor,
              stock: data.stock,
              lowStockThreshold: data.lowStockThreshold,
              category: data.category,
              categoryId: data.categoryId,
              isService: data.isService,
              duration: data.duration,
              imagePath: data.imagePath,
              barcode: data.barcode,
            ),
          );
    } else {
      await ref
          .read(productRepositoryProvider)
          .updateProduct(_loaded!.id, data);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.productSaved)),
      );
      context.pop();
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteProduct),
        content: Text(l10n.deleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirm == true && _loaded != null) {
      final deleted =
          await ref.read(productRepositoryProvider).deleteProduct(_loaded!.id);
      if (!mounted) return;
      if (!deleted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.fastDeleteBlocked)),
        );
        return;
      }
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final categories = ref.watch(categoriesProvider);
    // Halmashauri Fast Mode: a bidhaa is name + price. Stock, cost price
    // and low-stock alert are shop concepts and are hidden; the columns
    // keep their defaults so nothing downstream changes.
    final isHal = ref.watch(halmashauriModeProvider);
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.addProduct)),
        body: const LoadingState(),
      );
    }
    final kind = _isService ? 'service' : 'product';
    final categoryList = categories.maybeWhen(
      data: (list) => list
          .where((c) => c.kind == kind || c.kind == 'both')
          .toList(),
      orElse: () => <Category>[],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_loaded == null ? l10n.addProduct : l10n.edit),
        actions: [
          if (_loaded != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
              tooltip: l10n.deleteProduct,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            SwitchListTile(
              title: Text(l10n.isService),
              subtitle:
                  Text(_isService ? l10n.serviceNoStock : l10n.productLabel),
              value: _isService,
              onChanged: (v) => setState(() => _isService = v),
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.productName),
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  v == null || v.trim().isEmpty ? l10n.required : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _price,
              decoration: InputDecoration(labelText: l10n.price),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) =>
                  v == null || v.trim().isEmpty ? l10n.required : null,
            ),
            const SizedBox(height: 12),
            if (!_isService && !isHal)
              TextFormField(
                controller: _cost,
                decoration: InputDecoration(labelText: l10n.costPrice),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            if (_isService) ...[
              TextFormField(
                controller: _duration,
                decoration: InputDecoration(
                  labelText: l10n.durationLabel,
                  hintText: l10n.durationHint,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!_isService && !isHal) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _stock,
                      decoration: InputDecoration(labelText: l10n.stock),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _lowStock,
                      decoration: InputDecoration(labelText: l10n.lowStockAt),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly
                      ],
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              initialValue: _categoryId != null &&
                      categoryList.any((c) => c.id == _categoryId)
                  ? _categoryId
                  : null,
              decoration: InputDecoration(labelText: l10n.category),
              items: [
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(l10n.noCategory),
                ),
                for (final c in categoryList)
                  DropdownMenuItem<int?>(
                    value: c.id,
                    child: Text(c.name),
                  ),
              ],
              onChanged: (id) {
                setState(() {
                  _categoryId = id;
                  if (id != null) {
                    _category.text = categoryList
                        .firstWhere((c) => c.id == id)
                        .name;
                  }
                });
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _category,
              decoration: InputDecoration(
                labelText: l10n.category,
                helperText: l10n.noCategoriesHint,
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                // A typed name that does not match a managed category is a
                // custom category — unlink the managed id.
                if (_categoryId != null) {
                  final linked = categoryList
                      .where((c) => c.id == _categoryId)
                      .firstOrNull;
                  if (linked == null || linked.name != _category.text.trim()) {
                    setState(() => _categoryId = null);
                  }
                }
              },
            ),
            TextButton.icon(
              onPressed: () => context.push('/categories'),
              icon: const Icon(Icons.category_outlined, size: 18),
              label: Text(l10n.manageCategories),
            ),
            if (!_isService) ...[
              const SizedBox(height: 12),
              Text(
                l10n.barcodeLabel,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _barcode,
                      decoration: InputDecoration(
                        labelText: l10n.barcodeHint,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _generateBarcode,
                    child: Text(l10n.generateBarcode),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: _scanBarcode,
                    icon: const Icon(Icons.qr_code_scanner),
                    tooltip: l10n.scanBarcode,
                  ),
                ],
              ),
              if (_barcode.text.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Center(
                  // Explicit style: see receipt_detail_screen.dart — the
                  // barcode painter needs a non-null fontSize or the paint
                  // aborts (assert `!drawText || fontHeight != null`).
                  // A product barcode identifies a product; a receipt
                  // barcode identifies a transaction — different purposes.
                  child: BarcodeWidget(
                    barcode: Barcode.code128(),
                    data: _barcode.text.trim(),
                    width: 220,
                    height: 56,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                l10n.productPhoto,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              _imagePath != null && _imagePath!.isNotEmpty
                  ? Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(
                            File(_imagePath!),
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                            errorBuilder: (context, _, __) => Container(
                              width: 96,
                              height: 96,
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              child: const Icon(Icons.broken_image),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            OutlinedButton(
                              onPressed: _chooseImageSource,
                              child: Text(l10n.changePhoto),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _imagePath = null),
                              child: Text(l10n.removePhoto),
                            ),
                          ],
                        ),
                      ],
                    )
                  : OutlinedButton.icon(
                      onPressed: _chooseImageSource,
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(l10n.addPhoto),
                    ),
            ],
            const SizedBox(height: 28),
            GradientButton(label: l10n.saveProduct, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
