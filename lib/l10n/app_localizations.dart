import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_sw.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('sw'),
  ];

  /// No description provided for @aboutSection.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutSection;

  /// No description provided for @accent.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get accent;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @addCustomer.
  ///
  /// In en, this message translates to:
  /// **'Add customer'**
  String get addCustomer;

  /// No description provided for @addCustomerBtn.
  ///
  /// In en, this message translates to:
  /// **'Add customer'**
  String get addCustomerBtn;

  /// No description provided for @addProduct.
  ///
  /// In en, this message translates to:
  /// **'Add product'**
  String get addProduct;

  /// No description provided for @addressLabel.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get addressLabel;

  /// No description provided for @allCategories.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get allCategories;

  /// No description provided for @amountReceived.
  ///
  /// In en, this message translates to:
  /// **'Amount received'**
  String get amountReceived;

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Biashara POS'**
  String get appTitle;

  /// No description provided for @appearanceSection.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceSection;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @backToPin.
  ///
  /// In en, this message translates to:
  /// **'Back to PIN'**
  String get backToPin;

  /// No description provided for @backupDesc.
  ///
  /// In en, this message translates to:
  /// **'Backups are stored as a file on your phone. Share it to yourself (email, WhatsApp, Drive) so it survives a lost phone.'**
  String get backupDesc;

  /// No description provided for @backupDone.
  ///
  /// In en, this message translates to:
  /// **'Backup saved'**
  String get backupDone;

  /// No description provided for @backupNow.
  ///
  /// In en, this message translates to:
  /// **'Back up now'**
  String get backupNow;

  /// No description provided for @backupTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup & restore'**
  String get backupTitle;

  /// No description provided for @biometric.
  ///
  /// In en, this message translates to:
  /// **'Biometric unlock'**
  String get biometric;

  /// No description provided for @biometricNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Biometrics are not available on this device'**
  String get biometricNotAvailable;

  /// No description provided for @businessInfo.
  ///
  /// In en, this message translates to:
  /// **'Business info'**
  String get businessInfo;

  /// No description provided for @businessNameHint.
  ///
  /// In en, this message translates to:
  /// **'Biashara Yangu'**
  String get businessNameHint;

  /// No description provided for @businessNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Business name'**
  String get businessNameLabel;

  /// No description provided for @businessSaved.
  ///
  /// In en, this message translates to:
  /// **'Business saved'**
  String get businessSaved;

  /// No description provided for @businessSection.
  ///
  /// In en, this message translates to:
  /// **'Business'**
  String get businessSection;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @card.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get card;

  /// No description provided for @cartEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a product to add it to the sale.'**
  String get cartEmptyHint;

  /// No description provided for @cartEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your cart is empty'**
  String get cartEmptyTitle;

  /// No description provided for @cartTitle.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get cartTitle;

  /// No description provided for @cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get cash;

  /// No description provided for @category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @changeDue.
  ///
  /// In en, this message translates to:
  /// **'Change due'**
  String get changeDue;

  /// No description provided for @checkoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Checkout'**
  String get checkoutTitle;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @completeSale.
  ///
  /// In en, this message translates to:
  /// **'Complete sale'**
  String get completeSale;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @confirmPinLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm PIN'**
  String get confirmPinLabel;

  /// No description provided for @connectPrinter.
  ///
  /// In en, this message translates to:
  /// **'Connect printer'**
  String get connectPrinter;

  /// No description provided for @continueLabel.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueLabel;

  /// No description provided for @costPrice.
  ///
  /// In en, this message translates to:
  /// **'Cost price (TSH, optional)'**
  String get costPrice;

  /// No description provided for @createPinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A 4-digit PIN keeps your sales safe. You can skip this and set it later.'**
  String get createPinSubtitle;

  /// No description provided for @createPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Secure your shop'**
  String get createPinTitle;

  /// No description provided for @createShop.
  ///
  /// In en, this message translates to:
  /// **'Create my shop'**
  String get createShop;

  /// No description provided for @credit.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get credit;

  /// No description provided for @currencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get currencyLabel;

  /// No description provided for @customerName.
  ///
  /// In en, this message translates to:
  /// **'Customer name'**
  String get customerName;

  /// No description provided for @customerPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone (optional)'**
  String get customerPhone;

  /// No description provided for @customerSaved.
  ///
  /// In en, this message translates to:
  /// **'Customer saved'**
  String get customerSaved;

  /// No description provided for @customerTitle.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get customerTitle;

  /// No description provided for @customersTitle.
  ///
  /// In en, this message translates to:
  /// **'Customers'**
  String get customersTitle;

  /// No description provided for @dashboardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Here\'s how your shop is doing today.'**
  String get dashboardSubtitle;

  /// No description provided for @dataSection.
  ///
  /// In en, this message translates to:
  /// **'Data & backup'**
  String get dataSection;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @deleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this product?'**
  String get deleteConfirm;

  /// No description provided for @deleteProduct.
  ///
  /// In en, this message translates to:
  /// **'Delete product'**
  String get deleteProduct;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @discountApplied.
  ///
  /// In en, this message translates to:
  /// **'Discount applied'**
  String get discountApplied;

  /// No description provided for @discountEnabled.
  ///
  /// In en, this message translates to:
  /// **'Discount enabled'**
  String get discountEnabled;

  /// No description provided for @discountFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed amount'**
  String get discountFixed;

  /// No description provided for @discountFixedHint.
  ///
  /// In en, this message translates to:
  /// **'Fixed amount (TSH)'**
  String get discountFixedHint;

  /// No description provided for @discountLabel.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get discountLabel;

  /// No description provided for @discountOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get discountOff;

  /// No description provided for @discountPercent.
  ///
  /// In en, this message translates to:
  /// **'Percentage'**
  String get discountPercent;

  /// No description provided for @discountPercentHint.
  ///
  /// In en, this message translates to:
  /// **'Percent (e.g. 5)'**
  String get discountPercentHint;

  /// No description provided for @discountPercentValue.
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String discountPercentValue(int value);

  /// No description provided for @discountSection.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get discountSection;

  /// No description provided for @discountTitle.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get discountTitle;

  /// No description provided for @discountTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Discount type'**
  String get discountTypeLabel;

  /// No description provided for @discountValueLabel.
  ///
  /// In en, this message translates to:
  /// **'Discount value'**
  String get discountValueLabel;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @downloadPdf.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get downloadPdf;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email (optional)'**
  String get emailLabel;

  /// No description provided for @enableBiometric.
  ///
  /// In en, this message translates to:
  /// **'Use fingerprint / face unlock'**
  String get enableBiometric;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorTitle;

  /// No description provided for @exactAmount.
  ///
  /// In en, this message translates to:
  /// **'Exact amount'**
  String get exactAmount;

  /// No description provided for @exportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export sales (CSV)'**
  String get exportCsv;

  /// No description provided for @exportCsvBtn.
  ///
  /// In en, this message translates to:
  /// **'Export sales (CSV)'**
  String get exportCsvBtn;

  /// No description provided for @fiscalNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get fiscalNotConnected;

  /// No description provided for @fiscalPhase2.
  ///
  /// In en, this message translates to:
  /// **'Phase 2 — TRA VFD integration. Your sales are recorded locally; fiscal signing comes later. No fiscal data is created or shown.'**
  String get fiscalPhase2;

  /// No description provided for @fiscalSection.
  ///
  /// In en, this message translates to:
  /// **'Fiscalization'**
  String get fiscalSection;

  /// No description provided for @fiscalTitle.
  ///
  /// In en, this message translates to:
  /// **'Fiscalization'**
  String get fiscalTitle;

  /// No description provided for @forgotPin.
  ///
  /// In en, this message translates to:
  /// **'Forgot PIN?'**
  String get forgotPin;

  /// No description provided for @forgotSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your 8-digit recovery code to reset your PIN.'**
  String get forgotSubtitle;

  /// No description provided for @forgotTitle.
  ///
  /// In en, this message translates to:
  /// **'Forgot your PIN?'**
  String get forgotTitle;

  /// No description provided for @greetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get greetingAfternoon;

  /// No description provided for @greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get greetingEvening;

  /// No description provided for @greetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get greetingMorning;

  /// No description provided for @howToFix.
  ///
  /// In en, this message translates to:
  /// **'Ask for the remaining amount or reduce the sale.'**
  String get howToFix;

  /// No description provided for @insufficientBody.
  ///
  /// In en, this message translates to:
  /// **'The amount received is less than the total due.'**
  String get insufficientBody;

  /// No description provided for @insufficientTitle.
  ///
  /// In en, this message translates to:
  /// **'Not enough received'**
  String get insufficientTitle;

  /// No description provided for @itemsTitle.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get itemsTitle;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageLabel;

  /// No description provided for @languageSection.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageSection;

  /// No description provided for @lastBackup.
  ///
  /// In en, this message translates to:
  /// **'Last backup'**
  String get lastBackup;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @loadingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your shop, in your pocket.'**
  String get loadingSubtitle;

  /// No description provided for @lowStock.
  ///
  /// In en, this message translates to:
  /// **'Low stock'**
  String get lowStock;

  /// No description provided for @lowStockAt.
  ///
  /// In en, this message translates to:
  /// **'Low stock at'**
  String get lowStockAt;

  /// No description provided for @lowStockPill.
  ///
  /// In en, this message translates to:
  /// **'Low stock'**
  String get lowStockPill;

  /// No description provided for @mpesa.
  ///
  /// In en, this message translates to:
  /// **'M-Pesa'**
  String get mpesa;

  /// No description provided for @navProducts.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get navProducts;

  /// No description provided for @navReceipts.
  ///
  /// In en, this message translates to:
  /// **'Receipts'**
  String get navReceipts;

  /// No description provided for @navReports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get navReports;

  /// No description provided for @navSell.
  ///
  /// In en, this message translates to:
  /// **'Sell'**
  String get navSell;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @never.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get never;

  /// No description provided for @newSale.
  ///
  /// In en, this message translates to:
  /// **'New sale'**
  String get newSale;

  /// No description provided for @newSaleAgain.
  ///
  /// In en, this message translates to:
  /// **'New sale'**
  String get newSaleAgain;

  /// No description provided for @noCustomers.
  ///
  /// In en, this message translates to:
  /// **'No customers yet'**
  String get noCustomers;

  /// No description provided for @noData.
  ///
  /// In en, this message translates to:
  /// **'No sales in this period'**
  String get noData;

  /// No description provided for @noPrinters.
  ///
  /// In en, this message translates to:
  /// **'No printers found'**
  String get noPrinters;

  /// No description provided for @noResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get noResults;

  /// No description provided for @noSalesHint.
  ///
  /// In en, this message translates to:
  /// **'Make your first sale to see it here.'**
  String get noSalesHint;

  /// No description provided for @noSalesToday.
  ///
  /// In en, this message translates to:
  /// **'No sales yet today'**
  String get noSalesToday;

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @outOfStock.
  ///
  /// In en, this message translates to:
  /// **'Out of stock'**
  String get outOfStock;

  /// No description provided for @paidStatus.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get paidStatus;

  /// No description provided for @paper58.
  ///
  /// In en, this message translates to:
  /// **'58 mm'**
  String get paper58;

  /// No description provided for @paper80.
  ///
  /// In en, this message translates to:
  /// **'80 mm'**
  String get paper80;

  /// No description provided for @paperWidth.
  ///
  /// In en, this message translates to:
  /// **'Paper width'**
  String get paperWidth;

  /// No description provided for @payNow.
  ///
  /// In en, this message translates to:
  /// **'Pay now'**
  String get payNow;

  /// No description provided for @paymentBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Payment breakdown'**
  String get paymentBreakdown;

  /// No description provided for @paymentMethodTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment method'**
  String get paymentMethodTitle;

  /// No description provided for @paymentReceived.
  ///
  /// In en, this message translates to:
  /// **'Payment received'**
  String get paymentReceived;

  /// No description provided for @phoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get phoneLabel;

  /// No description provided for @pinHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the 4-digit PIN to open Biashara POS'**
  String get pinHint;

  /// No description provided for @pinLabel.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get pinLabel;

  /// No description provided for @pinLock.
  ///
  /// In en, this message translates to:
  /// **'PIN lock'**
  String get pinLock;

  /// No description provided for @pinLockHint.
  ///
  /// In en, this message translates to:
  /// **'Ask for a PIN when opening the app'**
  String get pinLockHint;

  /// No description provided for @pinMismatch.
  ///
  /// In en, this message translates to:
  /// **'PINs do not match'**
  String get pinMismatch;

  /// No description provided for @pinTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your PIN'**
  String get pinTitle;

  /// No description provided for @pinTooShort.
  ///
  /// In en, this message translates to:
  /// **'PIN must be 4 digits'**
  String get pinTooShort;

  /// No description provided for @pinWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN. Try again.'**
  String get pinWrong;

  /// No description provided for @price.
  ///
  /// In en, this message translates to:
  /// **'Price (TSH)'**
  String get price;

  /// No description provided for @printReceipt.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get printReceipt;

  /// No description provided for @printerMode.
  ///
  /// In en, this message translates to:
  /// **'Printer mode'**
  String get printerMode;

  /// No description provided for @printerModeDesc.
  ///
  /// In en, this message translates to:
  /// **'Normal prints to a Bluetooth thermal printer. Fiscal mode needs the phase-2 integration.'**
  String get printerModeDesc;

  /// No description provided for @printerModeFiscal.
  ///
  /// In en, this message translates to:
  /// **'Fiscal printer (phase 2)'**
  String get printerModeFiscal;

  /// No description provided for @printerModeNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal printer'**
  String get printerModeNormal;

  /// No description provided for @printerSection.
  ///
  /// In en, this message translates to:
  /// **'Printer'**
  String get printerSection;

  /// No description provided for @printerTitle.
  ///
  /// In en, this message translates to:
  /// **'Printer settings'**
  String get printerTitle;

  /// No description provided for @productName.
  ///
  /// In en, this message translates to:
  /// **'Product name'**
  String get productName;

  /// No description provided for @productSaved.
  ///
  /// In en, this message translates to:
  /// **'Product saved'**
  String get productSaved;

  /// No description provided for @productsTitle.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get productsTitle;

  /// No description provided for @profitLabel.
  ///
  /// In en, this message translates to:
  /// **'Profit'**
  String get profitLabel;

  /// No description provided for @profitToday.
  ///
  /// In en, this message translates to:
  /// **'Profit today'**
  String get profitToday;

  /// No description provided for @quickActions.
  ///
  /// In en, this message translates to:
  /// **'Quick actions'**
  String get quickActions;

  /// No description provided for @range30.
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get range30;

  /// No description provided for @range7.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get range7;

  /// No description provided for @range90.
  ///
  /// In en, this message translates to:
  /// **'90 days'**
  String get range90;

  /// No description provided for @receiptDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get receiptDetailTitle;

  /// No description provided for @receiptNo.
  ///
  /// In en, this message translates to:
  /// **'Receipt No.'**
  String get receiptNo;

  /// No description provided for @receiptPrinted.
  ///
  /// In en, this message translates to:
  /// **'Receipt sent to printer'**
  String get receiptPrinted;

  /// No description provided for @receiptShared.
  ///
  /// In en, this message translates to:
  /// **'Receipt shared'**
  String get receiptShared;

  /// No description provided for @receiptsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No receipts yet'**
  String get receiptsEmpty;

  /// No description provided for @receiptsEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Completed sales will appear here.'**
  String get receiptsEmptyHint;

  /// No description provided for @receiptsTitle.
  ///
  /// In en, this message translates to:
  /// **'Receipts'**
  String get receiptsTitle;

  /// No description provided for @recentTransactions.
  ///
  /// In en, this message translates to:
  /// **'Recent transactions'**
  String get recentTransactions;

  /// No description provided for @recoveryCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Write this down and keep it somewhere safe.'**
  String get recoveryCodeHint;

  /// No description provided for @recoveryCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Your recovery code'**
  String get recoveryCodeLabel;

  /// No description provided for @recoveryCodePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'8-digit code'**
  String get recoveryCodePlaceholder;

  /// No description provided for @recoveryCodeWrong.
  ///
  /// In en, this message translates to:
  /// **'That code is not correct.'**
  String get recoveryCodeWrong;

  /// No description provided for @recoveryDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get recoveryDone;

  /// No description provided for @recoverySubtitle.
  ///
  /// In en, this message translates to:
  /// **'If you forget your PIN, this is the only way back. Write it down.'**
  String get recoverySubtitle;

  /// No description provided for @recoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep a way back in'**
  String get recoveryTitle;

  /// No description provided for @reduceAnimations.
  ///
  /// In en, this message translates to:
  /// **'Reduce animations'**
  String get reduceAnimations;

  /// No description provided for @registerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This stays on your phone. No account, no cloud.'**
  String get registerSubtitle;

  /// No description provided for @registerTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up your shop'**
  String get registerTitle;

  /// No description provided for @reportsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How your shop is doing.'**
  String get reportsSubtitle;

  /// No description provided for @reportsTitle.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get reportsTitle;

  /// No description provided for @reprint.
  ///
  /// In en, this message translates to:
  /// **'Reprint'**
  String get reprint;

  /// No description provided for @required.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get required;

  /// No description provided for @resetPin.
  ///
  /// In en, this message translates to:
  /// **'Reset PIN'**
  String get resetPin;

  /// No description provided for @restoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup'**
  String get restoreBackup;

  /// No description provided for @restoreBtn.
  ///
  /// In en, this message translates to:
  /// **'Restore from file'**
  String get restoreBtn;

  /// No description provided for @restoreConfirm.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup?'**
  String get restoreConfirm;

  /// No description provided for @restoreDone.
  ///
  /// In en, this message translates to:
  /// **'Backup restored'**
  String get restoreDone;

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not restore that file'**
  String get restoreFailed;

  /// No description provided for @restoreWarning.
  ///
  /// In en, this message translates to:
  /// **'Restoring replaces everything on this phone with the backup.'**
  String get restoreWarning;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @reviewOrder.
  ///
  /// In en, this message translates to:
  /// **'Review your order'**
  String get reviewOrder;

  /// No description provided for @saleEmptyCheckout.
  ///
  /// In en, this message translates to:
  /// **'Add a product before checkout.'**
  String get saleEmptyCheckout;

  /// No description provided for @saleTitle.
  ///
  /// In en, this message translates to:
  /// **'New sale'**
  String get saleTitle;

  /// No description provided for @salesLabel.
  ///
  /// In en, this message translates to:
  /// **'Sales'**
  String get salesLabel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @saveAsTemplate.
  ///
  /// In en, this message translates to:
  /// **'Save as template'**
  String get saveAsTemplate;

  /// No description provided for @saveCustomer.
  ///
  /// In en, this message translates to:
  /// **'Save customer'**
  String get saveCustomer;

  /// No description provided for @saveProduct.
  ///
  /// In en, this message translates to:
  /// **'Save product'**
  String get saveProduct;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @searchProductsHint.
  ///
  /// In en, this message translates to:
  /// **'Search products…'**
  String get searchProductsHint;

  /// No description provided for @searching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get searching;

  /// No description provided for @securityAnswerLabel.
  ///
  /// In en, this message translates to:
  /// **'Your answer'**
  String get securityAnswerLabel;

  /// No description provided for @securityQuestionLabel.
  ///
  /// In en, this message translates to:
  /// **'Security question'**
  String get securityQuestionLabel;

  /// No description provided for @securitySection.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get securitySection;

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @selectCustomer.
  ///
  /// In en, this message translates to:
  /// **'Select customer'**
  String get selectCustomer;

  /// No description provided for @setPin.
  ///
  /// In en, this message translates to:
  /// **'Set PIN'**
  String get setPin;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @sharePdf.
  ///
  /// In en, this message translates to:
  /// **'Share PDF'**
  String get sharePdf;

  /// No description provided for @shareReceipt.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareReceipt;

  /// No description provided for @shortBy.
  ///
  /// In en, this message translates to:
  /// **'Short by'**
  String get shortBy;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @skipPin.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get skipPin;

  /// No description provided for @statusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusLabel;

  /// No description provided for @stock.
  ///
  /// In en, this message translates to:
  /// **'Stock'**
  String get stock;

  /// No description provided for @stockLeft.
  ///
  /// In en, this message translates to:
  /// **'{n} left'**
  String stockLeft(int n);

  /// No description provided for @subtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get subtotal;

  /// No description provided for @successSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Receipt {no} is ready.'**
  String successSubtitle(String no);

  /// No description provided for @successTitle.
  ///
  /// In en, this message translates to:
  /// **'Sale complete'**
  String get successTitle;

  /// No description provided for @taxInclusive.
  ///
  /// In en, this message translates to:
  /// **'Prices include VAT'**
  String get taxInclusive;

  /// No description provided for @taxRate.
  ///
  /// In en, this message translates to:
  /// **'VAT rate (%)'**
  String get taxRate;

  /// No description provided for @templateName.
  ///
  /// In en, this message translates to:
  /// **'Template name'**
  String get templateName;

  /// No description provided for @templatesComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Recurring templates arrive in v1.1 — for now, save a sale as a quick template.'**
  String get templatesComingSoon;

  /// No description provided for @templatesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No templates yet'**
  String get templatesEmpty;

  /// No description provided for @templatesEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Save a sale as a template to reuse it in one tap.'**
  String get templatesEmptyHint;

  /// No description provided for @templatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get templatesTitle;

  /// No description provided for @tendered.
  ///
  /// In en, this message translates to:
  /// **'Tendered'**
  String get tendered;

  /// No description provided for @testPrint.
  ///
  /// In en, this message translates to:
  /// **'Test print'**
  String get testPrint;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @tigopesa.
  ///
  /// In en, this message translates to:
  /// **'Tigo Pesa'**
  String get tigopesa;

  /// No description provided for @tinLabel.
  ///
  /// In en, this message translates to:
  /// **'TIN (optional)'**
  String get tinLabel;

  /// No description provided for @todaySales.
  ///
  /// In en, this message translates to:
  /// **'Sales today'**
  String get todaySales;

  /// No description provided for @topProducts.
  ///
  /// In en, this message translates to:
  /// **'Top products'**
  String get topProducts;

  /// No description provided for @total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @totalDue.
  ///
  /// In en, this message translates to:
  /// **'Total due'**
  String get totalDue;

  /// No description provided for @transactions.
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get transactions;

  /// No description provided for @transactionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get transactionsLabel;

  /// No description provided for @useBiometric.
  ///
  /// In en, this message translates to:
  /// **'Use biometrics'**
  String get useBiometric;

  /// No description provided for @vatLabel.
  ///
  /// In en, this message translates to:
  /// **'VAT {rate}%'**
  String vatLabel(int rate);

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @viewReceiptBtn.
  ///
  /// In en, this message translates to:
  /// **'View receipt'**
  String get viewReceiptBtn;

  /// No description provided for @voidConfirm.
  ///
  /// In en, this message translates to:
  /// **'Void this receipt?'**
  String get voidConfirm;

  /// No description provided for @voidReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason for voiding'**
  String get voidReasonLabel;

  /// No description provided for @voidSale.
  ///
  /// In en, this message translates to:
  /// **'Void sale'**
  String get voidSale;

  /// No description provided for @voidWarning.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone. The receipt stays in your records as voided.'**
  String get voidWarning;

  /// No description provided for @voidedStatus.
  ///
  /// In en, this message translates to:
  /// **'Voided'**
  String get voidedStatus;

  /// No description provided for @walkIn.
  ///
  /// In en, this message translates to:
  /// **'Walk-in'**
  String get walkIn;

  /// No description provided for @pinDisableTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn off PIN lock?'**
  String get pinDisableTitle;

  /// No description provided for @pinDisableBody.
  ///
  /// In en, this message translates to:
  /// **'You will no longer be asked for a PIN when opening Biashara POS. You can turn it back on in Settings → Security.'**
  String get pinDisableBody;

  /// No description provided for @phase2Badge.
  ///
  /// In en, this message translates to:
  /// **'Phase 2'**
  String get phase2Badge;

  /// No description provided for @deleteTemplate.
  ///
  /// In en, this message translates to:
  /// **'Delete template?'**
  String get deleteTemplate;

  /// No description provided for @deleteTemplateConfirm.
  ///
  /// In en, this message translates to:
  /// **'This saved template will be removed. Recorded sales and receipts are not affected.'**
  String get deleteTemplateConfirm;

  /// No description provided for @recurrenceNone.
  ///
  /// In en, this message translates to:
  /// **'No repeat'**
  String get recurrenceNone;

  /// No description provided for @recurrenceDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get recurrenceDaily;

  /// No description provided for @recurrenceWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get recurrenceWeekly;

  /// No description provided for @recurrenceMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get recurrenceMonthly;

  /// No description provided for @exportAllSalesCsv.
  ///
  /// In en, this message translates to:
  /// **'Export all sales (CSV)'**
  String get exportAllSalesCsv;

  /// No description provided for @receiptStyleTitle.
  ///
  /// In en, this message translates to:
  /// **'Receipt style'**
  String get receiptStyleTitle;

  /// No description provided for @receiptStyleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Change how each part of the Halmashauri receipt looks. The receipt content itself does not change.'**
  String get receiptStyleSubtitle;

  /// No description provided for @stylePreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Live preview'**
  String get stylePreviewLabel;

  /// No description provided for @stylePreviewTapHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a part of the preview to edit it.'**
  String get stylePreviewTapHint;

  /// No description provided for @stylePreviewHide.
  ///
  /// In en, this message translates to:
  /// **'Hide preview'**
  String get stylePreviewHide;

  /// No description provided for @stylePreviewShow.
  ///
  /// In en, this message translates to:
  /// **'Show preview'**
  String get stylePreviewShow;

  /// No description provided for @styleUseAsDefault.
  ///
  /// In en, this message translates to:
  /// **'Use as default for future receipts'**
  String get styleUseAsDefault;

  /// No description provided for @styleFont.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get styleFont;

  /// No description provided for @styleFontMono.
  ///
  /// In en, this message translates to:
  /// **'Mono'**
  String get styleFontMono;

  /// No description provided for @styleFontSans.
  ///
  /// In en, this message translates to:
  /// **'Sans'**
  String get styleFontSans;

  /// No description provided for @styleSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get styleSize;

  /// No description provided for @styleSizeNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get styleSizeNormal;

  /// No description provided for @styleSizeTall.
  ///
  /// In en, this message translates to:
  /// **'Tall'**
  String get styleSizeTall;

  /// No description provided for @styleSizeWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get styleSizeWide;

  /// No description provided for @styleSizeBoth.
  ///
  /// In en, this message translates to:
  /// **'Tall + wide'**
  String get styleSizeBoth;

  /// No description provided for @styleBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get styleBold;

  /// No description provided for @styleAlign.
  ///
  /// In en, this message translates to:
  /// **'Alignment'**
  String get styleAlign;

  /// No description provided for @styleSeparatorChar.
  ///
  /// In en, this message translates to:
  /// **'Separator character'**
  String get styleSeparatorChar;

  /// No description provided for @styleSeparatorCount.
  ///
  /// In en, this message translates to:
  /// **'Characters (0 = full width)'**
  String get styleSeparatorCount;

  /// No description provided for @styleDivider.
  ///
  /// In en, this message translates to:
  /// **'Line under Maelezo'**
  String get styleDivider;

  /// No description provided for @styleDividerNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get styleDividerNone;

  /// No description provided for @styleDividerDotted.
  ///
  /// In en, this message translates to:
  /// **'Dotted'**
  String get styleDividerDotted;

  /// No description provided for @styleDividerDashed.
  ///
  /// In en, this message translates to:
  /// **'Dashed'**
  String get styleDividerDashed;

  /// No description provided for @styleDividerSolid.
  ///
  /// In en, this message translates to:
  /// **'Solid'**
  String get styleDividerSolid;

  /// No description provided for @styleSlashedZero.
  ///
  /// In en, this message translates to:
  /// **'Slashed zero'**
  String get styleSlashedZero;

  /// No description provided for @styleAmountInWords.
  ///
  /// In en, this message translates to:
  /// **'Amount in words'**
  String get styleAmountInWords;

  /// No description provided for @styleResetDefault.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get styleResetDefault;

  /// No description provided for @styleSectionBusinessName.
  ///
  /// In en, this message translates to:
  /// **'Business name'**
  String get styleSectionBusinessName;

  /// No description provided for @styleSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get styleSectionTitle;

  /// No description provided for @styleSectionReference.
  ///
  /// In en, this message translates to:
  /// **'Na. / Kumb. Na.'**
  String get styleSectionReference;

  /// No description provided for @styleSectionDate.
  ///
  /// In en, this message translates to:
  /// **'Tarehe'**
  String get styleSectionDate;

  /// No description provided for @styleSectionVoided.
  ///
  /// In en, this message translates to:
  /// **'VOIDED'**
  String get styleSectionVoided;

  /// No description provided for @styleSectionSeparator.
  ///
  /// In en, this message translates to:
  /// **'Separator lines'**
  String get styleSectionSeparator;

  /// No description provided for @styleSectionItemsHeader.
  ///
  /// In en, this message translates to:
  /// **'Maelezo / Kiasi header'**
  String get styleSectionItemsHeader;

  /// No description provided for @styleSectionDivider.
  ///
  /// In en, this message translates to:
  /// **'Divider under Maelezo'**
  String get styleSectionDivider;

  /// No description provided for @styleSectionItemRows.
  ///
  /// In en, this message translates to:
  /// **'Item rows'**
  String get styleSectionItemRows;

  /// No description provided for @styleSectionNumbers.
  ///
  /// In en, this message translates to:
  /// **'Kiwango / Kiasi / JUMLA values'**
  String get styleSectionNumbers;

  /// No description provided for @styleSectionTotal.
  ///
  /// In en, this message translates to:
  /// **'JUMLA line'**
  String get styleSectionTotal;

  /// No description provided for @styleSectionParties.
  ///
  /// In en, this message translates to:
  /// **'Mpokea Fedha / Mlipaji'**
  String get styleSectionParties;

  /// No description provided for @styleSectionQr.
  ///
  /// In en, this message translates to:
  /// **'QR code'**
  String get styleSectionQr;

  /// No description provided for @styleSectionFooter.
  ///
  /// In en, this message translates to:
  /// **'MWISHO footer'**
  String get styleSectionFooter;

  /// No description provided for @styleGroupHeader.
  ///
  /// In en, this message translates to:
  /// **'Header'**
  String get styleGroupHeader;

  /// No description provided for @styleGroupReference.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get styleGroupReference;

  /// No description provided for @styleGroupItems.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get styleGroupItems;

  /// No description provided for @styleGroupTotals.
  ///
  /// In en, this message translates to:
  /// **'Totals'**
  String get styleGroupTotals;

  /// No description provided for @styleGroupFooter.
  ///
  /// In en, this message translates to:
  /// **'Footer'**
  String get styleGroupFooter;

  /// No description provided for @styleTitleText.
  ///
  /// In en, this message translates to:
  /// **'Title text'**
  String get styleTitleText;

  /// No description provided for @styleTitleTextHint.
  ///
  /// In en, this message translates to:
  /// **'STAKABADHI YA MALIPO'**
  String get styleTitleTextHint;

  /// No description provided for @styleHeaderEnabled.
  ///
  /// In en, this message translates to:
  /// **'Show address, phone and TIN'**
  String get styleHeaderEnabled;

  /// No description provided for @styleWordsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Amount in words'**
  String get styleWordsLanguage;

  /// No description provided for @styleWordsEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get styleWordsEnglish;

  /// No description provided for @styleWordsSwahili.
  ///
  /// In en, this message translates to:
  /// **'Kiswahili'**
  String get styleWordsSwahili;

  /// No description provided for @styleWordsBrackets.
  ///
  /// In en, this message translates to:
  /// **'Put the words in brackets'**
  String get styleWordsBrackets;

  /// No description provided for @styleWordsCustom.
  ///
  /// In en, this message translates to:
  /// **'Words for this receipt'**
  String get styleWordsCustom;

  /// No description provided for @styleWordsCustomHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to generate automatically'**
  String get styleWordsCustomHint;

  /// No description provided for @styleWordsCustomBusinessNote.
  ///
  /// In en, this message translates to:
  /// **'Word edits apply to one receipt only. Open a receipt to edit its words.'**
  String get styleWordsCustomBusinessNote;

  /// No description provided for @styleFontTypewriter.
  ///
  /// In en, this message translates to:
  /// **'Typewriter'**
  String get styleFontTypewriter;

  /// No description provided for @styleFontPlain.
  ///
  /// In en, this message translates to:
  /// **'Plain'**
  String get styleFontPlain;

  /// No description provided for @styleUseAsDefaultOff.
  ///
  /// In en, this message translates to:
  /// **'This receipt only'**
  String get styleUseAsDefaultOff;

  /// No description provided for @styleUseAsDefaultOn.
  ///
  /// In en, this message translates to:
  /// **'This and future receipts'**
  String get styleUseAsDefaultOn;

  /// No description provided for @styleSaved.
  ///
  /// In en, this message translates to:
  /// **'Receipt style saved'**
  String get styleSaved;

  /// No description provided for @styleUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get styleUndo;

  /// No description provided for @styleResetConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset receipt style?'**
  String get styleResetConfirmTitle;

  /// No description provided for @styleResetConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This removes your customizations and restores the default look.'**
  String get styleResetConfirmBody;

  /// No description provided for @styleCountCapped.
  ///
  /// In en, this message translates to:
  /// **'Maximum {max} characters on this paper width.'**
  String styleCountCapped(int max);

  /// No description provided for @styleSlashedZeroSample.
  ///
  /// In en, this message translates to:
  /// **'0 vs 0'**
  String get styleSlashedZeroSample;

  /// No description provided for @fontTestPrint.
  ///
  /// In en, this message translates to:
  /// **'Printer font test'**
  String get fontTestPrint;

  /// No description provided for @fontTestSent.
  ///
  /// In en, this message translates to:
  /// **'Font test sent. Check the paper for slashed zeros.'**
  String get fontTestSent;

  /// No description provided for @fontTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Font test failed. Check the printer connection.'**
  String get fontTestFailed;

  /// No description provided for @fastItemsTitle.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get fastItemsTitle;

  /// No description provided for @fastRegisterItem.
  ///
  /// In en, this message translates to:
  /// **'Register item'**
  String get fastRegisterItem;

  /// No description provided for @fastVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify and print'**
  String get fastVerifyTitle;

  /// No description provided for @fastPrice.
  ///
  /// In en, this message translates to:
  /// **'Rate (TSh)'**
  String get fastPrice;

  /// No description provided for @fastQty.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get fastQty;

  /// No description provided for @fastAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get fastAmount;

  /// No description provided for @fastOverrideAmount.
  ///
  /// In en, this message translates to:
  /// **'Change amount'**
  String get fastOverrideAmount;

  /// No description provided for @fastReceiver.
  ///
  /// In en, this message translates to:
  /// **'Received by (Mpokea Fedha)'**
  String get fastReceiver;

  /// No description provided for @fastPayer.
  ///
  /// In en, this message translates to:
  /// **'Paid by (Mlipaji)'**
  String get fastPayer;

  /// No description provided for @fastRecentNames.
  ///
  /// In en, this message translates to:
  /// **'Recent names'**
  String get fastRecentNames;

  /// No description provided for @fastAddAnother.
  ///
  /// In en, this message translates to:
  /// **'Add another item'**
  String get fastAddAnother;

  /// No description provided for @fastPrintButton.
  ///
  /// In en, this message translates to:
  /// **'Print receipt'**
  String get fastPrintButton;

  /// No description provided for @fastConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to printer…'**
  String get fastConnecting;

  /// No description provided for @fastPrinterMissing.
  ///
  /// In en, this message translates to:
  /// **'Printer not available. Choose a printer.'**
  String get fastPrinterMissing;

  /// No description provided for @fastChoosePrinter.
  ///
  /// In en, this message translates to:
  /// **'Choose printer'**
  String get fastChoosePrinter;

  /// No description provided for @fastPrinted.
  ///
  /// In en, this message translates to:
  /// **'Receipt printed'**
  String get fastPrinted;

  /// No description provided for @fastSavedNotPrinted.
  ///
  /// In en, this message translates to:
  /// **'Receipt saved. Reprint from Receipts.'**
  String get fastSavedNotPrinted;

  /// No description provided for @fastTodayTotal.
  ///
  /// In en, this message translates to:
  /// **'Today: {total}'**
  String fastTodayTotal(String total);

  /// No description provided for @fastDeleteBlocked.
  ///
  /// In en, this message translates to:
  /// **'This item has sales history and cannot be deleted.'**
  String get fastDeleteBlocked;

  /// No description provided for @settingsReports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get settingsReports;

  /// No description provided for @fastPreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Preview — not a receipt'**
  String get fastPreviewLabel;

  /// No description provided for @fastStyleButton.
  ///
  /// In en, this message translates to:
  /// **'Receipt appearance'**
  String get fastStyleButton;

  /// No description provided for @fastNoPrinter.
  ///
  /// In en, this message translates to:
  /// **'No printer'**
  String get fastNoPrinter;

  /// No description provided for @fastPrinter.
  ///
  /// In en, this message translates to:
  /// **'Printer'**
  String get fastPrinter;

  /// No description provided for @onboardingNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get onboardingNext;

  /// No description provided for @onboardingPageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {current} of {total}'**
  String onboardingPageOf(int current, int total);

  /// No description provided for @onboardingPrintTitle.
  ///
  /// In en, this message translates to:
  /// **'Print receipts fast'**
  String get onboardingPrintTitle;

  /// No description provided for @onboardingPrintBody.
  ///
  /// In en, this message translates to:
  /// **'Print on a 58 mm or 80 mm Bluetooth thermal printer in seconds. No printer? Share the receipt as a PDF.'**
  String get onboardingPrintBody;

  /// No description provided for @onboardingRecordTitle.
  ///
  /// In en, this message translates to:
  /// **'Record every sale easily'**
  String get onboardingRecordTitle;

  /// No description provided for @onboardingRecordBody.
  ///
  /// In en, this message translates to:
  /// **'Add items or services, the amount, and the payer/receiver when your receipt needs them.'**
  String get onboardingRecordBody;

  /// No description provided for @onboardingShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share, reprint, keep'**
  String get onboardingShareTitle;

  /// No description provided for @onboardingShareBody.
  ///
  /// In en, this message translates to:
  /// **'Every receipt stays in your history with its QR and reference. Share it, download it, or reprint it later.'**
  String get onboardingShareBody;

  /// No description provided for @onboardingDataTitle.
  ///
  /// In en, this message translates to:
  /// **'Your data stays yours'**
  String get onboardingDataTitle;

  /// No description provided for @onboardingDataBody.
  ///
  /// In en, this message translates to:
  /// **'BPOS works offline and keeps your data on your phone. Back it up to a file you control.'**
  String get onboardingDataBody;

  /// No description provided for @welcomeRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup'**
  String get welcomeRestore;

  /// No description provided for @welcomeSetup.
  ///
  /// In en, this message translates to:
  /// **'Start using BPOS'**
  String get welcomeSetup;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your receipts, on your phone. Record payments and issue receipts anytime — no internet needed.'**
  String get welcomeSubtitle;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to BPOS'**
  String get welcomeTitle;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All · Zote'**
  String get filterAll;

  /// No description provided for @filterToday.
  ///
  /// In en, this message translates to:
  /// **'Today · Leo'**
  String get filterToday;

  /// No description provided for @filterWeek.
  ///
  /// In en, this message translates to:
  /// **'This week · Wiki'**
  String get filterWeek;

  /// No description provided for @filterPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid · Zimelipwa'**
  String get filterPaid;

  /// No description provided for @filterVoided.
  ///
  /// In en, this message translates to:
  /// **'Voided · Zimeghairiwa'**
  String get filterVoided;

  /// No description provided for @soldCount.
  ///
  /// In en, this message translates to:
  /// **'{n} sold · Zimeuzwa {n}'**
  String soldCount(int n);

  /// No description provided for @securityQuestionDefault.
  ///
  /// In en, this message translates to:
  /// **'What was your first shop\'s name?'**
  String get securityQuestionDefault;

  /// No description provided for @lostBothTitle.
  ///
  /// In en, this message translates to:
  /// **'Lost both?'**
  String get lostBothTitle;

  /// No description provided for @lostBothBody.
  ///
  /// In en, this message translates to:
  /// **'If you lost both your PIN and your recovery code, there is no reset. Wipe the app and restore from your last backup (Settings → Data).'**
  String get lostBothBody;

  /// No description provided for @sampleDataNote.
  ///
  /// In en, this message translates to:
  /// **'SAMPLE DATA'**
  String get sampleDataNote;

  /// No description provided for @printFailed.
  ///
  /// In en, this message translates to:
  /// **'Print failed'**
  String get printFailed;

  /// No description provided for @weeklyReminder.
  ///
  /// In en, this message translates to:
  /// **'Weekly backup reminder'**
  String get weeklyReminder;

  /// No description provided for @privacyNote.
  ///
  /// In en, this message translates to:
  /// **'Your data never leaves this phone unless you share the file.'**
  String get privacyNote;

  /// No description provided for @howItWorks.
  ///
  /// In en, this message translates to:
  /// **'How it works'**
  String get howItWorks;

  /// No description provided for @exampleTemplate.
  ///
  /// In en, this message translates to:
  /// **'Weekly feed order'**
  String get exampleTemplate;

  /// No description provided for @everyMonday.
  ///
  /// In en, this message translates to:
  /// **'Every Monday'**
  String get everyMonday;

  /// No description provided for @noSavedTemplates.
  ///
  /// In en, this message translates to:
  /// **'No saved templates yet'**
  String get noSavedTemplates;

  /// No description provided for @exportReport.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get exportReport;

  /// No description provided for @salesThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Sales this week'**
  String get salesThisWeek;

  /// No description provided for @printerFallback.
  ///
  /// In en, this message translates to:
  /// **'If no printer is connected, receipts save as PDF.'**
  String get printerFallback;

  /// No description provided for @businessType.
  ///
  /// In en, this message translates to:
  /// **'Business type'**
  String get businessType;

  /// No description provided for @businessTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Pick one, or type your own'**
  String get businessTypeHint;

  /// No description provided for @sellerName.
  ///
  /// In en, this message translates to:
  /// **'Your name (optional)'**
  String get sellerName;

  /// No description provided for @sellerNameHint.
  ///
  /// In en, this message translates to:
  /// **'Used in the greeting. Never printed on a receipt unless you allow it.'**
  String get sellerNameHint;

  /// No description provided for @showSellerOnReceipt.
  ///
  /// In en, this message translates to:
  /// **'Show seller name on receipts'**
  String get showSellerOnReceipt;

  /// No description provided for @showSellerOnReceiptHint.
  ///
  /// In en, this message translates to:
  /// **'Off by default — receipts show the business name only.'**
  String get showSellerOnReceiptHint;

  /// No description provided for @businessTypeHardware.
  ///
  /// In en, this message translates to:
  /// **'Hardware'**
  String get businessTypeHardware;

  /// No description provided for @businessTypeGrocery.
  ///
  /// In en, this message translates to:
  /// **'Grocery / Maduka'**
  String get businessTypeGrocery;

  /// No description provided for @businessTypePharmacy.
  ///
  /// In en, this message translates to:
  /// **'Pharmacy'**
  String get businessTypePharmacy;

  /// No description provided for @businessTypeClothing.
  ///
  /// In en, this message translates to:
  /// **'Clothing'**
  String get businessTypeClothing;

  /// No description provided for @businessTypeSalon.
  ///
  /// In en, this message translates to:
  /// **'Salon / Barbershop'**
  String get businessTypeSalon;

  /// No description provided for @businessTypeRestaurant.
  ///
  /// In en, this message translates to:
  /// **'Restaurant'**
  String get businessTypeRestaurant;

  /// No description provided for @businessTypeService.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get businessTypeService;

  /// No description provided for @businessTypeOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get businessTypeOther;

  /// No description provided for @businessTypeCustom.
  ///
  /// In en, this message translates to:
  /// **'Type your own'**
  String get businessTypeCustom;

  /// No description provided for @categoriesTitle.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categoriesTitle;

  /// No description provided for @addCategory.
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get addCategory;

  /// No description provided for @editCategory.
  ///
  /// In en, this message translates to:
  /// **'Edit category'**
  String get editCategory;

  /// No description provided for @categoryName.
  ///
  /// In en, this message translates to:
  /// **'Category name'**
  String get categoryName;

  /// No description provided for @categoryKind.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get categoryKind;

  /// No description provided for @kindProduct.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get kindProduct;

  /// No description provided for @kindService.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get kindService;

  /// No description provided for @kindBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get kindBoth;

  /// No description provided for @categoryIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get categoryIcon;

  /// No description provided for @categorySaved.
  ///
  /// In en, this message translates to:
  /// **'Category saved'**
  String get categorySaved;

  /// No description provided for @categoryDeleted.
  ///
  /// In en, this message translates to:
  /// **'Category deleted'**
  String get categoryDeleted;

  /// No description provided for @deleteCategoryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this category? Products using it keep their name.'**
  String get deleteCategoryConfirm;

  /// No description provided for @noCategories.
  ///
  /// In en, this message translates to:
  /// **'No categories yet'**
  String get noCategories;

  /// No description provided for @noCategoriesHint.
  ///
  /// In en, this message translates to:
  /// **'Create a category to group your products and services.'**
  String get noCategoriesHint;

  /// No description provided for @manageCategories.
  ///
  /// In en, this message translates to:
  /// **'Manage categories'**
  String get manageCategories;

  /// No description provided for @selectCategory.
  ///
  /// In en, this message translates to:
  /// **'Select a category'**
  String get selectCategory;

  /// No description provided for @noCategory.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get noCategory;

  /// No description provided for @isService.
  ///
  /// In en, this message translates to:
  /// **'This is a service'**
  String get isService;

  /// No description provided for @serviceLabel.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get serviceLabel;

  /// No description provided for @durationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration (optional)'**
  String get durationLabel;

  /// No description provided for @durationHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 30 min'**
  String get durationHint;

  /// No description provided for @serviceNoStock.
  ///
  /// In en, this message translates to:
  /// **'Services have no stock'**
  String get serviceNoStock;

  /// No description provided for @barcodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Barcode'**
  String get barcodeLabel;

  /// No description provided for @generateBarcode.
  ///
  /// In en, this message translates to:
  /// **'Generate'**
  String get generateBarcode;

  /// No description provided for @barcodeHint.
  ///
  /// In en, this message translates to:
  /// **'Scan or type a barcode'**
  String get barcodeHint;

  /// No description provided for @scanBarcode.
  ///
  /// In en, this message translates to:
  /// **'Scan barcode'**
  String get scanBarcode;

  /// No description provided for @barcodeScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan a barcode'**
  String get barcodeScanTitle;

  /// No description provided for @pointCamera.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at a barcode'**
  String get pointCamera;

  /// No description provided for @barcodeNotFound.
  ///
  /// In en, this message translates to:
  /// **'No product with this barcode'**
  String get barcodeNotFound;

  /// No description provided for @barcodeNotFoundAction.
  ///
  /// In en, this message translates to:
  /// **'Create a product with this barcode?'**
  String get barcodeNotFoundAction;

  /// No description provided for @scanNeedsDevice.
  ///
  /// In en, this message translates to:
  /// **'Scanning needs a real device camera — it is not tested on the emulator.'**
  String get scanNeedsDevice;

  /// No description provided for @productPhoto.
  ///
  /// In en, this message translates to:
  /// **'Product photo'**
  String get productPhoto;

  /// No description provided for @addPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get addPhoto;

  /// No description provided for @changePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get changePhoto;

  /// No description provided for @removePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get removePhoto;

  /// No description provided for @chooseGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get chooseGallery;

  /// No description provided for @takePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhoto;

  /// No description provided for @imagePickerError.
  ///
  /// In en, this message translates to:
  /// **'Could not pick a photo'**
  String get imagePickerError;

  /// No description provided for @loadDemoData.
  ///
  /// In en, this message translates to:
  /// **'Load demo data'**
  String get loadDemoData;

  /// No description provided for @loadDemoDataHint.
  ///
  /// In en, this message translates to:
  /// **'Adds sample products, customers and sales for practice. Only works when the database is empty.'**
  String get loadDemoDataHint;

  /// No description provided for @demoDataLoaded.
  ///
  /// In en, this message translates to:
  /// **'Demo data loaded'**
  String get demoDataLoaded;

  /// No description provided for @demoDataNotEmpty.
  ///
  /// In en, this message translates to:
  /// **'Demo data needs an empty database'**
  String get demoDataNotEmpty;

  /// No description provided for @demoDataConfirm.
  ///
  /// In en, this message translates to:
  /// **'Load sample products, customers and sales?'**
  String get demoDataConfirm;

  /// No description provided for @emptyProductsTitle.
  ///
  /// In en, this message translates to:
  /// **'No products yet'**
  String get emptyProductsTitle;

  /// No description provided for @emptyProductsHint.
  ///
  /// In en, this message translates to:
  /// **'Add your first product or service to start selling.'**
  String get emptyProductsHint;

  /// No description provided for @addFirstProduct.
  ///
  /// In en, this message translates to:
  /// **'Add your first product'**
  String get addFirstProduct;

  /// No description provided for @emptyReceiptsTitle.
  ///
  /// In en, this message translates to:
  /// **'No receipts yet'**
  String get emptyReceiptsTitle;

  /// No description provided for @emptyReceiptsHint.
  ///
  /// In en, this message translates to:
  /// **'Your first sale will appear here.'**
  String get emptyReceiptsHint;

  /// No description provided for @emptyCustomersTitle.
  ///
  /// In en, this message translates to:
  /// **'No customers yet'**
  String get emptyCustomersTitle;

  /// No description provided for @emptyCustomersHint.
  ///
  /// In en, this message translates to:
  /// **'Customers you add will appear here.'**
  String get emptyCustomersHint;

  /// No description provided for @pdfPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Receipt preview'**
  String get pdfPreviewTitle;

  /// No description provided for @pdfSaved.
  ///
  /// In en, this message translates to:
  /// **'PDF saved'**
  String get pdfSaved;

  /// No description provided for @servedByName.
  ///
  /// In en, this message translates to:
  /// **'Served by {name}'**
  String servedByName(String name);

  /// No description provided for @a4Layout.
  ///
  /// In en, this message translates to:
  /// **'A4'**
  String get a4Layout;

  /// No description provided for @thermalLayout.
  ///
  /// In en, this message translates to:
  /// **'Thermal'**
  String get thermalLayout;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @invalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount'**
  String get invalidAmount;

  /// No description provided for @startSelling.
  ///
  /// In en, this message translates to:
  /// **'Start selling'**
  String get startSelling;

  /// No description provided for @productLabel.
  ///
  /// In en, this message translates to:
  /// **'Product'**
  String get productLabel;

  /// No description provided for @createProduct.
  ///
  /// In en, this message translates to:
  /// **'Create product'**
  String get createProduct;

  /// No description provided for @removeDemoData.
  ///
  /// In en, this message translates to:
  /// **'Remove demo data'**
  String get removeDemoData;

  /// No description provided for @removeDemoDataHint.
  ///
  /// In en, this message translates to:
  /// **'Deletes sample products, customers and sales only. Your real records are never touched.'**
  String get removeDemoDataHint;

  /// No description provided for @removeDemoDataConfirm.
  ///
  /// In en, this message translates to:
  /// **'This will delete {products} sample products, {customers} sample customers and {sales} sample sales. Back up first (Settings → Data → Back up now) — removal cannot be undone. Your real records are not touched.'**
  String removeDemoDataConfirm(int products, int customers, int sales);

  /// No description provided for @demoDataRemoved.
  ///
  /// In en, this message translates to:
  /// **'Demo data removed: {products} products, {customers} customers, {sales} sales.'**
  String demoDataRemoved(int products, int customers, int sales);

  /// No description provided for @scanPrinters.
  ///
  /// In en, this message translates to:
  /// **'Scan for printers'**
  String get scanPrinters;

  /// No description provided for @scanningPrinters.
  ///
  /// In en, this message translates to:
  /// **'Scanning for printers…'**
  String get scanningPrinters;

  /// No description provided for @noPrintersFound.
  ///
  /// In en, this message translates to:
  /// **'No printers found. Check Bluetooth is on and the printer is switched on.'**
  String get noPrintersFound;

  /// No description provided for @bluetoothPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth permission is off. Allow Bluetooth in the phone settings to find printers.'**
  String get bluetoothPermissionDenied;

  /// No description provided for @printerConnected.
  ///
  /// In en, this message translates to:
  /// **'Printer connected'**
  String get printerConnected;

  /// No description provided for @printerDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Printer disconnected'**
  String get printerDisconnected;

  /// No description provided for @printerConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to that printer'**
  String get printerConnectFailed;

  /// No description provided for @noPrinterSelected.
  ///
  /// In en, this message translates to:
  /// **'No printer selected'**
  String get noPrinterSelected;

  /// No description provided for @testPrintSent.
  ///
  /// In en, this message translates to:
  /// **'Test print sent'**
  String get testPrintSent;

  /// No description provided for @testPrintFailed.
  ///
  /// In en, this message translates to:
  /// **'Test print failed'**
  String get testPrintFailed;

  /// No description provided for @printFailedDetail.
  ///
  /// In en, this message translates to:
  /// **'Printing failed. Check the printer is on and still connected, then try again.'**
  String get printFailedDetail;

  /// No description provided for @iosBluetoothNote.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth printing is Android-only (iPhones cannot use non-MFi Bluetooth printers). Receipts still save as PDF.'**
  String get iosBluetoothNote;

  /// No description provided for @businessTypeHalmashauri.
  ///
  /// In en, this message translates to:
  /// **'Halmashauri (Council)'**
  String get businessTypeHalmashauri;

  /// No description provided for @receiptTitleHalmashauri.
  ///
  /// In en, this message translates to:
  /// **'STAKABADHI YA MALIPO'**
  String get receiptTitleHalmashauri;

  /// No description provided for @kumbNoLabel.
  ///
  /// In en, this message translates to:
  /// **'Kumb. Na.'**
  String get kumbNoLabel;

  /// No description provided for @naLabel.
  ///
  /// In en, this message translates to:
  /// **'Na.'**
  String get naLabel;

  /// No description provided for @tareheLabel.
  ///
  /// In en, this message translates to:
  /// **'Tarehe'**
  String get tareheLabel;

  /// No description provided for @maelezoLabel.
  ///
  /// In en, this message translates to:
  /// **'Maelezo'**
  String get maelezoLabel;

  /// No description provided for @kiasiTzsLabel.
  ///
  /// In en, this message translates to:
  /// **'Kiasi (TZS)'**
  String get kiasiTzsLabel;

  /// No description provided for @numberLabel.
  ///
  /// In en, this message translates to:
  /// **'Number'**
  String get numberLabel;

  /// No description provided for @kiwangoLabel.
  ///
  /// In en, this message translates to:
  /// **'Kiwango'**
  String get kiwangoLabel;

  /// No description provided for @kiasiLabel.
  ///
  /// In en, this message translates to:
  /// **'Kiasi'**
  String get kiasiLabel;

  /// No description provided for @jumlaLabel.
  ///
  /// In en, this message translates to:
  /// **'JUMLA'**
  String get jumlaLabel;

  /// No description provided for @mpokeaFedha.
  ///
  /// In en, this message translates to:
  /// **'Mpokea Fedha'**
  String get mpokeaFedha;

  /// No description provided for @mlipaji.
  ///
  /// In en, this message translates to:
  /// **'Mlipaji'**
  String get mlipaji;

  /// No description provided for @receiptFooterHalmashauri.
  ///
  /// In en, this message translates to:
  /// **'*** MWISHO WA STAKABADHI ***'**
  String get receiptFooterHalmashauri;

  /// No description provided for @partiesRequired.
  ///
  /// In en, this message translates to:
  /// **'Mpokea Fedha and Mlipaji are required for a Halmashauri receipt.'**
  String get partiesRequired;

  /// No description provided for @receivedByRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the receiver\'s name'**
  String get receivedByRequired;

  /// No description provided for @payerRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the payer\'s name'**
  String get payerRequired;

  /// No description provided for @partyHint.
  ///
  /// In en, this message translates to:
  /// **'Type to see saved names'**
  String get partyHint;

  /// No description provided for @receiptTemplateLabel.
  ///
  /// In en, this message translates to:
  /// **'Receipt template'**
  String get receiptTemplateLabel;

  /// No description provided for @receiptTemplateStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get receiptTemplateStandard;

  /// No description provided for @receiptTemplateHalmashauri.
  ///
  /// In en, this message translates to:
  /// **'Halmashauri'**
  String get receiptTemplateHalmashauri;

  /// No description provided for @receiptTemplateHint.
  ///
  /// In en, this message translates to:
  /// **'Historical receipts keep the template they were issued with.'**
  String get receiptTemplateHint;

  /// No description provided for @kumbEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Kumb. Na.'**
  String get kumbEditTitle;

  /// No description provided for @kumbSuffixLabel.
  ///
  /// In en, this message translates to:
  /// **'Last digits'**
  String get kumbSuffixLabel;

  /// No description provided for @kumbAutomaticNext.
  ///
  /// In en, this message translates to:
  /// **'Automatic next: {kumb}'**
  String kumbAutomaticNext(String kumb);

  /// No description provided for @kumbUseAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Use automatic'**
  String get kumbUseAutomatic;

  /// No description provided for @kumbInvalidSuffix.
  ///
  /// In en, this message translates to:
  /// **'Enter up to 10 digits'**
  String get kumbInvalidSuffix;

  /// No description provided for @kumbNoInUse.
  ///
  /// In en, this message translates to:
  /// **'This Kumb. Na. number is already used. Enter a different number.'**
  String get kumbNoInUse;

  /// No description provided for @kumbManualConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Use this Kumb. Na. manually?'**
  String get kumbManualConfirmTitle;

  /// No description provided for @kumbManualConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'The receipt will use {kumb}. Automatic numbering will continue after it. This cannot be changed after saving.'**
  String kumbManualConfirmBody(String kumb);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'sw'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'sw':
      return AppLocalizationsSw();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
