// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Malay (`ms`).
class AppLocalizationsMs extends AppLocalizations {
  AppLocalizationsMs([String locale = 'ms']) : super(locale);

  @override
  String get appTitle => 'ResQFlood';

  @override
  String get welcomeTagline => 'Bantuan banjir apabila anda memerlukannya';

  @override
  String get signUp => 'Daftar';

  @override
  String get signIn => 'Log Masuk';

  @override
  String get profileTitle => 'Profil';

  @override
  String get profileBasicInfoTitle => 'Maklumat asas';

  @override
  String get profileFullNameLabel => 'Nama penuh';

  @override
  String get profilePhoneLabel => 'Nombor telefon';

  @override
  String get profilePhoneHint => 'cth. 012-345 6789';

  @override
  String get profilePhoneNote =>
      'Pasukan penyelamat menggunakan nombor ini untuk menghubungi anda. Nombor log masuk anda tidak berubah.';

  @override
  String get profileAddressLabel => 'Alamat rumah';

  @override
  String get profileLanguageLabel => 'Bahasa';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageMalay => 'Bahasa Melayu';

  @override
  String get profileLanguageChanged =>
      'Bahasa ditukar. Tekan Simpan Profil untuk menyimpannya dalam akaun anda.';

  @override
  String get profileLanguageStoreFailed =>
      'Bahasa tidak dapat disimpan dalam telefon ini. Sila cuba lagi.';

  @override
  String get profileSaveButton => 'Simpan Profil';

  @override
  String get profileSaving => 'Menyimpan...';

  @override
  String get profileSaveSuccess => 'Profil berjaya disimpan.';

  @override
  String get profileSaveError =>
      'Profil tidak dapat disimpan. Semak sambungan anda dan cuba lagi.';

  @override
  String get profileLoadError =>
      'Profil tidak dapat dimuatkan. Semak sambungan anda dan cuba lagi.';

  @override
  String get profileNotFound => 'Tiada profil ditemui untuk akaun ini.';

  @override
  String get profileRetry => 'Cuba lagi';

  @override
  String get profileFixErrors => 'Sila betulkan ruangan yang ditanda.';

  @override
  String get validationNameRequired => 'Sila masukkan nama penuh anda.';

  @override
  String get validationNameLength => 'Nama mestilah 2 hingga 100 aksara.';

  @override
  String get validationPhoneInvalid =>
      'Masukkan nombor telefon bimbit Malaysia yang sah (cth. 012-345 6789).';

  @override
  String get validationAddressRequired => 'Sila masukkan alamat rumah anda.';

  @override
  String get validationAddressLength => 'Alamat mestilah 5 hingga 300 aksara.';

  @override
  String get validationLanguageInvalid => 'Pilih English atau Bahasa Melayu.';

  @override
  String get validationNotesTooLong =>
      'Nota perubatan dan mobiliti mestilah tidak melebihi 500 aksara.';

  @override
  String get validationHouseholdEmpty =>
      'Tambah sekurang-kurangnya seorang ahli isi rumah.';

  @override
  String get profileHouseholdTitle => 'Isi rumah dan nota perubatan';

  @override
  String get householdAdults => 'Dewasa';

  @override
  String get householdElderly => 'Warga emas';

  @override
  String get householdChildren => 'Kanak-kanak';

  @override
  String get householdDisabled => 'OKU';

  @override
  String get profileMedicalNotes => 'Nota perubatan';

  @override
  String get profileMobilityNotes => 'Nota mobiliti';

  @override
  String get profileNoNotes => 'Tiada';

  @override
  String get profileEditHousehold => 'Edit isi rumah';

  @override
  String get ppsQrShortcutTitle => 'QR Pendaftaran PPS';

  @override
  String get ppsQrShortcutSubtitle =>
      'Tunjukkan QR ini di pusat pemindahan (PPS) untuk mendaftar isi rumah anda.';

  @override
  String get signOutTitle => 'Log keluar';

  @override
  String get signOutConfirmTitle => 'Log keluar?';

  @override
  String get signOutConfirmBody =>
      'Anda perlu nombor telefon dan OTP untuk log masuk semula. Permintaan SOS yang belum dihantar kekal disimpan untuk akaun penduduk asal.';

  @override
  String get signOutCancel => 'Batal';

  @override
  String get signOutFailed =>
      'Log keluar tidak dapat diselesaikan. Sila cuba lagi.';

  @override
  String get signInRequired => 'Sila log masuk dahulu.';

  @override
  String get householdEditTitle => 'Edit isi rumah';

  @override
  String get householdEditIntro =>
      'Pastikan maklumat isi rumah, perubatan dan mobiliti anda terkini. Borang SOS memaparkannya supaya anda boleh menghantar bilangan orang yang betul.';

  @override
  String get householdSaveButton => 'Simpan isi rumah';

  @override
  String get householdSaveSuccess => 'Isi rumah berjaya disimpan.';

  @override
  String get householdSaveError =>
      'Isi rumah tidak dapat disimpan. Semak sambungan anda dan cuba lagi.';

  @override
  String get sosProfileCardTitle => 'Daripada profil anda';

  @override
  String sosHouseholdPeople(int count) {
    return 'Isi rumah: $count orang';
  }

  @override
  String sosUseHouseholdCount(int count) {
    return 'Guna $count sebagai bilangan orang';
  }

  @override
  String get emergencyHelplinesTitle => 'Talian Bantuan Banjir';

  @override
  String get emergencyHelplinesSubtitle =>
      'NADMA, Bomba, APM, perubatan & kawalan daerah (luar talian)';
}
