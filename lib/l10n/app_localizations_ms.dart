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
  String get navHome => 'Utama';

  @override
  String get navNearby => 'Berdekatan';

  @override
  String get navAsk => 'Tanya';

  @override
  String get navSync => 'Segerak';

  @override
  String get navProfile => 'Profil';

  @override
  String get signUp => 'Daftar';

  @override
  String get signIn => 'Log Masuk';

  @override
  String get greeting => 'Kami sedia membantu anda';

  @override
  String get greetingSubtitle =>
      'Kekal bermaklumat dan dapatkan bantuan apabila diperlukan.';

  @override
  String get sosButton => 'SOS - MINTA BANTUAN';

  @override
  String get quickActions => 'Tindakan pantas';

  @override
  String get actionPhotoDepth => 'Kedalaman foto';

  @override
  String get actionPhotoDepthSubtitle => 'Laporkan kedalaman banjir';

  @override
  String get actionNearbyShelters => 'PPS berdekatan';

  @override
  String get actionNearbySheltersSubtitle => 'Cari tempat selamat';

  @override
  String get actionReportRoad => 'Lapor jalan';

  @override
  String get actionReportRoadSubtitle => 'Laporkan jalan terhalang';

  @override
  String get actionAskBantu => 'Tanya Bantu';

  @override
  String get actionAskBantuSubtitle => 'Dapatkan panduan kecemasan';

  @override
  String get nonCriticalHint =>
      'Jika keadaan tidak kritikal, sila pergi ke PPS (pusat pemindahan sementara) terdekat.';

  @override
  String get checkingConnection => 'Menyemak sambungan...';

  @override
  String itemsWaitingToSend(int count) {
    return '$count item menunggu untuk dihantar';
  }

  @override
  String get noAnnouncements => 'Tiada pengumuman tersedia lagi.';

  @override
  String get unableToLoadAnnouncements => 'Tidak dapat memuatkan pengumuman.';

  @override
  String get showingLastSavedAnnouncement =>
      'Memaparkan pengumuman terakhir yang disimpan. Sambung ke internet untuk menerima kemas kini.';

  @override
  String get retry => 'Cuba semula';

  @override
  String get activeEmergencyRequest => 'Permintaan kecemasan aktif';

  @override
  String lastKnownEta(String eta) {
    return 'Anggaran tiba terakhir: $eta';
  }

  @override
  String get lastSavedTracking =>
      'Memaparkan maklumat penjejakan terakhir yang disimpan. Kemas kini langsung tidak tersedia buat masa ini.';

  @override
  String get smsUpdate => 'Kemas kini SMS';

  @override
  String get viewRequest => 'Lihat permintaan';

  @override
  String get statusOnline => 'Dalam talian';

  @override
  String get statusOffline => 'Luar talian';

  @override
  String get noItemsWaiting => 'Tiada item menunggu untuk dihantar';

  @override
  String lastSync(String time) {
    return 'Segerak terakhir: $time';
  }

  @override
  String get allDataSynced => 'Semua data disegerakkan';

  @override
  String itemsWaitingToSync(int count) {
    return '$count item menunggu untuk disegerakkan';
  }

  @override
  String get offlineModeCached => 'Mod Luar Talian - Memaparkan Kes Tersimpan';

  @override
  String get fromCoordinators => 'Daripada Penyelaras';

  @override
  String get announcementOffline => 'Luar talian';

  @override
  String get nearbyTitle => 'Berdekatan';

  @override
  String get openShelters => 'PPS Dibuka';

  @override
  String freePlaces(int count) {
    return '$count tempat kosong';
  }

  @override
  String distanceKm(String distance) {
    return '$distance km jauhnya';
  }

  @override
  String get noOpenShelters => 'Tiada PPS dibuka berdekatan.';

  @override
  String get blockedRoads => 'Jalan Terhalang';

  @override
  String get noBlockedRoads =>
      'Tiada jalan terhalang dilaporkan baru-baru ini.';

  @override
  String verifiedAgo(String time) {
    return 'Disahkan $time';
  }

  @override
  String get reportBlockedRoad => 'Laporkan Jalan Terhalang';

  @override
  String get reportBlockedRoadTitle => 'Laporkan Jalan Terhalang';

  @override
  String locationCaptured(String lat, String lng) {
    return 'Lokasi ditangkap: $lat, $lng';
  }

  @override
  String get fetchingGps => 'Mendapatkan lokasi GPS...';

  @override
  String get locationUnavailable => 'Lokasi tidak tersedia';

  @override
  String get roadNameLabel => 'Nama Jalan *';

  @override
  String get roadNameHint => 'cth. Jalan Kebun';

  @override
  String get additionalNotes => 'Nota Tambahan';

  @override
  String get additionalNotesHint => 'cth. Air banjir 1m tinggi, pokok tumbang';

  @override
  String get takePhotoOptional => 'Ambil Foto (Pilihan)';

  @override
  String get photoAttached => 'Foto Dilampirkan';

  @override
  String get submitReport => 'Hantar Laporan';

  @override
  String get roadNameRequired => 'Sila masukkan nama jalan.';

  @override
  String get waitingForGps => 'Menunggu lokasi GPS... Sila cuba lagi.';

  @override
  String get reportSubmitted => 'Laporan berjaya dihantar!';

  @override
  String get reportSavedOffline =>
      'Luar talian: Laporan disimpan secara tempatan dan akan disegerakkan kemudian.';

  @override
  String get emergencyGuidesTitle => 'Panduan Kecemasan';

  @override
  String get availableOffline => 'Tersedia Luar Talian';

  @override
  String get guideDetails => 'Butiran Panduan';

  @override
  String get availableOfflineBadge => 'Tersedia luar talian';

  @override
  String get noTopicsFound => 'Tiada topik dijumpai.';

  @override
  String get topicFoodSafetyTitle => 'Keselamatan Makanan Semasa Banjir';

  @override
  String get topicFoodSafetyContent =>
      '1. Buang semua makanan yang telah bersentuhan dengan air banjir.\n2. Basuh semua tin dan bungkusan dengan sabun dan air bersih sebelum dibuka.\n3. Masak makanan dengan sempurna dan makan semasa masih panas.\n4. Rebus air sebelum diminum jika air botol tiada.\n5. Tutup makanan untuk mengelakkan pencemaran.';

  @override
  String get topicFirstAidTitle => 'Pertolongan Cemas Asas';

  @override
  String get topicFirstAidContent =>
      '1. Pastikan tempat kejadian selamat sebelum membantu.\n2. Periksa tindak balas dan pernafasan.\n3. Jika tidak bernafas, hubungi perkhidmatan kecemasan dan mulakan CPR jika terlatih.\n4. Hentikan pendarahan dengan menekan kuat menggunakan kain bersih.\n5. Pastikan orang yang cedera kekal hangat dan tenang.';

  @override
  String get topicPetsTitle => 'Haiwan Peliharaan Semasa Pemindahan';

  @override
  String get topicPetsContent =>
      '1. Jangan tinggalkan haiwan peliharaan jika anda berpindah.\n2. Bawa bekas haiwan, tali pelekat, dan makanan.\n3. Bukan semua pusat pemindahan menerima haiwan peliharaan, jadi semak terlebih dahulu.\n4. Jauhkan haiwan peliharaan dari air banjir kerana ia mungkin mengandungi bakteria berbahaya.\n5. Pastikan haiwan peliharaan mempunyai tag pengenalan.';

  @override
  String get topicEvacuationTitle => 'Panduan Pemindahan';

  @override
  String get topicEvacuationContent =>
      '1. Dengar pengumuman dan amaran rasmi.\n2. Sediakan \'Beg Sedia\' dengan keperluan asas (ID, ubat, wang, air).\n3. Tutup elektrik dan gas sebelum bertolak.\n4. Jangan berjalan atau memandu melalui air banjir.\n5. Ikut laluan pemindahan yang ditetapkan ke pusat pemindahan terdekat.';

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
      'Penyelamat menggunakan nombor ini untuk menghubungi anda. Nombor log masuk anda tidak berubah.';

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
      'Bahasa ditukar. Tekan Simpan Profil untuk menyimpannya pada akaun anda.';

  @override
  String get profileLanguageStoreFailed =>
      'Bahasa tidak dapat disimpan pada telefon ini. Sila cuba lagi.';

  @override
  String get profileSaveButton => 'Simpan Profil';

  @override
  String get profileSaving => 'Menyimpan...';

  @override
  String get profileSaveSuccess => 'Profil berjaya disimpan.';

  @override
  String get profileSaveError =>
      'Tidak dapat menyimpan profil anda. Semak sambungan anda dan cuba lagi.';

  @override
  String get profileLoadError =>
      'Tidak dapat memuatkan profil anda. Semak sambungan anda dan cuba lagi.';

  @override
  String get profileNotFound => 'Tiada profil dijumpai untuk akaun ini.';

  @override
  String get profileRetry => 'Cuba semula';

  @override
  String get profileFixErrors => 'Sila betulkan ruangan yang ditandakan.';

  @override
  String get validationNameRequired => 'Sila masukkan nama penuh anda.';

  @override
  String get validationNameLength =>
      'Nama mestilah antara 2 hingga 100 aksara.';

  @override
  String get validationPhoneInvalid =>
      'Masukkan nombor mudah alih Malaysia yang sah (cth. 012-345 6789).';

  @override
  String get validationAddressRequired => 'Sila masukkan alamat rumah anda.';

  @override
  String get validationAddressLength =>
      'Alamat mestilah antara 5 hingga 300 aksara.';

  @override
  String get validationLanguageInvalid => 'Pilih English atau Bahasa Melayu.';

  @override
  String get validationNotesTooLong =>
      'Nota perubatan dan mobiliti mestilah 500 aksara atau kurang.';

  @override
  String get validationHouseholdEmpty =>
      'Tambah sekurang-kurangnya seorang dalam isi rumah anda.';

  @override
  String get profileHouseholdTitle => 'Isi rumah dan nota perubatan';

  @override
  String get householdAdults => 'Dewasa';

  @override
  String get householdElderly => 'Warga emas';

  @override
  String get householdChildren => 'Kanak-kanak';

  @override
  String get householdDisabled => 'Kurang upaya';

  @override
  String get profileMedicalNotes => 'Nota perubatan';

  @override
  String get profileMobilityNotes => 'Nota mobiliti';

  @override
  String get profileNoNotes => 'Tiada';

  @override
  String get profileEditHousehold => 'Sunting isi rumah';

  @override
  String get ppsQrShortcutTitle => 'QR Pendaftaran PPS';

  @override
  String get ppsQrShortcutSubtitle =>
      'Tunjukkan QR ini di pusat pemindahan (PPS) untuk mendaftarkan isi rumah anda.';

  @override
  String get signOutTitle => 'Log keluar';

  @override
  String get signOutConfirmTitle => 'Log keluar?';

  @override
  String get signOutConfirmBody =>
      'Anda memerlukan nombor telefon dan OTP untuk log masuk semula. Permintaan SOS yang belum dihantar kekal disimpan untuk akaun penduduk asal.';

  @override
  String get signOutCancel => 'Batal';

  @override
  String get signOutFailed =>
      'Log keluar tidak dapat diselesaikan. Sila cuba lagi.';

  @override
  String get signInRequired => 'Sila log masuk terlebih dahulu.';

  @override
  String get profileDownloadMyAreaTitle => 'Muat turun kawasan saya';

  @override
  String get profileDownloadMyAreaSubtitle =>
      'Simpan peta, PPS dan tip keselamatan untuk kegunaan luar talian';

  @override
  String get profileEmergencyContactsTitle => 'Kenalan kecemasan';

  @override
  String get profileEmergencyContactsSubtitle =>
      'Tambah, sunting atau padam orang untuk dihubungi';

  @override
  String get profileAccessibilityTitle => 'Kebolehcapaian & privasi';

  @override
  String get profileAccessibilitySubtitle =>
      'Saiz teks, bantuan suara dan perkongsian lokasi';

  @override
  String get emergencyHelplinesTitle => 'Talian Bantuan Banjir';

  @override
  String get emergencyHelplinesSubtitle =>
      'NADMA, Bomba, APM, perubatan & kawalan daerah (luar talian)';

  @override
  String get householdEditTitle => 'Sunting isi rumah';

  @override
  String get householdEditIntro =>
      'Kemas kini butiran isi rumah, perubatan dan mobiliti anda. Borang SOS anda memaparkannya supaya anda boleh menghantar bilangan orang yang betul.';

  @override
  String get householdSaveButton => 'Simpan isi rumah';

  @override
  String get householdSaveSuccess => 'Isi rumah berjaya disimpan.';

  @override
  String get householdSaveError =>
      'Tidak dapat menyimpan isi rumah anda. Semak sambungan anda dan cuba lagi.';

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
}
