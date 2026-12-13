import '../../l10n/app_localizations.dart';

/// Business-type keys stored on [Businesses.businessType].
///
/// The list is suggestions only — the user can type any custom type, and the
/// stored value is either one of these stable keys or the free text they
/// typed. Nothing in the app may assume the type is one of these keys.
abstract final class BusinessTypes {
  static const generalKey = 'general';
  /// Halmashauri (council) — FIRST in the suggestion list and the
  /// default for a fresh registration (see RegisterScreen).
  static const halmashauriKey = 'halmashauri';
  static const hardwareKey = 'hardware';
  static const groceryKey = 'grocery';
  static const pharmacyKey = 'pharmacy';
  static const clothingKey = 'clothing';
  static const salonKey = 'salon';
  static const restaurantKey = 'restaurant';
  static const serviceKey = 'service';
  static const otherKey = 'other';

  /// The suggestion chips shown in the business-type picker. 'general' is
  /// the default for a business with no type chosen, so it is not a chip.
  /// Halmashauri is FIRST: it is the default for fresh registration.
  static const suggestionKeys = <String>[
    halmashauriKey,
    hardwareKey,
    groceryKey,
    pharmacyKey,
    clothingKey,
    salonKey,
    restaurantKey,
    serviceKey,
    otherKey,
  ];

  static bool isSuggestion(String value) => suggestionKeys.contains(value);

  /// Localized display label for a stored type. A custom (free-text) type
  /// is shown as-is; 'general' has no label and is shown as the hint.
  static String labelFor(String key, AppLocalizations l10n) {
    switch (key) {
      case halmashauriKey:
        return l10n.businessTypeHalmashauri;
      case hardwareKey:
        return l10n.businessTypeHardware;
      case groceryKey:
        return l10n.businessTypeGrocery;
      case pharmacyKey:
        return l10n.businessTypePharmacy;
      case clothingKey:
        return l10n.businessTypeClothing;
      case salonKey:
        return l10n.businessTypeSalon;
      case restaurantKey:
        return l10n.businessTypeRestaurant;
      case serviceKey:
        return l10n.businessTypeService;
      case otherKey:
        return l10n.businessTypeOther;
      default:
        return key;
    }
  }
}
