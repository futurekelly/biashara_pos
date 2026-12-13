import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../data/app_database.dart';
import '../theme/app_colors.dart';

/// Maps a category's stored `iconKey` to a bundled Material icon.
/// No external images, no network — everything is local.
///
/// The keys a category can carry (the picker in the categories screen
/// offers exactly these). Unknown keys fall back to [Icons.category].
abstract final class CategoryIcons {
  static const allKeys = <String>[
    'tag',
    'cart',
    'restaurant',
    'pill',
    'shirt',
    'scissors',
    'chair',
    'wrench',
    'clock',
    'inventory',
    'car',
    'phone',
    'book',
    'music',
    'home',
    'other',
  ];

  static IconData iconForKey(String key) {
    return switch (key) {
      'cart' => Icons.shopping_cart,
      'restaurant' => Icons.restaurant,
      'pill' => Icons.medication,
      'shirt' => Icons.checkroom,
      'scissors' => Icons.content_cut,
      'chair' => Icons.chair,
      'wrench' => Icons.build,
      'clock' => Icons.schedule,
      'inventory' => Icons.inventory_2,
      'car' => Icons.directions_car,
      'phone' => Icons.smartphone,
      'book' => Icons.menu_book,
      'music' => Icons.music_note,
      'home' => Icons.home,
      'tag' => Icons.local_offer,
      _ => Icons.category,
    };
  }

  /// Default icon for a product/service when it has no managed category.
  static IconData iconForKind({required bool isService}) =>
      isService ? Icons.miscellaneous_services : Icons.inventory_2;

  /// Resolves the icon key for a product: its managed category's key when
  /// linked, otherwise the kind default. The caller passes the category
  /// list (from [categoriesProvider]) so no DB lookup happens per tile.
  static String keyForProduct(Product product, List<Category> categories) {
    if (product.categoryId != null) {
      for (final c in categories) {
        if (c.id == product.categoryId) return c.iconKey;
      }
    }
    // Fall back to a name match (products created before the link existed).
    for (final c in categories) {
      if (c.name == product.category) return c.iconKey;
    }
    return product.isService ? 'service' : 'inventory';
  }
}

/// v3-styled visual tile for a product/service: the product photo when one
/// is stored locally, otherwise the category icon on a tinted rounded tile.
/// Never a broken image, never an external URL.
class ProductVisual extends StatelessWidget {
  const ProductVisual({
    super.key,
    required this.product,
    required this.categories,
    this.size = 56,
    this.iconSize = 28,
  });

  final Product product;
  final List<Category> categories;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final path = product.imagePath;
    if (!product.isService && path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, _, __) => _iconTile(context),
          ),
        );
      }
    }
    return _iconTile(context);
  }

  Widget _iconTile(BuildContext context) {
    final key = CategoryIcons.keyForProduct(product, categories);
    final icon = key == 'service'
        ? Icons.miscellaneous_services
        : CategoryIcons.iconForKey(key);
    final tint = product.isService ? AppColors.teal : AppColors.royal;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, size: iconSize, color: tint),
    );
  }
}

/// The same tinted icon tile for a managed category row.
class CategoryIconTile extends StatelessWidget {
  const CategoryIconTile({super.key, required this.iconKey, this.size = 44});

  final String iconKey;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.royal.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        CategoryIcons.iconForKey(iconKey),
        size: size * 0.5,
        color: AppColors.royal,
      ),
    );
  }
}
