// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Indonesian (`id`).
class AppLocalizationsId extends AppLocalizations {
  AppLocalizationsId([String locale = 'id']) : super(locale);

  @override
  String get appTitle => 'Penilai Stroberi';

  @override
  String get loading => 'Memuat model…';

  @override
  String loadError(String error) {
    return 'Model gagal dimuat: $error';
  }

  @override
  String get onboardingTitle1 => 'Satu buah';

  @override
  String get onboardingBody1 =>
      'Foto satu stroberi saja per foto. Tumpukan atau nampan belum bisa dinilai.';

  @override
  String get onboardingTitle2 => 'Alas polos dan terang';

  @override
  String get onboardingBody2 =>
      'Letakkan stroberi di atas alas polos berwarna terang, misalnya kertas putih, di tempat yang cukup terang.';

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
  String get homeTitle => 'Penilai Stroberi';

  @override
  String get homeSubtitle =>
      'Foto satu stroberi untuk menilai apakah bagus atau rusak.';

  @override
  String get homeCamera => 'Foto';

  @override
  String get homeGallery => 'Galeri';

  @override
  String get settings => 'Pengaturan';

  @override
  String get captureHint => 'Satu buah, penuhi bingkai';

  @override
  String get captureNoCamera => 'Kamera tidak tersedia di perangkat ini.';

  @override
  String get capturePermissionDenied =>
      'Izin kamera ditolak. Buka Pengaturan HP → Aplikasi → Penilai Stroberi → Izin, lalu izinkan Kamera.';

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
      'Letakkan satu buah di alas polos dan terang (mis. kertas putih), lalu foto ulang.';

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
}
