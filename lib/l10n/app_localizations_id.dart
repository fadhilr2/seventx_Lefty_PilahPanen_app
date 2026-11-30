// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Indonesian (`id`).
class AppLocalizationsId extends AppLocalizations {
  AppLocalizationsId([String locale = 'id']) : super(locale);

  @override
  String get appTitle => 'PilahPanen';

  @override
  String get loading => 'Memuat model…';

  @override
  String loadError(String error) {
    return 'Model gagal dimuat: $error';
  }

  @override
  String get onboardingTitle1 => 'Satu buah';

  @override
  String get onboardingBody1 => 'Foto satu stroberi saja per foto.';

  @override
  String get onboardingTitle2 => 'Alas polos dan terang';

  @override
  String get onboardingBody2 =>
      'Letakkan stroberi di alas polos yang terang, misalnya nampan, talenan, atau kertas. Simpan satu alas di tempat menyortir dan pakai terus. Jika bayangan Anda menutupi alas, nyalakan senter.';

  @override
  String get onboardingTitle3 => 'Penuhi bingkai';

  @override
  String get onboardingBody3 =>
      'Dekatkan kamera sampai stroberi memenuhi bingkai kotak di layar.';

  @override
  String get onboardingNext => 'Lanjut';

  @override
  String get onboardingStart => 'Mulai';

  @override
  String get guide => 'Panduan';

  @override
  String get homeTitle => 'PilahPanen';

  @override
  String get homeCamera => 'Foto';

  @override
  String get homeGallery => 'Galeri';

  @override
  String get settings => 'Pengaturan';

  @override
  String get captureHint => 'Satu buah atau nampan, dari dekat';

  @override
  String get captureNoCamera => 'Kamera tidak tersedia di perangkat ini.';

  @override
  String get capturePermissionDenied =>
      'Izin kamera ditolak. Buka Pengaturan HP → Aplikasi → PilahPanen → Izin, lalu izinkan Kamera.';

  @override
  String get captureRetry => 'Coba lagi';

  @override
  String get captureTorchOn => 'Nyalakan senter';

  @override
  String get captureTorchOff => 'Matikan senter';

  @override
  String get captureTorchUnavailable => 'Senter tidak tersedia di HP ini.';

  @override
  String captureError(String error) {
    return 'Kamera bermasalah: $error';
  }

  @override
  String get modeSingle => 'Satu';

  @override
  String get modeTray => 'Nampan';

  @override
  String get modePhoto => 'Foto';

  @override
  String get modeTrayHint => 'Banyak buah, hasil langsung di layar';

  @override
  String get modeSingleHint => 'Satu buah, hasil langsung di layar';

  @override
  String get modePhotoHint => 'Foto satu buah atau nampan, hasil lengkap';

  @override
  String get liveTake => 'Ambil';

  @override
  String get liveAim => 'Arahkan ke satu buah';

  @override
  String get resultTitle => 'Hasil';

  @override
  String get resultGrading => 'Menilai…';

  @override
  String resultError(String error) {
    return 'Foto tidak bisa dinilai: $error';
  }

  @override
  String get verdictGood => 'Bagus';

  @override
  String get verdictDamaged => 'Rusak';

  @override
  String get confidenceVeryLikely => 'Sangat mungkin';

  @override
  String get confidenceLikely => 'Mungkin';

  @override
  String get adviceGood => 'Layak dijual segar.';

  @override
  String get adviceDamaged =>
      'Pisahkan: olah (selai, jus) atau jadikan kompos.';

  @override
  String get outcomeNoBerry => 'Stroberi tidak terlihat';

  @override
  String get outcomeNoBerryHint =>
      'Ulangi di alas polos dan terang, satu buah, memenuhi bingkai.';

  @override
  String get outcomeBusyBackground => 'Alas tidak polos';

  @override
  String get outcomeBusyBackgroundHint =>
      'Letakkan satu buah di alas polos dan terang (mis. nampan, talenan, atau kertas), lalu foto ulang.';

  @override
  String get outcomeNotStrawberry => 'Bukan stroberi?';

  @override
  String get outcomeNotStrawberryHint =>
      'Ini tidak terlihat seperti stroberi. Letakkan satu stroberi di alas polos dan terang, lalu foto ulang.';

  @override
  String get outcomeTooDark => 'Foto terlalu gelap';

  @override
  String get outcomeTooDarkHint =>
      'Pindah ke tempat yang lebih terang, lalu foto ulang.';

  @override
  String get outcomeBlurry => 'Foto buram';

  @override
  String get outcomeBlurryHint =>
      'Pegang HP dengan tenang dan ketuk layar untuk fokus, lalu foto ulang.';

  @override
  String get outcomeUnsure => 'Belum yakin';

  @override
  String get outcomeUnsureHint =>
      'Letakkan stroberi di alas polos dan terang, lalu foto ulang dari dekat sampai buahnya memenuhi bingkai.';

  @override
  String get gradeAnyway => 'Tetap nilai';

  @override
  String get cropPreview => 'Bagian yang dinilai';

  @override
  String get buttonNext => 'Berikutnya';

  @override
  String get buttonRetake => 'Ulangi';

  @override
  String get buttonWrong => 'Salah?';

  @override
  String get correctionTitle => 'Seharusnya:';

  @override
  String get correctionNotStrawberry => 'Bukan stroberi';

  @override
  String get correctionSaved => 'Tersimpan. Terima kasih!';

  @override
  String get homeBatch => 'Banyak foto';

  @override
  String get homeSessionTitle => 'Sesi ini';

  @override
  String get homeSessionEmpty => 'Belum ada buah dinilai.';

  @override
  String get homeSessionHint => 'Foto buah, lalu tekan Berikutnya.';

  @override
  String homeSessionGain(String amount) {
    return '+$amount karena disortir';
  }

  @override
  String sessionBar(int good, int damaged, int unsure) {
    return 'Sesi: $good bagus · $damaged rusak · $unsure belum yakin';
  }

  @override
  String sessionAdded(String what) {
    return 'Ditambahkan ke sesi: $what';
  }

  @override
  String get summaryTitle => 'Ringkasan sesi';

  @override
  String get summaryEmpty =>
      'Belum ada buah di sesi ini. Foto stroberi, lalu tekan Berikutnya.';

  @override
  String get summaryAdviceGood => 'jual segar';

  @override
  String get summaryAdviceDamaged => 'olah (selai, jus) atau jadikan kompos';

  @override
  String get summaryAdviceUnsure => 'foto ulang';

  @override
  String summaryKgNote(String grams) {
    return 'Berat adalah perkiraan: jumlah buah × $grams g per buah. Ubah di Pengaturan.';
  }

  @override
  String get summaryRevenueTitle => 'Perkiraan pendapatan';

  @override
  String get summarySorted => 'Jika disortir';

  @override
  String get summaryUnsorted => 'Jika dijual campur (harga olahan)';

  @override
  String get summaryGain => 'Tambahan karena disortir';

  @override
  String summaryGainPerKg(String amount) {
    return '+$amount per kg karena disortir';
  }

  @override
  String get summaryPricesMissing =>
      'Isi harga jual untuk melihat perkiraan pendapatan.';

  @override
  String get summaryPricesButton => 'Isi harga';

  @override
  String summaryAssumptions(String fresh, String process, String grams) {
    return 'Harga segar $fresh/kg · olahan $process/kg · $grams g/buah';
  }

  @override
  String get summaryEdit => 'Ubah';

  @override
  String get summaryEditTooltip => 'Ubah harga dan berat';

  @override
  String get summaryNewSession => 'Sesi baru';

  @override
  String get summaryNewSessionConfirm =>
      'Mulai sesi baru? Hitungan sesi ini akan dihapus.';

  @override
  String get priceSheetTitle => 'Harga jual per kg';

  @override
  String get priceSheetBody =>
      'Isi harga dari pembeli Anda dan berat rata-rata satu buah. Bisa diubah kapan saja dari ringkasan sesi atau Pengaturan.';

  @override
  String get priceFresh => 'Harga jual segar (Rp/kg)';

  @override
  String get priceProcess => 'Harga olahan (Rp/kg)';

  @override
  String get priceFreshHint => 'contoh: 40.000';

  @override
  String get priceProcessHint => 'contoh: 10.000';

  @override
  String get priceSave => 'Simpan';

  @override
  String get priceSkip => 'Lewati';

  @override
  String get batchTitle => 'Banyak foto';

  @override
  String batchProgress(int done, int total) {
    return 'Menilai $done / $total';
  }

  @override
  String get batchSkipped => 'Tidak dihitung';

  @override
  String get batchAdd => 'Tambah ke sesi';

  @override
  String get batchAdded => 'Sudah ditambahkan';

  @override
  String get batchError => 'Foto gagal dibaca';

  @override
  String get settingsRevenueHeader => 'Perkiraan pendapatan';

  @override
  String get settingsWeight => 'Berat rata-rata per buah';

  @override
  String get settingsNotSet => 'Belum diisi';

  @override
  String get weightDialogTitle => 'Berat rata-rata per buah (g)';

  @override
  String settingsCorrections(int count) {
    return 'Koreksi tersimpan: $count';
  }

  @override
  String get settingsExport => 'Ekspor koreksi';

  @override
  String get settingsExportHint =>
      'Kirim foto dan catatan koreksi sebagai file zip.';

  @override
  String get settingsExportEmpty => 'Belum ada koreksi untuk diekspor.';

  @override
  String get settingsClear => 'Hapus koreksi';

  @override
  String get settingsClearConfirm => 'Hapus semua koreksi yang tersimpan?';

  @override
  String get settingsCleared => 'Koreksi dihapus.';

  @override
  String get settingsGuide => 'Lihat panduan';

  @override
  String get cancel => 'Batal';

  @override
  String get delete => 'Hapus';

  @override
  String get captureTrayHint =>
      'Foto dari atas, dari dekat. Semua buah masuk bingkai.';

  @override
  String get trayTitle => 'Hasil nampan';

  @override
  String get trayGrading => 'Mencari dan menilai buah…';

  @override
  String trayCount(int count) {
    return '$count stroberi';
  }

  @override
  String trayBreakdown(int good, int damaged, int unsure) {
    return '$good bagus · $damaged rusak · $unsure belum yakin';
  }

  @override
  String trayDamagedShare(int percent) {
    return '$percent% rusak';
  }

  @override
  String get trayCautious =>
      'Mode nampan berhati-hati: periksa ulang buah yang ditandai rusak atau belum yakin.';

  @override
  String get trayNoBerry => 'Tidak ada stroberi ditemukan';

  @override
  String get trayNoBerryHint =>
      'Foto dari atas, di tempat terang, dengan alas polos. Semua buah masuk bingkai.';

  @override
  String get trayTooDark => 'Foto agak gelap: hasil bisa kurang tepat.';

  @override
  String trayBerry(int n) {
    return 'Buah $n';
  }

  @override
  String get trayRetake => 'Foto lagi';

  @override
  String trayLiveCount(int count) {
    return '$count stroberi terlihat';
  }

  @override
  String get trayLiveAim => 'Arahkan ke nampan, dari dekat';

  @override
  String trayLiveTooMany(int count) {
    return '$count stroberi: foto untuk menilai';
  }

  @override
  String get resultTryTray => 'Coba mode Nampan';
}
