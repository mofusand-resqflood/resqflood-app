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
  String get noAnnouncements => 'Tiada pengumuman buat masa ini.';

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
    return 'Lokasi diperoleh: $lat, $lng';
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
      '1. Jangan tinggalkan haiwan peliharaan jika anda berpindah.\n2. Bawa bekas haiwan, tali haiwan, dan makanan.\n3. Bukan semua pusat pemindahan menerima haiwan peliharaan, jadi semak terlebih dahulu.\n4. Jauhkan haiwan peliharaan daripada air banjir kerana ia mungkin mengandungi bakteria berbahaya.\n5. Pastikan haiwan peliharaan mempunyai tag pengenalan.';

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

  @override
  String get commonTryAgain => 'Cuba lagi';

  @override
  String get commonCancel => 'Batal';

  @override
  String get commonSave => 'Simpan';

  @override
  String get commonDelete => 'Padam';

  @override
  String get commonClose => 'Tutup';

  @override
  String get commonYourLocation => 'Lokasi anda';

  @override
  String get commonRescueTeam => 'Pasukan penyelamat';

  @override
  String get commonCaseId => 'ID kes';

  @override
  String get commonLocationOff => 'Perkongsian Lokasi dimatikan';

  @override
  String get commonOpenSettings => 'Buka tetapan';

  @override
  String get commonPleaseSignIn => 'Sila log masuk terlebih dahulu.';

  @override
  String get welcomeShelterManagerLogin => 'Log Masuk Pengurus PPS';

  @override
  String get signInTitle => 'Selamat Kembali';

  @override
  String get signInIntro =>
      'Masukkan nombor mudah alih +60 berdaftar anda untuk menerima kod log masuk 6 digit.';

  @override
  String get authPhoneLabel => 'Nombor Telefon *';

  @override
  String get signInNoAccount =>
      'Tiada akaun dijumpai untuk nombor telefon ini. Sila daftar dahulu.';

  @override
  String get signInSignUpLink => 'Daftar';

  @override
  String get authSendCode => 'Hantar Kod Pengesahan';

  @override
  String authSendCodeFailed(String error) {
    return 'Gagal menghantar OTP: $error';
  }

  @override
  String get signUpTitle => 'Cipta Akaun Penduduk';

  @override
  String get signUpIntro =>
      'Masukkan butiran anda di bawah. Kami akan menghantar kod SMS 6 digit untuk mengesahkan nombor +60 anda.';

  @override
  String get signUpFullNameLabel => 'Nama Penuh *';

  @override
  String get signUpFullNameHint => 'cth. Ahmad bin Abdullah';

  @override
  String get signUpAddressLabel => 'Alamat Rumah *';

  @override
  String get signUpAddressHint =>
      'No. 12, Jalan Kempas, 81200 Johor Bahru, Johor';

  @override
  String get signUpNameRequired => 'Nama penuh diperlukan';

  @override
  String get signUpNameTooShort =>
      'Nama penuh mestilah sekurang-kurangnya 3 aksara';

  @override
  String get signUpAddressRequired => 'Alamat rumah diperlukan';

  @override
  String get signUpAddressIncomplete =>
      'Sila masukkan alamat rumah yang lengkap';

  @override
  String get otpTitle => 'Sahkan Nombor Telefon';

  @override
  String get otpHeading => 'Masukkan Kod Pengesahan';

  @override
  String otpInstruction(String phone) {
    return 'Masukkan kod SMS 6 digit yang dihantar ke $phone';
  }

  @override
  String get otpEnterCode => 'Sila masukkan kod OTP 6 digit';

  @override
  String get otpVerifyDashboard => 'Sahkan dan Masuk ke Papan Pemuka';

  @override
  String get otpVerifyContinue => 'Sahkan & Teruskan';

  @override
  String get otpResending => 'Menghantar semula kod...';

  @override
  String otpResendIn(String seconds) {
    return 'Hantar semula kod dalam ${seconds}s';
  }

  @override
  String get otpResendPrompt => 'Tidak menerima kod? Hantar semula OTP';

  @override
  String otpCodeSent(String phone) {
    return 'Kod pengesahan baharu dihantar ke $phone';
  }

  @override
  String otpResendFailed(String error) {
    return 'Gagal menghantar semula OTP: $error';
  }

  @override
  String otpVerifyFailed(String error) {
    return 'Pengesahan gagal: $error';
  }

  @override
  String get otpSaveDetailsFailed =>
      'Akaun anda telah disahkan, tetapi kami tidak dapat menyimpan butiran anda. Sila cuba mendaftar semula.';

  @override
  String get hhProfileTitle => 'Isi rumah anda';

  @override
  String get hhProfileIntro =>
      'Beritahu kami tentang orang dalam isi rumah anda supaya kami lebih memahami keperluan bantuan anda.';

  @override
  String get hhProfileMattersTitle => 'Maklumat anda penting';

  @override
  String get hhProfileMattersBody =>
      'Maklumat isi rumah anda membantu penyelamat memahami bantuan yang anda perlukan semasa kecemasan banjir.';

  @override
  String get hhProfileSignInNotice =>
      'Sila log masuk untuk menyimpan profil isi rumah anda. Butiran borang semasa anda kekal tersedia selagi anda berada di skrin ini.';

  @override
  String get hhProfileSaveButton => 'Simpan Profil Isi Rumah';

  @override
  String get hhProfileSaved => 'Profil isi rumah berjaya disimpan!';

  @override
  String get hhProfileSignInBeforeSave =>
      'Sila log masuk sebelum menyimpan profil isi rumah anda.';

  @override
  String hhProfileLoadFailed(String error) {
    return 'Tidak dapat memuatkan profil isi rumah: $error';
  }

  @override
  String hhProfileSaveFailed(String error) {
    return 'Tidak dapat menyimpan profil isi rumah: $error';
  }

  @override
  String get hhFormMembersTitle => 'Ahli Isi Rumah';

  @override
  String get hhFormMembersQuestion => 'Berapa orang dalam setiap kumpulan?';

  @override
  String get hhFormAdultsRange => 'Umur 18–59';

  @override
  String get hhFormElderlyRange => 'Umur 60 tahun ke atas';

  @override
  String get hhFormChildrenRange => 'Bawah umur 18 tahun';

  @override
  String get hhFormDisabledRange => 'Orang yang memerlukan sokongan tambahan';

  @override
  String get hhFormMedicalTitle => 'Nota Perubatan';

  @override
  String get hhFormMedicalHelp =>
      'Sertakan keadaan perubatan, alahan atau keperluan ubat.';

  @override
  String get hhFormMedicalHint => 'Masukkan maklumat perubatan di sini...';

  @override
  String get hhFormMobilityTitle => 'Nota Mobiliti';

  @override
  String get hhFormMobilityHelp =>
      'Sertakan kesukaran bergerak atau keperluan bantuan khas.';

  @override
  String get hhFormMobilityHint => 'Masukkan maklumat mobiliti di sini...';

  @override
  String get dashNonCriticalHint =>
      'Jika keadaan tidak kritikal, sila pergi ke PPS (pusat pemindahan sementara) yang terdekat.';

  @override
  String get dashAnnouncementsEmpty => 'Tiada pengumuman buat masa ini.';

  @override
  String get dashAnnouncementsSavedNotice =>
      'Memaparkan pengumuman terakhir yang disimpan. Sambung ke internet untuk menerima kemas kini.';

  @override
  String dashItemsWaitingBanner(int count) {
    return '$count item menunggu untuk dihantar';
  }

  @override
  String get nearbyNoSheltersOffline =>
      'Tiada PPS tersedia dalam mod luar talian.';

  @override
  String get nearbyBlockedRoadsLoadFailed =>
      'Tidak dapat memuatkan jalan terhalang. Sila cuba lagi nanti.';

  @override
  String get nearbyNoVerifiedBlockedRoads =>
      'Tiada jalan terhalang yang telah disahkan.';

  @override
  String get nearbyVerificationTimeUnavailable =>
      'Masa pengesahan tidak tersedia';

  @override
  String nearbyVerifiedAt(String time) {
    return 'Disahkan: $time (waktu tempatan)';
  }

  @override
  String nearbyKmAway(String distance) {
    return '$distance km jauhnya';
  }

  @override
  String nearbyFreePlaces(int count) {
    return '$count tempat kosong';
  }

  @override
  String get reportLocationServicesOff => 'Perkhidmatan lokasi dimatikan.';

  @override
  String get reportLocationPermissionDenied => 'Kebenaran lokasi ditolak.';

  @override
  String reportLocationFailed(String error) {
    return 'Tidak dapat mendapatkan lokasi: $error';
  }

  @override
  String get reportSignInAgain =>
      'Log masuk semula untuk melaporkan jalan terhalang.';

  @override
  String get reportPhotoNotSent => ' Foto tidak dapat dihantar.';

  @override
  String reportSubmittedPending(String photoNote) {
    return 'Laporan dihantar. Ia sedang menunggu pengesahan.$photoNote';
  }

  @override
  String reportNotAccepted(String message) {
    return 'Laporan tidak diterima: $message';
  }

  @override
  String reportSavedOfflineNote(String photoNote) {
    return 'Luar talian: Laporan disimpan secara tempatan dan akan disegerakkan kemudian.$photoNote';
  }

  @override
  String reportSaveFailed(String error) {
    return 'Gagal menyimpan laporan: $error';
  }

  @override
  String get routeTitle => 'Laluan Pemindahan Paling Selamat';

  @override
  String get routeRefresh => 'Muat semula laluan';

  @override
  String get routeNoOpenShelters =>
      'Tiada PPS dibuka untuk dijadikan destinasi laluan.';

  @override
  String routeComputeFailed(String error) {
    return 'Tidak dapat mengira laluan: $error';
  }

  @override
  String get routeOpenMapsFailed => 'Tidak dapat membuka Google Maps.';

  @override
  String routeTo(String name) {
    return 'Ke: $name';
  }

  @override
  String get routeDefaultStartNotice =>
      'Lokasi anda tidak tersedia, jadi laluan ini bermula dari titik lalai. Hidupkan lokasi dan muat semula.';

  @override
  String get routeOfflineFallback =>
      'Mod luar talian: memaparkan jarak garis lurus. Sahkan keadaan jalan sepanjang perjalanan.';

  @override
  String routeNoClearDetour(String roads) {
    return 'Tiada lencongan yang sepenuhnya bebas ditemui. Laluan melalui berhampiran $roads.';
  }

  @override
  String routeAvoiding(String roads) {
    return 'Mengelak jalan terhalang: $roads.';
  }

  @override
  String get routeNoBlockedRoads =>
      'Tiada jalan terhalang dilaporkan di sepanjang laluan ini.';

  @override
  String get routeOpenInMaps => 'Buka dalam Google Maps';

  @override
  String get a11yHeading => 'Jadikan ResQFlood lebih mudah digunakan';

  @override
  String get a11yIntro =>
      'Laraskan saiz teks, hidupkan bantuan suara dan kawal sama ada lokasi anda boleh dikongsi.';

  @override
  String get a11yLargeText => 'Teks Besar';

  @override
  String get a11yLargeTextSubtitle => 'Besarkan saiz teks di seluruh aplikasi.';

  @override
  String get a11yVoiceHelp => 'Bantuan Suara';

  @override
  String get a11yVoiceHelpSubtitle =>
      'Hidupkan bantuan dan arahan secara lisan.';

  @override
  String get a11yVoiceWelcome =>
      'Selamat datang ke ResQFlood. Bantuan suara telah diaktifkan.';

  @override
  String get a11yTestVoice => 'Uji bantuan suara';

  @override
  String get a11yLocationSharing => 'Perkongsian Lokasi';

  @override
  String get a11yLocationSharingSubtitle =>
      'Benarkan lokasi anda dimasukkan dalam pautan kongsi.';

  @override
  String get a11yLocationSharingOffNote =>
      'Apabila Perkongsian Lokasi dimatikan, lokasi anda tidak akan dimasukkan semasa mencipta pautan kongsi.';

  @override
  String get a11ySaveFailed =>
      'Tidak dapat menyimpan tetapan ini. Sila cuba lagi.';

  @override
  String get contactsTitle => 'Kenalan kecemasan';

  @override
  String get contactsIntro =>
      'Orang yang perlu kami hubungi tentang anda semasa kecemasan banjir.';

  @override
  String get contactsAdd => 'Tambah kenalan';

  @override
  String get contactsEditTitle => 'Sunting kenalan';

  @override
  String get contactsEmpty =>
      'Belum ada kenalan kecemasan.\nTekan \"Tambah kenalan\" untuk menambah.';

  @override
  String get contactsMoreOptions => 'Lebih banyak pilihan';

  @override
  String get contactsRelationshipOptional => 'Hubungan (pilihan)';

  @override
  String get contactsOfflineTitle => 'Memaparkan salinan tersimpan anda';

  @override
  String get contactsOfflineBody =>
      'Anda nampaknya di luar talian. Tarik ke bawah untuk muat semula. Perubahan memerlukan sambungan internet.';

  @override
  String get contactsLoadFailed =>
      'Tidak dapat memuatkan kenalan kecemasan anda. Semak sambungan internet anda dan cuba lagi.';

  @override
  String get contactsDuplicatePhone =>
      'Nombor telefon ini sudah ada dalam kenalan anda.';

  @override
  String get contactsSignInRequired =>
      'Sila log masuk untuk mengurus kenalan kecemasan.';

  @override
  String contactsAdded(String name) {
    return '$name ditambah.';
  }

  @override
  String contactsUpdated(String name) {
    return '$name dikemas kini.';
  }

  @override
  String contactsDeleted(String name) {
    return '$name dipadam.';
  }

  @override
  String get contactsAddFailed =>
      'Tidak dapat menambah kenalan. Semak sambungan internet anda dan cuba lagi.';

  @override
  String get contactsSaveFailed =>
      'Tidak dapat menyimpan perubahan anda. Semak sambungan internet anda dan cuba lagi.';

  @override
  String get contactsDeleteFailed =>
      'Tidak dapat memadam kenalan. Semak sambungan internet anda dan cuba lagi.';

  @override
  String get contactsDeleteTitle => 'Padam kenalan?';

  @override
  String contactsDeleteBody(String name) {
    return '$name akan dibuang daripada senarai anda.';
  }

  @override
  String contactsChosenCount(int chosen, int total) {
    return '$chosen daripada $total dipilih';
  }

  @override
  String get contactsChooseAll => 'Pilih semua';

  @override
  String get contactsClearAll => 'Kosongkan semua';

  @override
  String get contactsSendSafeCheckIn => 'Hantar Daftar Masuk Selamat';

  @override
  String get contactsCheckInHelp =>
      'Tandakan kenalan, kemudian hantar. Mereka menerima mesej bahawa anda selamat, bersama koordinat anda. Jika bateri anda turun kepada 10% atau lebih rendah semasa permintaan SOS aktif, lokasi terakhir anda dihantar kepada semua kenalan anda secara automatik.';

  @override
  String get contactsChooseFirst =>
      'Pilih sekurang-kurangnya satu kenalan dahulu.';

  @override
  String contactsCheckInOpened(int count) {
    return 'Daftar Masuk Selamat sedia untuk $count kenalan. Tekan Hantar dalam aplikasi SMS anda.';
  }

  @override
  String contactsCheckInQueued(int count) {
    return 'Anda di luar talian. Daftar Masuk Selamat untuk $count kenalan disimpan dan akan dibuka dalam aplikasi SMS anda apabila anda dalam talian.';
  }

  @override
  String get contactsCheckInSmsUnavailable =>
      'Aplikasi SMS anda tidak dapat dibuka. Daftar Masuk Selamat disimpan dan akan dicuba lagi.';

  @override
  String get contactsCheckInSharingOff =>
      'Perkongsian Lokasi dimatikan dalam Tetapan.';

  @override
  String get contactsCheckInNoLocation =>
      'Tidak dapat mendapatkan lokasi anda sekarang. Cuba lagi.';

  @override
  String get contactsCheckInFailed =>
      'Tidak dapat menghantar Daftar Masuk Selamat anda. Sila cuba lagi.';

  @override
  String get chatSuggestBleeding => 'Bagaimana cara hentikan pendarahan?';

  @override
  String get chatSuggestEvacuate => 'Bila kami perlu berpindah?';

  @override
  String get chatSuggestFood => 'Adakah makanan banjir selamat?';

  @override
  String get chatSuggestPets => 'Keselamatan haiwan peliharaan semasa banjir';

  @override
  String get chatSubtitle =>
      'Tanya soalan keselamatan banjir berdasarkan prosedur kecemasan yang diluluskan.';

  @override
  String get chatAssistantTitle => 'Pembantu Keselamatan Banjir AI';

  @override
  String get chatAssistantIntro =>
      'Tanya dalam Bahasa Melayu atau English tentang pertolongan cemas, pemindahan, keselamatan makanan dan air, atau haiwan peliharaan.';

  @override
  String get chatChecking => 'Menyemak prosedur yang diluluskan...';

  @override
  String get chatOpenSavedTopics => 'Buka Topik Disimpan';

  @override
  String get chatInputHint => 'Tanya dalam Bahasa Melayu atau English...';

  @override
  String get chatTabTitle => 'Tanya ResQFlood';

  @override
  String get chatSavedTopics => 'Topik Disimpan';

  @override
  String get chatAskAi => 'Tanya AI';

  @override
  String get chatOfflineMode => 'Mod Luar Talian';

  @override
  String chatApprovedGuide(String topic) {
    return 'Panduan Diluluskan: $topic';
  }

  @override
  String chatErrorGeneric(String error) {
    return 'Sesuatu tidak kena: $error';
  }

  @override
  String get syncTitle => 'Status Penyegerakan';

  @override
  String get syncAllCaughtUp => 'Semuanya telah disegerakkan';

  @override
  String syncItemsWaiting(int count) {
    return '$count item menunggu untuk dihantar';
  }

  @override
  String get syncWillSendWhenOnline =>
      'Penghantaran tersimpan anda akan dihantar apabila sambungan tersedia.';

  @override
  String get syncNow => 'Segerak Sekarang';

  @override
  String get syncCompleted => 'Semakan penyegerakan selesai.';

  @override
  String get syncFailed =>
      'Penyegerakan tidak dapat diselesaikan. Sila cuba lagi.';

  @override
  String get syncAcknowledgedLoadFailed =>
      'Permintaan yang diakui tidak dapat dimuatkan. Tarik ke bawah untuk cuba lagi.';

  @override
  String get syncNoAcknowledged => 'Belum ada permintaan yang diakui.';

  @override
  String get syncWaitingToSend => 'Menunggu untuk Dihantar';

  @override
  String syncSubmittedOn(String date) {
    return 'Dihantar pada $date';
  }

  @override
  String get queueEmergencyRequest => 'Permintaan kecemasan';

  @override
  String get queueQuickUpdate => 'Kemas kini pantas';

  @override
  String get queueRoadReport => 'Laporan jalan';

  @override
  String get queueOfflineSubmission => 'Penghantaran luar talian';

  @override
  String get queueSavedOnDevice => 'Disimpan pada peranti ini';

  @override
  String get queueRetryNeeded => 'Perlu cuba semula';

  @override
  String get queueNothingWaiting => 'Tiada apa-apa menunggu untuk dihantar.';

  @override
  String queueSavedOn(String date) {
    return 'Disimpan pada $date';
  }

  @override
  String get smsUpdateTitle => 'Kemas kini SMS kecemasan';

  @override
  String get smsUpdateIntro =>
      'Hantar kemas kini kepada penyelaras banjir melalui SMS. Ini berfungsi tanpa data mudah alih, tetapi memerlukan isyarat selular.';

  @override
  String get smsUpdateNoNumberTitle => 'Nombor penyelaras belum ditetapkan';

  @override
  String get smsUpdateNoNumberBody =>
      'Tiada nombor SMS penyelaras ditetapkan dalam aplikasi ini, jadi aplikasi SMS tidak dapat dibuka. Hubungi 999 jika anda dalam bahaya.';

  @override
  String get smsUpdateTo => 'Kepada: Penyelaras banjir';

  @override
  String get smsUpdateFindingCase => 'Mencari kes aktif anda...';

  @override
  String get smsUpdateNoCase =>
      'Tiada kes aktif ditemui. Taip ID kes daripada skrin pengesahan SOS anda.';

  @override
  String get smsUpdateGettingGps => 'Mendapatkan lokasi GPS anda...';

  @override
  String get smsUpdateRefreshGps => 'Muat semula GPS';

  @override
  String get smsUpdateGpsUnavailable => 'GPS tidak tersedia';

  @override
  String smsUpdateGpsUnavailableBody(String reason) {
    return '$reason SMS akan menyatakan \"GPS: Unavailable\". Tambah lokasi anda dalam nota di bawah.';
  }

  @override
  String smsUpdateLastKnown(String reason) {
    return 'Lokasi terakhir diketahui. $reason';
  }

  @override
  String smsUpdateCurrentLocation(String meters) {
    return 'Lokasi semasa, kira-kira $meters m';
  }

  @override
  String get smsUpdateLocationOff => 'Lokasi dimatikan.';

  @override
  String get smsUpdateLocationNotAllowed =>
      'Kebenaran lokasi tidak dibenarkan.';

  @override
  String get smsUpdateGpsNotAvailable => 'GPS semasa tidak tersedia.';

  @override
  String get smsUpdateEnterCaseId =>
      'Masukkan ID kes untuk melihat pratonton SMS.';

  @override
  String get smsUpdateNoteLabel => 'Kemas kini anda (pilihan)';

  @override
  String get smsUpdateNoteHint =>
      'Contoh: Air paras dada, 2 kanak-kanak bersama kami.';

  @override
  String get smsUpdatePreview => 'Pratonton SMS';

  @override
  String get smsUpdateOpenApp => 'Buka aplikasi SMS';

  @override
  String get smsUpdateDisclaimer =>
      'Anda mesti menekan Hantar dalam aplikasi SMS anda. Caj SMS mungkin dikenakan. Aplikasi ini tidak dapat mengesahkan SMS telah dihantar atau diterima.';

  @override
  String get smsUpdateOpened =>
      'Aplikasi SMS dibuka. Tekan Hantar dalam aplikasi SMS anda. Aplikasi ini tidak dapat mengesahkan SMS telah dihantar.';

  @override
  String smsUpdateNotSent(String message) {
    return '$message Tiada SMS dihantar.';
  }

  @override
  String get smsUpdateCouldNotOpen =>
      'Tidak dapat membuka aplikasi SMS. Tiada SMS dihantar.';

  @override
  String get sosFormTitle => 'Minta Bantuan Kecemasan';

  @override
  String get sosFormTellUs => 'Beritahu kami apa yang berlaku';

  @override
  String get sosFormDescribeIntro =>
      'Huraikan keadaan anda dalam Bahasa Melayu atau English. AI boleh mengisi jenis bantuan dan bilangan orang secara automatik.';

  @override
  String get sosFormDescribeLabel => 'Huraikan keadaan anda';

  @override
  String get sosFormDescribeHint =>
      'cth. Air naik paras pinggang, ada 4 orang termasuk warga emas perlukan bantuan pindah';

  @override
  String get sosFormDescribeFirst => 'Sila huraikan apa yang berlaku dahulu.';

  @override
  String get sosFormAnalyzing => 'Menganalisis dengan AI...';

  @override
  String get sosFormAutoFill => 'Isi Butiran Secara Automatik dengan AI';

  @override
  String get sosFormLocationLabel => 'Lokasi anda';

  @override
  String get sosFormLocationHint => 'Masukkan alamat atau lokasi semasa anda';

  @override
  String get sosFormLocationRequired => 'Sila masukkan lokasi anda.';

  @override
  String get sosFormTypeLabel => 'Jenis Bantuan / Kecemasan';

  @override
  String get sosFormPeopleLabel => 'Bilangan orang terjejas';

  @override
  String get sosFormPeopleHint => 'Masukkan bilangan orang';

  @override
  String get sosFormPeopleMin => 'Masukkan nombor sekurang-kurangnya 1.';

  @override
  String get sosFormWhoNeedsHelp => 'Siapa yang memerlukan bantuan?';

  @override
  String get sosFormWhoNeedsHelpIntro =>
      'Pilih semua yang memerlukan bantuan. Sesetengah pilihan mungkin dipilih daripada profil isi rumah anda. Anda boleh mengubahnya.';

  @override
  String get sosFormMedicalNeeded => 'Bantuan perubatan diperlukan';

  @override
  String get sosFormAiApplied =>
      'Butiran AI telah disahkan dan digunakan pada permintaan SOS anda.';

  @override
  String get sosFormConfirmAi =>
      'Sila sahkan butiran ringkasan AI atau tukar ke borang manual sebelum menghantar.';

  @override
  String sosFormOriginalNote(String note) {
    return 'Nota asal: $note';
  }

  @override
  String get helpTypeEvacuation => 'Pemindahan';

  @override
  String get helpTypeWalkingSupport => 'Bantuan Berjalan';

  @override
  String get helpTypeWaterInside => 'Air Dalam Rumah';

  @override
  String get helpTypeFlooding => 'Banjir';

  @override
  String get helpTypeTrapped => 'Terperangkap';

  @override
  String get helpTypeMedical => 'Kecemasan perubatan';

  @override
  String get helpTypeOther => 'Lain-lain';

  @override
  String get aiSummaryTitle => 'Ringkasan AI & Butiran Diisi Automatik';

  @override
  String get aiSummaryConfirmedTitle => 'Butiran AI Disahkan';

  @override
  String get aiSummaryHelpType => 'Jenis Bantuan';

  @override
  String get aiSummaryNumberOfPeople => 'Bilangan Orang';

  @override
  String get aiSummarySituation => 'Ringkasan Keadaan';

  @override
  String get aiSummaryPeopleAffected => 'Orang Terjejas';

  @override
  String aiSummaryPeopleValue(int count) {
    return '$count orang';
  }

  @override
  String get aiSummaryPeopleMin =>
      'Sila masukkan sekurang-kurangnya 1 orang terjejas.';

  @override
  String get aiSummaryUpdate => 'Kemas Kini Butiran Disahkan';

  @override
  String get aiSummaryConfirm => 'Sahkan & Isi Automatik';

  @override
  String get aiSummarySwitchManual => 'Tukar ke borang manual sebaliknya';

  @override
  String get depthTitle => 'Foto Banjir & Kedalaman Air';

  @override
  String get depthIntro =>
      'Ambil foto air banjir supaya penyelamat dapat menilai tahap keterukan.';

  @override
  String get depthProcessing => 'Memproses foto...';

  @override
  String get depthTakePhoto => 'Ambil Foto Banjir';

  @override
  String get depthRetake => 'Ambil Semula Foto';

  @override
  String get depthEmptyFile => 'Fail imej yang dipilih kosong.';

  @override
  String get depthTooLargeBefore =>
      'Sila pilih imej yang lebih kecil daripada 20 MB.';

  @override
  String get depthTooLargeAfter =>
      'Foto mesti kurang daripada 5 MB selepas dimampatkan.';

  @override
  String get depthNoPhoto => 'Tiada foto dipilih.';

  @override
  String depthLoadFailed(String error) {
    return 'Tidak dapat memuatkan foto ($error). Sila cuba imej lain.';
  }

  @override
  String depthRecoverFailed(String error) {
    return 'Tidak dapat memuatkan foto yang dipulihkan: $error';
  }

  @override
  String depthPreviewUnavailable(String error) {
    return 'Pratonton tidak tersedia: $error';
  }

  @override
  String get depthAiUnavailable =>
      'Anggaran kedalaman AI tidak tersedia sekarang (luar talian atau foto tidak jelas). Sila pilih kedalaman air secara manual di bawah.';

  @override
  String depthAiEstimated(String level, String range) {
    return 'Anggaran AI: $range ($level). Ini hanyalah anggaran. Ketik pilihan lain di bawah untuk membetulkannya.';
  }

  @override
  String get depthSelectDepth => 'Pilih kedalaman air';

  @override
  String depthSelected(String description, String label, String range) {
    return 'Dipilih: $label ($range) — $description';
  }

  @override
  String get gpsServicesOff => 'Perkhidmatan lokasi dimatikan.';

  @override
  String get gpsPermissionDenied => 'Kebenaran lokasi ditolak.';

  @override
  String get gpsPermissionBlocked =>
      'Kebenaran lokasi disekat. Hidupkannya dalam tetapan aplikasi.';

  @override
  String get gpsNoFreshLocation => 'Tidak dapat mendapatkan lokasi terkini.';

  @override
  String get gpsRetry => 'Cuba lokasi semula';

  @override
  String gpsLatitude(String value) {
    return 'Latitud: $value';
  }

  @override
  String gpsLongitude(String value) {
    return 'Longitud: $value';
  }

  @override
  String gpsAccuracy(String meters) {
    return 'Ketepatan: ±$meters m';
  }

  @override
  String get gpsUsingLastKnown => 'Menggunakan lokasi terakhir diketahui';

  @override
  String gpsUsingLastKnownReason(String reason) {
    return 'Menggunakan lokasi terakhir diketahui — $reason';
  }

  @override
  String gpsCaptured(String time) {
    return 'Ditangkap pada: $time';
  }

  @override
  String get gpsGetting => 'Mendapatkan lokasi semasa anda…';

  @override
  String get gpsUnavailable => 'Lokasi tidak tersedia.';

  @override
  String get gpsOpeningSettings => 'Membuka tetapan…';

  @override
  String get sendGpsAttached => 'GPS dilampirkan';

  @override
  String get sendAddGps => 'Tambah GPS';

  @override
  String get sendOptionalPhoto => 'Foto (pilihan)';

  @override
  String get sendPhotoAttached => 'Foto dilampirkan';

  @override
  String get sendRemovePhoto => 'Buang foto';

  @override
  String get sendGpsReady => 'Koordinat GPS sedia untuk dihantar.';

  @override
  String get sendGpsCapturedConfirm =>
      'GPS diperoleh. Sahkan juga lokasi bertulis anda.';

  @override
  String get sendGpsUnavailableNote =>
      'GPS tidak tersedia. Anda masih boleh menghantar menggunakan lokasi bertulis anda; SMS akan menyatakan GPS tidak tersedia.';

  @override
  String get sendLocationServicesDisabled => 'Perkhidmatan lokasi dimatikan.';

  @override
  String get sendLocationPermissionNotGranted =>
      'Kebenaran lokasi tidak diberikan.';

  @override
  String get sendPhotoTooLarge => 'Pilih imej di bawah 20 MB.';

  @override
  String get sendPhotoCompressedTooLarge =>
      'Foto yang dimampatkan mestilah di bawah 5 MB.';

  @override
  String get sendPhotoAttachFailed =>
      'Tidak dapat melampirkan foto ini. Pilih imej lain atau teruskan tanpa foto.';

  @override
  String get sendSaving => 'Menyimpan / menghantar...';

  @override
  String get sendSaveForSync =>
      'Simpan Permintaan Menyelamat untuk Disegerakkan';

  @override
  String get sendRescueRequest => 'Hantar Permintaan Menyelamat';

  @override
  String get sendSmsInstead => 'Hantar melalui SMS Sebaliknya';

  @override
  String get sendSmsAgain => 'Buka SMS Semula';

  @override
  String get sendNoNetwork =>
      'Tiada sambungan rangkaian dikesan. SMS masih memerlukan perkhidmatan selular dan penerima agensi yang ditetapkan.';

  @override
  String sendCaseId(String id) {
    return 'ID kes: $id';
  }

  @override
  String get sendCaseLocked =>
      'Kes ini dikunci kepada kandungan yang telah disemak untuk percubaan semula yang selamat. Suntingan borang kemudian tidak akan mengubah kes ini.';

  @override
  String get sendSaveNotConfirmed =>
      'Tidak dapat mengesahkan bahawa permintaan ini disimpan secara tempatan. Biarkan skrin ini terbuka dan cuba lagi. Jangan anggap perkhidmatan menyelamat telah menerimanya.';

  @override
  String get sendNetworkNowAvailable =>
      'Sambungan rangkaian kini tersedia. Gunakan Hantar Permintaan Menyelamat sebaliknya. Tiada aplikasi SMS dibuka.';

  @override
  String get sendConnectivityUnknown =>
      'Tidak dapat menyemak sambungan. Cuba semula selepas status sambungan diketahui. Tiada aplikasi SMS dibuka.';

  @override
  String sendLocalSaved(String id) {
    return 'Kes $id disimpan secara tempatan untuk penyegerakan internet.';
  }

  @override
  String sendLocalNotConfirmed(String id) {
    return 'Tidak dapat mengesahkan simpanan tempatan untuk kes $id. Tiada percubaan semula internet automatik disahkan. Biarkan skrin ini terbuka dan simpan ID kes.';
  }

  @override
  String sendNoSmsSent(String status) {
    return '$status Tiada SMS dihantar oleh aplikasi ini.';
  }

  @override
  String sendNoSmsNumber(String status) {
    return '$status Tiada nombor SMS menyelamat yang diluluskan ditetapkan, jadi tiada aplikasi SMS dibuka.';
  }

  @override
  String get sendOpenSmsTitle => 'Buka aplikasi SMS?';

  @override
  String sendOpenSmsBody(String status) {
    return '$status\n\nAnda mesti menekan Hantar dalam aplikasi SMS anda. Caj SMS mungkin dikenakan. Perkhidmatan selular diperlukan. Aplikasi ini tidak dapat mengesahkan penghantaran SMS. SMS akan menggunakan ID kes yang sama.';
  }

  @override
  String get sendOpenSmsButton => 'Buka SMS';

  @override
  String sendSmsOpened(String id, String status) {
    return 'Aplikasi SMS dibuka untuk kes $id. Penghantaran tidak disahkan. $status';
  }

  @override
  String get sendSmsHandoffFailed =>
      'Tidak dapat melengkapkan penyerahan SMS. Biarkan skrin ini terbuka dan semak status simpanan tempatan. Jangan anggap SMS telah dihantar.';

  @override
  String get voiceTitle => 'Penerangan Kecemasan';

  @override
  String get voiceHint =>
      'Huraikan keadaan anda atau ketik mikrofon untuk bercakap (BM / EN)...';

  @override
  String get voiceLanguage => 'Bahasa Suara:';

  @override
  String get voiceLanguageBm => 'BM (Bahasa Melayu)';

  @override
  String get voiceLanguageEn => 'EN (English)';

  @override
  String get voiceStop => 'Henti rakaman';

  @override
  String voiceRecord(String language) {
    return 'Rakam suara ($language)';
  }

  @override
  String get voiceListeningNow => 'Mendengar... sila bercakap';

  @override
  String voiceListeningLang(String language) {
    return 'Mendengar ($language)... Sila bercakap.';
  }

  @override
  String voiceLive(String text) {
    return 'Langsung: \"$text\"';
  }

  @override
  String get voiceNoSpeechTapMic =>
      'Tiada suara dikesan. Sila ketik mikrofon dan bercakap dengan jelas.';

  @override
  String get voiceNoSpeechTryAgain =>
      'Tiada suara dikesan. Ketik mikrofon untuk cuba lagi.';

  @override
  String get voiceNoSpeechCloser =>
      'Tiada suara dikesan. Sila bercakap lebih dekat dengan mikrofon.';

  @override
  String get voiceMicDenied =>
      'Kebenaran mikrofon ditolak atau perkhidmatan pertuturan tidak tersedia. Sila hidupkan akses mikrofon dalam Tetapan atau taip secara manual.';

  @override
  String get voiceMicDeniedAndroid =>
      'Kebenaran mikrofon ditolak. Sila benarkan akses mikrofon dalam Tetapan Android atau taip secara manual.';

  @override
  String voiceError(String error) {
    return 'Ralat pertuturan ($error). Anda boleh menaip mesej anda terus.';
  }

  @override
  String get sosConfirmTitle => 'Permintaan menyelamat';

  @override
  String get sosConfirmSavedPending => 'Disimpan — menunggu pengesahan';

  @override
  String get sosConfirmReceived => 'Permintaan diterima oleh pelayan';

  @override
  String get sosConfirmSavedBody =>
      'Permintaan anda disimpan pada peranti ini. Penerimaan oleh pelayan belum disahkan. Ia akan dicuba semula selagi anda log masuk dan aplikasi sedang berjalan.';

  @override
  String get sosConfirmReceivedBody =>
      'Pelayan ResQFlood telah mengesahkan permintaan anda. Ini tidak bermakna penyelamat telah ditugaskan.';

  @override
  String get sosConfirmCaseIdHelp =>
      'Gunakan ID kes yang sama ini apabila menghubungi penyelamat.';

  @override
  String get sosConfirmReturnHome => 'Kembali ke Utama';

  @override
  String get sosConfirmViewActive => 'Lihat permintaan aktif';

  @override
  String get trackTitle => 'Permintaan Aktif';

  @override
  String get trackBeingTracked => 'Permintaan anda sedang dijejaki';

  @override
  String get trackNoActive =>
      'Anda tidak mempunyai permintaan kecemasan aktif.';

  @override
  String get trackCheckFailed =>
      'Tidak dapat menyemak permintaan anda. Mencuba semula secara automatik...';

  @override
  String get trackIdUnavailable => 'ID permintaan tidak tersedia.';

  @override
  String get trackCancelled =>
      'Permintaan anda telah dibatalkan. Pasukan penyelamat telah dibebaskan.';

  @override
  String trackUpdateFailed(String error) {
    return 'Tidak dapat mengemas kini permintaan anda: $error';
  }

  @override
  String get trackCurrentStatus => 'STATUS SEMASA';

  @override
  String get trackLastKnownEtaHeading => 'ANGGARAN TIBA TERAKHIR';

  @override
  String trackLastUpdated(String time) {
    return 'Dikemas kini pada: $time';
  }

  @override
  String get trackSavedInfoNotice =>
      'Ini ialah maklumat terakhir yang disimpan. Kemas kini langsung tidak tersedia buat sementara waktu.';

  @override
  String get trackLiveEtaMap => 'PETA ANGGARAN TIBA LANGSUNG';

  @override
  String get trackRescueProgress => 'KEMAJUAN PENYELAMATAN';

  @override
  String get trackUpdating => 'Mengemas kini permintaan...';

  @override
  String get trackIAmSafe => 'Saya Selamat';

  @override
  String trackAcknowledgedActive(String value) {
    return 'Anggaran tiba terakhir: $value';
  }

  @override
  String get stepperTitle => 'Kemajuan Permintaan';

  @override
  String get stepAcknowledged => 'Permintaan Diakui';

  @override
  String get stepAcknowledgedDesc => 'Permintaan kecemasan anda telah diakui.';

  @override
  String get stepAssigned => 'Pasukan Ditugaskan';

  @override
  String get stepAssignedDesc => 'Satu pasukan penyelamat telah ditugaskan.';

  @override
  String get stepOnTheWay => 'Dalam Perjalanan';

  @override
  String get stepOnTheWayDesc =>
      'Pasukan penyelamat sedang menuju ke lokasi anda.';

  @override
  String get stepCompleted => 'Penyelamatan Selesai';

  @override
  String get stepCompletedDesc => 'Operasi menyelamat telah selesai.';

  @override
  String get stepWaiting => 'Menunggu kemas kini';

  @override
  String get stepTimeNotRecorded => 'Masa tidak direkodkan';

  @override
  String get mapLocationUnavailable => 'Lokasi tidak tersedia';

  @override
  String get mapAppearsWhenGps =>
      'Peta akan dipaparkan apabila koordinat GPS tersedia daripada peranti anda atau pasukan penyelamat.';

  @override
  String get mapNotAvailable => 'Peta tidak tersedia';

  @override
  String get mapAppearsWhenAvailable =>
      'Peta dipaparkan apabila lokasi GPS anda atau lokasi pasukan penyelamat tersedia.';

  @override
  String get mapCheckingTeam => 'Menyemak lokasi pasukan penyelamat...';

  @override
  String get mapTeamUnavailableTemp =>
      'Lokasi langsung pasukan tidak tersedia buat sementara waktu.';

  @override
  String get mapTeamNotShared =>
      'Lokasi anda dipaparkan. Pasukan penyelamat belum berkongsi lokasi langsung.';

  @override
  String mapTeamUpdated(String time) {
    return 'Lokasi pasukan dikemas kini: $time';
  }

  @override
  String get mapTeamFetchFailed =>
      'Tidak dapat mendapatkan lokasi pasukan terkini.';

  @override
  String get etaNotAvailableYet => 'Anggaran tiba belum tersedia';

  @override
  String get etaLessThanMinute => 'kurang daripada 1 min';

  @override
  String etaMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String etaLastKnown(String value) {
    return 'Anggaran tiba terakhir: $value';
  }

  @override
  String etaAbout(String value) {
    return 'Anggaran tiba: kira-kira $value';
  }

  @override
  String etaPlain(String value) {
    return 'Anggaran tiba: $value';
  }

  @override
  String get etaOfflineSaved =>
      'Luar talian. Memaparkan maklumat terakhir yang disimpan.';

  @override
  String etaOfflineUpdated(String time) {
    return 'Luar talian. Dikemas kini pada $time.';
  }

  @override
  String get etaEstimatedFromDistance =>
      'Dianggar berdasarkan jarak. Pasukan akan mengesahkan.';

  @override
  String get etaNoTeamAssigned =>
      'Pasukan penyelamat belum ditugaskan. Pasukan akan dipaparkan pada peta selepas ditugaskan.';

  @override
  String get etaTeamLocationNotYet =>
      'Lokasi pasukan penyelamat belum tersedia.';

  @override
  String get etaTeamLocationNotYetYours =>
      'Lokasi pasukan penyelamat belum tersedia. Lokasi anda dipaparkan.';

  @override
  String etaTeamLastSeen(String time) {
    return 'Lokasi pasukan kali terakhir dilihat pada $time.';
  }

  @override
  String etaTeamUpdated(String time) {
    return 'Lokasi pasukan dikemas kini pada $time.';
  }

  @override
  String get etaNoGps => 'Lokasi GPS anda tidak tersedia pada permintaan ini.';

  @override
  String get safeNotYet => 'Belum lagi';

  @override
  String get safeTitle => 'Saya selamat';

  @override
  String get safeIntro =>
      'Pilih yang paling menggambarkan keadaan anda. Ini akan mengemas kini permintaan menyelamat aktif anda.';

  @override
  String get safeAtHome => 'Selamat di Rumah';

  @override
  String get safeAtHomeDesc =>
      'Saya selamat dan tidak lagi memerlukan pasukan penyelamat.';

  @override
  String get safeAtHomeConfirmButton => 'Sahkan saya selamat di rumah';

  @override
  String get safeAtHomeDialogTitle => 'Sahkan anda selamat di rumah?';

  @override
  String get safeAtHomeDialogBody =>
      'Permintaan menyelamat anda akan dibatalkan dan penyelamat yang ditugaskan akan dibebaskan.';

  @override
  String get safeYes => 'Ya, saya selamat';

  @override
  String get safeArrivedPps => 'Tiba di PPS';

  @override
  String get safeArrivedPpsDesc =>
      'Saya telah tiba di pusat pemindahan sementara (PPS).';

  @override
  String get safeArrivedPpsConfirmButton => 'Sahkan ketibaan di PPS';

  @override
  String get safeArrivedPpsDialogTitle => 'Sahkan ketibaan di PPS?';

  @override
  String get safeArrivedPpsDialogBody =>
      'Permintaan menyelamat anda akan ditutup. Anda kemudian boleh menunjukkan pas QR anda untuk pendaftaran masuk PPS.';

  @override
  String get safeConfirmArrival => 'Sahkan ketibaan';

  @override
  String get qrTitle => 'Pas QR PPS';

  @override
  String get qrArrivalConfirmed => 'Anda telah mengesahkan ketibaan anda';

  @override
  String get qrShowToTeam =>
      'Tunjukkan pas QR ini kepada pasukan pendaftaran PPS.';

  @override
  String get qrKeepAvailable => 'Sediakan pas ini untuk pendaftaran masuk PPS.';

  @override
  String get qrPreparing => 'Menyediakan pas PPS peribadi anda...';

  @override
  String get qrUnavailable => 'Pas PPS peribadi anda tidak tersedia.';

  @override
  String get qrCheckConnection => 'Sila semak sambungan anda dan cuba lagi.';

  @override
  String get qrPersonalPass => 'Pas PPS Peribadi';

  @override
  String get qrOfflineCached =>
      'Pas tersimpan luar talian — pengesahan dalam talian diperlukan sebelum pendaftaran masuk PPS.';

  @override
  String get qrShowToRegistration =>
      'Tunjukkan kod QR ini kepada pasukan pendaftaran PPS.';

  @override
  String qrHouseholdSize(int count) {
    return 'Saiz isi rumah: $count';
  }

  @override
  String get qrRefresh => 'Muat semula pas';

  @override
  String get qrDisclaimer =>
      'Pas ini mengenal pasti akaun penduduk anda. Ia tidak bermakna anda telah didaftarkan masuk.';

  @override
  String get qrSignInRequired => 'Sila log masuk untuk mengakses pas PPS anda.';

  @override
  String get qrInvalid => 'Pelayan memulangkan pas PPS yang tidak sah.';

  @override
  String get quickTitle => 'KEMAS KINI PANTAS';

  @override
  String get quickIntro =>
      'Ketik sekali untuk memberitahu pasukan penyelamat anda apa yang telah berubah.';

  @override
  String get quickWaterRising => 'Air Meningkat';

  @override
  String get quickWaterRisingDesc =>
      'Paras air semakin meningkat di lokasi kami.';

  @override
  String get quickInjured => 'Ada Orang Cedera';

  @override
  String get quickInjuredDesc =>
      'Ada orang cedera di sini dan memerlukan bantuan perubatan.';

  @override
  String get quickNeedMedicine => 'Perlukan Ubat';

  @override
  String get quickNeedMedicineDesc => 'Kami memerlukan ubat.';

  @override
  String get quickMoved => 'Kami Telah Berpindah';

  @override
  String get quickMovedDesc =>
      'Kami telah berpindah dari lokasi dalam permintaan kami.';

  @override
  String get quickSaveFailed =>
      'Kemas kini tidak dapat disimpan pada peranti ini.';

  @override
  String get quickNotAccepted =>
      'Pasukan penyelamat tidak dapat menerima kemas kini ini. Permintaan anda mungkin tidak lagi aktif.';

  @override
  String quickSendFailedType(String label) {
    return 'Tidak dapat menghantar \"$label\". Sila cuba lagi.';
  }

  @override
  String get quickSendFailed => 'Tidak dapat menghantar kemas kini.';

  @override
  String quickSavedOffline(String label, String time) {
    return '\"$label\" disimpan pada $time. Ia akan dihantar secara automatik apabila anda kembali dalam talian.';
  }

  @override
  String quickSent(String label, String time) {
    return '\"$label\" dihantar kepada pasukan penyelamat pada $time.';
  }

  @override
  String quickResultQueued(String label, String time) {
    return '$label: dalam baris gilir pada $time';
  }

  @override
  String quickResultSent(String label, String time) {
    return '$label: dihantar pada $time';
  }

  @override
  String get quickOfflineNotice =>
      'Anda di luar talian. Kemas kini ini disimpan pada telefon anda dan akan dihantar secara automatik apabila anda kembali dalam talian.';

  @override
  String get quickSendBySms => 'Hantar melalui SMS sekarang';

  @override
  String get quickSmsUnavailable =>
      'Peranti ini tidak dapat membuka aplikasi SMS. Kemas kini anda kekal dalam baris gilir dan akan dihantar apabila anda dalam talian.';

  @override
  String get guidanceTitle => 'PANDUAN KESELAMATAN AI';

  @override
  String guidanceSavedOffline(int done, int total) {
    return 'Disimpan luar talian • $done/$total selesai';
  }

  @override
  String get guidanceSituation =>
      'Situasi anda (ketik untuk menyesuaikan senarai semak):';

  @override
  String get shareTitle => 'Kongsi Lokasi Saya';

  @override
  String get shareGetting => 'Mendapatkan lokasi anda...';

  @override
  String get shareSubtitle =>
      'Menghantar pautan peta lokasi anda sekarang kepada keluarga melalui WhatsApp, SMS atau mana-mana aplikasi.';

  @override
  String get shareOffNote =>
      'Perkongsian Lokasi dimatikan dalam Tetapan. Lokasi anda tidak akan dikongsi.';

  @override
  String get shareOffError =>
      'Perkongsian Lokasi dimatikan. Hidupkannya dalam Tetapan untuk berkongsi pautan lokasi anda.';

  @override
  String get shareNoLocation =>
      'Lokasi anda belum tersedia. Hidupkan GPS dan kebenaran lokasi, kemudian cuba lagi.';

  @override
  String get shareSheetSubject => 'Lokasi saya daripada ResQFlood';

  @override
  String get shareShared => 'Pautan lokasi dikongsi.';

  @override
  String get shareMenuFailed =>
      'Tidak dapat membuka menu kongsi. Sila cuba lagi.';

  @override
  String get areaTitle => 'Muat turun kawasan saya';

  @override
  String get areaWebOnly =>
      'Muat turun luar talian hanya tersedia dalam aplikasi telefon.';

  @override
  String get areaIntro =>
      'Simpan kawasan anda supaya ResQFlood masih membantu apabila tiada internet: peta, PPS, jalan terhalang, tip keselamatan dan model kedalaman air.';

  @override
  String get areaLocationOffNotice =>
      'Lokasi dimatikan, jadi kawasan lalai (Shah Alam) dipilih. Hidupkan lokasi dan tekan \"Guna lokasi saya\".';

  @override
  String get areaDefaultLabel => 'Shah Alam (lalai)';

  @override
  String areaMyLocationLabel(String lat, String lng) {
    return 'Lokasi saya ($lat, $lng)';
  }

  @override
  String get areaChoose => 'Pilih kawasan anda';

  @override
  String get areaChooseNew => 'Muat turun kawasan baharu';

  @override
  String get areaFindingLocation => 'Mencari lokasi anda...';

  @override
  String get areaUseMyLocation => 'Guna lokasi saya';

  @override
  String get areaHowFar => 'Sejauh mana di sekeliling?';

  @override
  String areaEstimate(int maxZoom, int minZoom, String size, int tiles) {
    return 'Kira-kira $tiles jubin peta (zum $minZoom-$maxZoom), kira-kira $size.';
  }

  @override
  String get areaLargeNotice =>
      'Kawasan ini besar, jadi zum peta paling terperinci ditinggalkan untuk memastikan muat turun kecil.';

  @override
  String get areaDownload => 'Muat turun kawasan';

  @override
  String get areaDownloadReplace => 'Muat turun dan gantikan kawasan tersimpan';

  @override
  String get areaWifiNote =>
      'Gunakan Wi-Fi jika boleh. Data peta © OpenStreetMap contributors.';

  @override
  String areaProgress(int percent, String size) {
    return '$percent% · $size disimpan';
  }

  @override
  String areaTilesProgress(int done, int total) {
    return 'Jubin peta: $done / $total';
  }

  @override
  String get areaCancelDownload => 'Batalkan muat turun';

  @override
  String get areaCancelled => 'Muat turun dibatalkan. Tiada apa-apa diubah.';

  @override
  String get areaSavedTitle => 'Kawasan dimuat turun';

  @override
  String areaSavedRadius(int km, String label) {
    return '$label, $km km di sekeliling';
  }

  @override
  String areaSavedOn(String date) {
    return 'Disimpan pada $date';
  }

  @override
  String get areaRowMap => 'Peta';

  @override
  String areaRowMapValue(int maxZoom, int minZoom, int tiles) {
    return '$tiles jubin (zum $minZoom-$maxZoom)';
  }

  @override
  String areaRowMapMissing(String missing, String value) {
    return '$value, $missing tiada';
  }

  @override
  String get areaRowShelters => 'PPS';

  @override
  String get areaRowBlockedRoads => 'Jalan terhalang';

  @override
  String get areaRowSafetyTips => 'Tip keselamatan';

  @override
  String get areaRowTopics => 'Topik kecemasan';

  @override
  String get areaRowDepthModel => 'Model kedalaman';

  @override
  String areaDepthSaved(String size) {
    return 'Disimpan ($size)';
  }

  @override
  String get areaDepthPlaceholder =>
      'Disimpan, tetapi ia hanya pemegang tempat. Anda akan memilih kedalaman air secara manual.';

  @override
  String get areaDepthMissing =>
      'Tidak tersedia. Anda akan memilih kedalaman air secara manual.';

  @override
  String get areaShowMap => 'Tunjuk peta luar talian';

  @override
  String get areaHideMap => 'Sembunyi peta luar talian';

  @override
  String get areaDelete => 'Padam kawasan dimuat turun';

  @override
  String get areaDeleteTitle => 'Padam kawasan yang dimuat turun?';

  @override
  String get areaDeleteBody =>
      'Peta, senarai PPS, jalan terhalang, tip keselamatan, topik dan model kedalaman yang disimpan akan dibuang daripada telefon ini. Anda boleh memuat turunnya semula kemudian.';

  @override
  String areaDeleted(String size) {
    return 'Kawasan dimuat turun dipadam. $size dibebaskan.';
  }

  @override
  String get areaDeleteFailed => 'Tidak dapat memadam kawasan. Cuba lagi.';

  @override
  String areaSavedShelters(int count) {
    return 'PPS tersimpan ($count)';
  }

  @override
  String get areaNoShelters => 'Tiada PPS di kawasan ini.';

  @override
  String areaShelterSubtitle(String address, int count, String status) {
    return '$address\n$count tempat kosong · $status (semasa disimpan)';
  }

  @override
  String areaSavedRoads(int count) {
    return 'Jalan terhalang tersimpan ($count)';
  }

  @override
  String get areaNoRoads => 'Tiada jalan terhalang di kawasan ini.';

  @override
  String get floodTierClosedAll => 'Ditutup kepada Semua Kenderaan';

  @override
  String get floodTierClosedLight =>
      'Ditutup kepada Kenderaan Ringan / 4WD Sahaja';

  @override
  String get floodTierOneLane => 'Satu Lorong Banjir / Berhati-hati';

  @override
  String get floodTierPassable => 'Boleh Dilalui / Surut';

  @override
  String get floodCountClosedAll => 'Tutup Semua';

  @override
  String get floodCountClosedLight => 'Kenderaan Ringan Dihalang';

  @override
  String get floodCountOneLane => 'Satu Lorong';

  @override
  String get floodCountReceded => 'Surut';

  @override
  String get floodTypeFlash => 'Banjir Kilat';

  @override
  String get floodTypeRiver => 'Limpahan Sungai';

  @override
  String get floodTypeTidal => 'Banjir Air Pasang';

  @override
  String get floodTypeStanding => 'Air Bertakung/Surut';

  @override
  String get floodTrendRising => 'Meningkat';

  @override
  String get floodTrendStable => 'Stabil';

  @override
  String get floodTrendReceding => 'Menyurut';

  @override
  String get floodDepthAnkle => 'Buku lali';

  @override
  String get floodDepthKnee => 'Lutut';

  @override
  String get floodDepthWaist => 'Pinggang';

  @override
  String get floodDepthAboveWaist => 'Atas pinggang';

  @override
  String get floodCategoryFederal => 'Persekutuan (FT)';

  @override
  String get floodCategoryState => 'Negeri (J)';

  @override
  String get floodStageActive => 'Banjir Aktif';

  @override
  String get floodStageMonitoring => 'Dalam Pemantauan';

  @override
  String get floodStageReceding => 'Menyurut';

  @override
  String get floodStageReopened => 'Dibuka Semula';

  @override
  String get floodSourceOfficial => 'JKR Rasmi';

  @override
  String get floodSourceResponder => 'Disahkan Penyelamat';

  @override
  String get floodSourceResident => 'Menunggu Pengesahan';

  @override
  String get floodFilterType => 'Jenis banjir';

  @override
  String get floodFilterDistrict => 'Daerah';

  @override
  String get floodFilterTrend => 'Trend air';

  @override
  String get floodFilterCategory => 'Kategori jalan';

  @override
  String get floodFilterAll => 'Semua';

  @override
  String get floodFilterClear => 'Kosongkan tapisan';

  @override
  String get floodFilterNoMatch => 'Tiada jalan sepadan dengan tapisan ini.';

  @override
  String floodWaterDepth(String depth) {
    return 'Kedalaman air: $depth';
  }

  @override
  String floodOfficialDetour(String detour) {
    return 'Lencongan rasmi: $detour';
  }

  @override
  String floodDetour(String detour) {
    return 'Lencongan: $detour';
  }

  @override
  String floodOfflineSaved(String time) {
    return 'Luar talian. Disimpan $time.';
  }

  @override
  String floodVoteCounts(String still, String receded) {
    return 'Penduduk: $still masih banjir, $receded air surut';
  }

  @override
  String get floodRecheck => 'Menunggu penyelamat memeriksa semula';

  @override
  String get floodVoteStill => 'Masih Banjir';

  @override
  String get floodVoteReceded => 'Air Surut';

  @override
  String get floodVoteThanks => 'Terima kasih. Jawapan anda telah dikira.';

  @override
  String get floodVoteOffline =>
      'Luar talian: jawapan anda disimpan dan akan dihantar kemudian.';

  @override
  String get floodVoteAlready =>
      'Anda sudah menjawab untuk kemas kini jalan ini.';

  @override
  String get floodVoteUpdated =>
      'Jalan ini baru dikemas kini. Semak status baharu dahulu.';

  @override
  String get floodVoteFailed =>
      'Jawapan anda tidak diterima. Log masuk sebagai penduduk dan cuba lagi.';

  @override
  String get floodFormPassability => 'Siapa masih boleh lalu? (anggaran anda)';

  @override
  String get floodFormDepth => 'Kedalaman air';

  @override
  String get floodFormRouteNumber => 'Nombor laluan (pilihan)';

  @override
  String get floodFormKm => 'KM atau mercu tanda (pilihan)';

  @override
  String get floodFormCategory => 'Kategori jalan (pilihan)';

  @override
  String get floodDuplicateTitle => 'Sahkan Laporan Banjir Sedia Ada';

  @override
  String floodDuplicateBody(String road, String metres) {
    return '$road sudah dilaporkan kira-kira $metres m dari anda. Jika ia jalan yang sama, sahkan laporan itu dan jangan hantar laporan baharu.';
  }

  @override
  String get floodDuplicateUnverified => 'Jalan yang menunggu pengesahan';

  @override
  String get floodDuplicateOther => 'Jalan lain, hantar laporan saya';

  @override
  String routeCautionRoad(String road, String details) {
    return 'Pandu dengan berhati-hati di $road: $details';
  }

  @override
  String routeSaferVehicle(String roads) {
    return 'Kenderaan ringan tidak boleh melalui $roads. Hanya 4WD atau kenderaan tinggi boleh lalu.';
  }
}
