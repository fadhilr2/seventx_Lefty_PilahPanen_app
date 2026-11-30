import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_id.dart';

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

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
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
  static const List<Locale> supportedLocales = <Locale>[Locale('id')];

  /// No description provided for @appTitle.
  ///
  /// In id, this message translates to:
  /// **'PilahPanen'**
  String get appTitle;

  /// No description provided for @loading.
  ///
  /// In id, this message translates to:
  /// **'Memuat model…'**
  String get loading;

  /// No description provided for @loadError.
  ///
  /// In id, this message translates to:
  /// **'Model gagal dimuat: {error}'**
  String loadError(String error);

  /// No description provided for @onboardingTitle1.
  ///
  /// In id, this message translates to:
  /// **'Satu buah'**
  String get onboardingTitle1;

  /// No description provided for @onboardingBody1.
  ///
  /// In id, this message translates to:
  /// **'Foto satu stroberi saja per foto.'**
  String get onboardingBody1;

  /// No description provided for @onboardingTitle2.
  ///
  /// In id, this message translates to:
  /// **'Alas polos dan terang'**
  String get onboardingTitle2;

  /// No description provided for @onboardingBody2.
  ///
  /// In id, this message translates to:
  /// **'Letakkan stroberi di alas polos yang terang, misalnya nampan, talenan, atau kertas. Simpan satu alas di tempat menyortir dan pakai terus. Jika bayangan Anda menutupi alas, nyalakan senter.'**
  String get onboardingBody2;

  /// No description provided for @onboardingTitle3.
  ///
  /// In id, this message translates to:
  /// **'Penuhi bingkai'**
  String get onboardingTitle3;

  /// No description provided for @onboardingBody3.
  ///
  /// In id, this message translates to:
  /// **'Dekatkan kamera sampai stroberi memenuhi bingkai kotak di layar.'**
  String get onboardingBody3;

  /// No description provided for @onboardingNext.
  ///
  /// In id, this message translates to:
  /// **'Lanjut'**
  String get onboardingNext;

  /// No description provided for @onboardingStart.
  ///
  /// In id, this message translates to:
  /// **'Mulai'**
  String get onboardingStart;

  /// No description provided for @guide.
  ///
  /// In id, this message translates to:
  /// **'Panduan'**
  String get guide;

  /// No description provided for @homeTitle.
  ///
  /// In id, this message translates to:
  /// **'PilahPanen'**
  String get homeTitle;

  /// No description provided for @homeCamera.
  ///
  /// In id, this message translates to:
  /// **'Foto'**
  String get homeCamera;

  /// No description provided for @homeGallery.
  ///
  /// In id, this message translates to:
  /// **'Galeri'**
  String get homeGallery;

  /// No description provided for @settings.
  ///
  /// In id, this message translates to:
  /// **'Pengaturan'**
  String get settings;

  /// No description provided for @captureHint.
  ///
  /// In id, this message translates to:
  /// **'Satu buah atau nampan, dari dekat'**
  String get captureHint;

  /// No description provided for @captureNoCamera.
  ///
  /// In id, this message translates to:
  /// **'Kamera tidak tersedia di perangkat ini.'**
  String get captureNoCamera;

  /// No description provided for @capturePermissionDenied.
  ///
  /// In id, this message translates to:
  /// **'Izin kamera ditolak. Buka Pengaturan HP → Aplikasi → PilahPanen → Izin, lalu izinkan Kamera.'**
  String get capturePermissionDenied;

  /// No description provided for @captureRetry.
  ///
  /// In id, this message translates to:
  /// **'Coba lagi'**
  String get captureRetry;

  /// No description provided for @captureTorchOn.
  ///
  /// In id, this message translates to:
  /// **'Nyalakan senter'**
  String get captureTorchOn;

  /// No description provided for @captureTorchOff.
  ///
  /// In id, this message translates to:
  /// **'Matikan senter'**
  String get captureTorchOff;

  /// No description provided for @captureTorchUnavailable.
  ///
  /// In id, this message translates to:
  /// **'Senter tidak tersedia di HP ini.'**
  String get captureTorchUnavailable;

  /// No description provided for @captureError.
  ///
  /// In id, this message translates to:
  /// **'Kamera bermasalah: {error}'**
  String captureError(String error);

  /// No description provided for @modeSingle.
  ///
  /// In id, this message translates to:
  /// **'Satu'**
  String get modeSingle;

  /// No description provided for @modeTray.
  ///
  /// In id, this message translates to:
  /// **'Nampan'**
  String get modeTray;

  /// No description provided for @modePhoto.
  ///
  /// In id, this message translates to:
  /// **'Foto'**
  String get modePhoto;

  /// No description provided for @modeTrayHint.
  ///
  /// In id, this message translates to:
  /// **'Banyak buah, hasil langsung di layar'**
  String get modeTrayHint;

  /// No description provided for @modeSingleHint.
  ///
  /// In id, this message translates to:
  /// **'Satu buah, hasil langsung di layar'**
  String get modeSingleHint;

  /// No description provided for @modePhotoHint.
  ///
  /// In id, this message translates to:
  /// **'Foto satu buah atau nampan, hasil lengkap'**
  String get modePhotoHint;

  /// No description provided for @liveTake.
  ///
  /// In id, this message translates to:
  /// **'Ambil'**
  String get liveTake;

  /// No description provided for @liveAim.
  ///
  /// In id, this message translates to:
  /// **'Arahkan ke satu buah'**
  String get liveAim;

  /// No description provided for @resultTitle.
  ///
  /// In id, this message translates to:
  /// **'Hasil'**
  String get resultTitle;

  /// No description provided for @resultGrading.
  ///
  /// In id, this message translates to:
  /// **'Menilai…'**
  String get resultGrading;

  /// No description provided for @resultError.
  ///
  /// In id, this message translates to:
  /// **'Foto tidak bisa dinilai: {error}'**
  String resultError(String error);

  /// No description provided for @verdictGood.
  ///
  /// In id, this message translates to:
  /// **'Bagus'**
  String get verdictGood;

  /// No description provided for @verdictDamaged.
  ///
  /// In id, this message translates to:
  /// **'Rusak'**
  String get verdictDamaged;

  /// No description provided for @confidenceVeryLikely.
  ///
  /// In id, this message translates to:
  /// **'Sangat mungkin'**
  String get confidenceVeryLikely;

  /// No description provided for @confidenceLikely.
  ///
  /// In id, this message translates to:
  /// **'Mungkin'**
  String get confidenceLikely;

  /// No description provided for @adviceGood.
  ///
  /// In id, this message translates to:
  /// **'Layak dijual segar.'**
  String get adviceGood;

  /// No description provided for @adviceDamaged.
  ///
  /// In id, this message translates to:
  /// **'Pisahkan: olah (selai, jus) atau jadikan kompos.'**
  String get adviceDamaged;

  /// No description provided for @outcomeNoBerry.
  ///
  /// In id, this message translates to:
  /// **'Stroberi tidak terlihat'**
  String get outcomeNoBerry;

  /// No description provided for @outcomeNoBerryHint.
  ///
  /// In id, this message translates to:
  /// **'Ulangi di alas polos dan terang, satu buah, memenuhi bingkai.'**
  String get outcomeNoBerryHint;

  /// No description provided for @outcomeBusyBackground.
  ///
  /// In id, this message translates to:
  /// **'Alas tidak polos'**
  String get outcomeBusyBackground;

  /// No description provided for @outcomeBusyBackgroundHint.
  ///
  /// In id, this message translates to:
  /// **'Letakkan satu buah di alas polos dan terang (mis. nampan, talenan, atau kertas), lalu foto ulang.'**
  String get outcomeBusyBackgroundHint;

  /// No description provided for @outcomeNotStrawberry.
  ///
  /// In id, this message translates to:
  /// **'Bukan stroberi?'**
  String get outcomeNotStrawberry;

  /// No description provided for @outcomeNotStrawberryHint.
  ///
  /// In id, this message translates to:
  /// **'Ini tidak terlihat seperti stroberi. Letakkan satu stroberi di alas polos dan terang, lalu foto ulang.'**
  String get outcomeNotStrawberryHint;

  /// No description provided for @outcomeTooDark.
  ///
  /// In id, this message translates to:
  /// **'Foto terlalu gelap'**
  String get outcomeTooDark;

  /// No description provided for @outcomeTooDarkHint.
  ///
  /// In id, this message translates to:
  /// **'Pindah ke tempat yang lebih terang, lalu foto ulang.'**
  String get outcomeTooDarkHint;

  /// No description provided for @outcomeBlurry.
  ///
  /// In id, this message translates to:
  /// **'Foto buram'**
  String get outcomeBlurry;

  /// No description provided for @outcomeBlurryHint.
  ///
  /// In id, this message translates to:
  /// **'Pegang HP dengan tenang dan ketuk layar untuk fokus, lalu foto ulang.'**
  String get outcomeBlurryHint;

  /// No description provided for @outcomeUnsure.
  ///
  /// In id, this message translates to:
  /// **'Belum yakin'**
  String get outcomeUnsure;

  /// No description provided for @outcomeUnsureHint.
  ///
  /// In id, this message translates to:
  /// **'Letakkan stroberi di alas polos dan terang, lalu foto ulang dari dekat sampai buahnya memenuhi bingkai.'**
  String get outcomeUnsureHint;

  /// No description provided for @gradeAnyway.
  ///
  /// In id, this message translates to:
  /// **'Tetap nilai'**
  String get gradeAnyway;

  /// No description provided for @cropPreview.
  ///
  /// In id, this message translates to:
  /// **'Bagian yang dinilai'**
  String get cropPreview;

  /// No description provided for @buttonNext.
  ///
  /// In id, this message translates to:
  /// **'Berikutnya'**
  String get buttonNext;

  /// No description provided for @buttonRetake.
  ///
  /// In id, this message translates to:
  /// **'Ulangi'**
  String get buttonRetake;

  /// No description provided for @buttonWrong.
  ///
  /// In id, this message translates to:
  /// **'Salah?'**
  String get buttonWrong;

  /// No description provided for @correctionTitle.
  ///
  /// In id, this message translates to:
  /// **'Seharusnya:'**
  String get correctionTitle;

  /// No description provided for @correctionNotStrawberry.
  ///
  /// In id, this message translates to:
  /// **'Bukan stroberi'**
  String get correctionNotStrawberry;

  /// No description provided for @correctionSaved.
  ///
  /// In id, this message translates to:
  /// **'Tersimpan. Terima kasih!'**
  String get correctionSaved;

  /// No description provided for @homeBatch.
  ///
  /// In id, this message translates to:
  /// **'Banyak foto'**
  String get homeBatch;

  /// No description provided for @homeSessionTitle.
  ///
  /// In id, this message translates to:
  /// **'Sesi ini'**
  String get homeSessionTitle;

  /// No description provided for @homeSessionEmpty.
  ///
  /// In id, this message translates to:
  /// **'Belum ada buah dinilai.'**
  String get homeSessionEmpty;

  /// No description provided for @homeSessionHint.
  ///
  /// In id, this message translates to:
  /// **'Foto buah, lalu tekan Berikutnya.'**
  String get homeSessionHint;

  /// No description provided for @homeSessionGain.
  ///
  /// In id, this message translates to:
  /// **'+{amount} karena disortir'**
  String homeSessionGain(String amount);

  /// No description provided for @sessionBar.
  ///
  /// In id, this message translates to:
  /// **'Sesi: {good} bagus · {damaged} rusak · {unsure} belum yakin'**
  String sessionBar(int good, int damaged, int unsure);

  /// No description provided for @sessionAdded.
  ///
  /// In id, this message translates to:
  /// **'Ditambahkan ke sesi: {what}'**
  String sessionAdded(String what);

  /// No description provided for @summaryTitle.
  ///
  /// In id, this message translates to:
  /// **'Ringkasan sesi'**
  String get summaryTitle;

  /// No description provided for @summaryEmpty.
  ///
  /// In id, this message translates to:
  /// **'Belum ada buah di sesi ini. Foto stroberi, lalu tekan Berikutnya.'**
  String get summaryEmpty;

  /// No description provided for @summaryAdviceGood.
  ///
  /// In id, this message translates to:
  /// **'jual segar'**
  String get summaryAdviceGood;

  /// No description provided for @summaryAdviceDamaged.
  ///
  /// In id, this message translates to:
  /// **'olah (selai, jus) atau jadikan kompos'**
  String get summaryAdviceDamaged;

  /// No description provided for @summaryAdviceUnsure.
  ///
  /// In id, this message translates to:
  /// **'foto ulang'**
  String get summaryAdviceUnsure;

  /// No description provided for @summaryKgNote.
  ///
  /// In id, this message translates to:
  /// **'Berat adalah perkiraan: jumlah buah × {grams} g per buah. Ubah di Pengaturan.'**
  String summaryKgNote(String grams);

  /// No description provided for @summaryRevenueTitle.
  ///
  /// In id, this message translates to:
  /// **'Perkiraan pendapatan'**
  String get summaryRevenueTitle;

  /// No description provided for @summarySorted.
  ///
  /// In id, this message translates to:
  /// **'Jika disortir'**
  String get summarySorted;

  /// No description provided for @summaryUnsorted.
  ///
  /// In id, this message translates to:
  /// **'Jika dijual campur (harga olahan)'**
  String get summaryUnsorted;

  /// No description provided for @summaryGain.
  ///
  /// In id, this message translates to:
  /// **'Tambahan karena disortir'**
  String get summaryGain;

  /// No description provided for @summaryGainPerKg.
  ///
  /// In id, this message translates to:
  /// **'+{amount} per kg karena disortir'**
  String summaryGainPerKg(String amount);

  /// No description provided for @summaryPricesMissing.
  ///
  /// In id, this message translates to:
  /// **'Isi harga jual untuk melihat perkiraan pendapatan.'**
  String get summaryPricesMissing;

  /// No description provided for @summaryPricesButton.
  ///
  /// In id, this message translates to:
  /// **'Isi harga'**
  String get summaryPricesButton;

  /// No description provided for @summaryAssumptions.
  ///
  /// In id, this message translates to:
  /// **'Harga segar {fresh}/kg · olahan {process}/kg · {grams} g/buah'**
  String summaryAssumptions(String fresh, String process, String grams);

  /// No description provided for @summaryEdit.
  ///
  /// In id, this message translates to:
  /// **'Ubah'**
  String get summaryEdit;

  /// No description provided for @summaryEditTooltip.
  ///
  /// In id, this message translates to:
  /// **'Ubah harga dan berat'**
  String get summaryEditTooltip;

  /// No description provided for @summaryNewSession.
  ///
  /// In id, this message translates to:
  /// **'Sesi baru'**
  String get summaryNewSession;

  /// No description provided for @summaryNewSessionConfirm.
  ///
  /// In id, this message translates to:
  /// **'Mulai sesi baru? Hitungan sesi ini akan dihapus.'**
  String get summaryNewSessionConfirm;

  /// No description provided for @priceSheetTitle.
  ///
  /// In id, this message translates to:
  /// **'Harga jual per kg'**
  String get priceSheetTitle;

  /// No description provided for @priceSheetBody.
  ///
  /// In id, this message translates to:
  /// **'Isi harga dari pembeli Anda dan berat rata-rata satu buah. Bisa diubah kapan saja dari ringkasan sesi atau Pengaturan.'**
  String get priceSheetBody;

  /// No description provided for @priceFresh.
  ///
  /// In id, this message translates to:
  /// **'Harga jual segar (Rp/kg)'**
  String get priceFresh;

  /// No description provided for @priceProcess.
  ///
  /// In id, this message translates to:
  /// **'Harga olahan (Rp/kg)'**
  String get priceProcess;

  /// No description provided for @priceFreshHint.
  ///
  /// In id, this message translates to:
  /// **'contoh: 40.000'**
  String get priceFreshHint;

  /// No description provided for @priceProcessHint.
  ///
  /// In id, this message translates to:
  /// **'contoh: 10.000'**
  String get priceProcessHint;

  /// No description provided for @priceSave.
  ///
  /// In id, this message translates to:
  /// **'Simpan'**
  String get priceSave;

  /// No description provided for @priceSkip.
  ///
  /// In id, this message translates to:
  /// **'Lewati'**
  String get priceSkip;

  /// No description provided for @batchTitle.
  ///
  /// In id, this message translates to:
  /// **'Banyak foto'**
  String get batchTitle;

  /// No description provided for @batchProgress.
  ///
  /// In id, this message translates to:
  /// **'Menilai {done} / {total}'**
  String batchProgress(int done, int total);

  /// No description provided for @batchSkipped.
  ///
  /// In id, this message translates to:
  /// **'Tidak dihitung'**
  String get batchSkipped;

  /// No description provided for @batchAdd.
  ///
  /// In id, this message translates to:
  /// **'Tambah ke sesi'**
  String get batchAdd;

  /// No description provided for @batchAdded.
  ///
  /// In id, this message translates to:
  /// **'Sudah ditambahkan'**
  String get batchAdded;

  /// No description provided for @batchError.
  ///
  /// In id, this message translates to:
  /// **'Foto gagal dibaca'**
  String get batchError;

  /// No description provided for @settingsRevenueHeader.
  ///
  /// In id, this message translates to:
  /// **'Perkiraan pendapatan'**
  String get settingsRevenueHeader;

  /// No description provided for @settingsWeight.
  ///
  /// In id, this message translates to:
  /// **'Berat rata-rata per buah'**
  String get settingsWeight;

  /// No description provided for @settingsNotSet.
  ///
  /// In id, this message translates to:
  /// **'Belum diisi'**
  String get settingsNotSet;

  /// No description provided for @weightDialogTitle.
  ///
  /// In id, this message translates to:
  /// **'Berat rata-rata per buah (g)'**
  String get weightDialogTitle;

  /// No description provided for @settingsCorrections.
  ///
  /// In id, this message translates to:
  /// **'Koreksi tersimpan: {count}'**
  String settingsCorrections(int count);

  /// No description provided for @settingsExport.
  ///
  /// In id, this message translates to:
  /// **'Ekspor koreksi'**
  String get settingsExport;

  /// No description provided for @settingsExportHint.
  ///
  /// In id, this message translates to:
  /// **'Kirim foto dan catatan koreksi sebagai file zip.'**
  String get settingsExportHint;

  /// No description provided for @settingsExportEmpty.
  ///
  /// In id, this message translates to:
  /// **'Belum ada koreksi untuk diekspor.'**
  String get settingsExportEmpty;

  /// No description provided for @settingsClear.
  ///
  /// In id, this message translates to:
  /// **'Hapus koreksi'**
  String get settingsClear;

  /// No description provided for @settingsClearConfirm.
  ///
  /// In id, this message translates to:
  /// **'Hapus semua koreksi yang tersimpan?'**
  String get settingsClearConfirm;

  /// No description provided for @settingsCleared.
  ///
  /// In id, this message translates to:
  /// **'Koreksi dihapus.'**
  String get settingsCleared;

  /// No description provided for @settingsGuide.
  ///
  /// In id, this message translates to:
  /// **'Lihat panduan'**
  String get settingsGuide;

  /// No description provided for @cancel.
  ///
  /// In id, this message translates to:
  /// **'Batal'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In id, this message translates to:
  /// **'Hapus'**
  String get delete;

  /// No description provided for @captureTrayHint.
  ///
  /// In id, this message translates to:
  /// **'Foto dari atas, dari dekat. Semua buah masuk bingkai.'**
  String get captureTrayHint;

  /// No description provided for @trayTitle.
  ///
  /// In id, this message translates to:
  /// **'Hasil nampan'**
  String get trayTitle;

  /// No description provided for @trayGrading.
  ///
  /// In id, this message translates to:
  /// **'Mencari dan menilai buah…'**
  String get trayGrading;

  /// No description provided for @trayCount.
  ///
  /// In id, this message translates to:
  /// **'{count} stroberi'**
  String trayCount(int count);

  /// No description provided for @trayBreakdown.
  ///
  /// In id, this message translates to:
  /// **'{good} bagus · {damaged} rusak · {unsure} belum yakin'**
  String trayBreakdown(int good, int damaged, int unsure);

  /// No description provided for @trayDamagedShare.
  ///
  /// In id, this message translates to:
  /// **'{percent}% rusak'**
  String trayDamagedShare(int percent);

  /// No description provided for @trayCautious.
  ///
  /// In id, this message translates to:
  /// **'Mode nampan berhati-hati: periksa ulang buah yang ditandai rusak atau belum yakin.'**
  String get trayCautious;

  /// No description provided for @trayNoBerry.
  ///
  /// In id, this message translates to:
  /// **'Tidak ada stroberi ditemukan'**
  String get trayNoBerry;

  /// No description provided for @trayNoBerryHint.
  ///
  /// In id, this message translates to:
  /// **'Foto dari atas, di tempat terang, dengan alas polos. Semua buah masuk bingkai.'**
  String get trayNoBerryHint;

  /// No description provided for @trayTooDark.
  ///
  /// In id, this message translates to:
  /// **'Foto agak gelap: hasil bisa kurang tepat.'**
  String get trayTooDark;

  /// No description provided for @trayBerry.
  ///
  /// In id, this message translates to:
  /// **'Buah {n}'**
  String trayBerry(int n);

  /// No description provided for @trayRetake.
  ///
  /// In id, this message translates to:
  /// **'Foto lagi'**
  String get trayRetake;

  /// No description provided for @trayLiveCount.
  ///
  /// In id, this message translates to:
  /// **'{count} stroberi terlihat'**
  String trayLiveCount(int count);

  /// No description provided for @trayLiveAim.
  ///
  /// In id, this message translates to:
  /// **'Arahkan ke nampan, dari dekat'**
  String get trayLiveAim;

  /// No description provided for @trayLiveTooMany.
  ///
  /// In id, this message translates to:
  /// **'{count} stroberi: foto untuk menilai'**
  String trayLiveTooMany(int count);

  /// No description provided for @resultTryTray.
  ///
  /// In id, this message translates to:
  /// **'Coba mode Nampan'**
  String get resultTryTray;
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
      <String>['id'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'id':
      return AppLocalizationsId();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
