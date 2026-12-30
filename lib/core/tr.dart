// Bahasa Melayu for the SOS, tracking and safety screens.
// English text is the key. Text that has no translation stays in English.
import 'package:flutter/material.dart';

/// [english] in the app's language.
String tr(BuildContext context, String english) {
  final code = Localizations.maybeLocaleOf(context)?.languageCode;
  return code == 'ms' ? (_ms[english] ?? english) : english;
}

/// A [Text] that follows the app's language. It can stay `const`.
class TrText extends StatelessWidget {
  const TrText(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) =>
      Text(tr(context, text), style: style, textAlign: textAlign);
}

const Map<String, String> _ms = {
  // SOS form
  'Request Emergency Help': 'Minta Bantuan Kecemasan',
  'Tell us what is happening': 'Beritahu kami apa yang berlaku',
  'Describe your situation in Bahasa Melayu or English. AI can auto-fill the help type and number of people for you.':
      'Terangkan keadaan anda dalam Bahasa Melayu atau Inggeris. AI boleh mengisi jenis bantuan dan bilangan orang untuk anda.',
  'Describe your situation': 'Terangkan keadaan anda',
  'Analyzing with AI...': 'AI sedang menganalisis...',
  'Auto-Fill Details with AI': 'Isi Butiran dengan AI',
  'Your location': 'Lokasi anda',
  'Enter your address or current location': 'Masukkan alamat atau lokasi semasa',
  'Please enter your location.': 'Sila masukkan lokasi anda.',
  'Help / Emergency type': 'Jenis bantuan / kecemasan',
  'Number of people affected': 'Bilangan orang terjejas',
  'Enter number of people': 'Masukkan bilangan orang',
  'Enter a number of at least 1.': 'Masukkan sekurang-kurangnya 1.',
  'Who needs help?': 'Siapa yang perlukan bantuan?',
  'Select everyone who needs help. Some chips may be selected from your household profile. You can change them.':
      'Pilih semua yang perlukan bantuan. Sebahagian mungkin dipilih daripada profil isi rumah. Anda boleh mengubahnya.',
  'Medical assistance is needed': 'Bantuan perubatan diperlukan',
  'Evacuation': 'Pemindahan',
  'Walking Support': 'Bantuan Berjalan',
  'Water Inside House': 'Air Masuk Rumah',
  'Flooding': 'Banjir',
  'Trapped': 'Terperangkap',
  'Medical emergency': 'Kecemasan perubatan',
  'Other': 'Lain-lain',
  'Elderly': 'Warga emas',
  'Child': 'Kanak-kanak',
  'Disabled': 'OKU',
  'Pregnant': 'Hamil',
  'Pets': 'Haiwan peliharaan',
  'Quick SOS (send my GPS now)': 'SOS Pantas (hantar GPS saya sekarang)',
  'Send Quick SOS?': 'Hantar SOS Pantas?',
  'Your GPS location will be sent to rescuers now.':
      'Lokasi GPS anda akan dihantar kepada penyelamat sekarang.',
  'Cancel': 'Batal',
  'Send now': 'Hantar sekarang',
  'GPS is not ready. Wait a moment, or fill in the form below.':
      'GPS belum sedia. Tunggu sebentar, atau isi borang di bawah.',
  // Send options
  'Add GPS': 'Tambah GPS',
  'GPS attached': 'GPS dilampirkan',
  'Send Rescue Request': 'Hantar Permintaan Bantuan',
  'Save Rescue Request for Sync': 'Simpan Permintaan untuk Dihantar',
  'Saving / sending...': 'Menyimpan / menghantar...',
  'Send by SMS Instead': 'Hantar melalui SMS',
  'Open SMS Again': 'Buka SMS Semula',
  'SMS needs a mobile signal. You must press Send in your SMS app.':
      'SMS memerlukan isyarat telefon. Anda mesti tekan Hantar dalam aplikasi SMS.',
  'Open SMS application?': 'Buka aplikasi SMS?',
  'Open SMS': 'Buka SMS',
  // Confirmation
  'Rescue request': 'Permintaan bantuan',
  'Saved — confirmation pending': 'Disimpan — menunggu pengesahan',
  'Request received by server': 'Permintaan diterima pelayan',
  'Case ID': 'ID Kes',
  'Use this same case ID when contacting responders.':
      'Gunakan ID kes ini apabila menghubungi penyelamat.',
  'Return to Home': 'Kembali ke Utama',
  'View active request': 'Lihat permintaan aktif',
  // Tracking
  'Active Request': 'Permintaan Aktif',
  'You do not have an active emergency request.':
      'Anda tiada permintaan kecemasan yang aktif.',
  'Your request is being tracked': 'Permintaan anda sedang dijejaki',
  'CURRENT STATUS': 'STATUS SEMASA',
  'LAST-KNOWN ETA': 'ANGGARAN KETIBAAN',
  'LIVE ETA MAP': 'PETA KETIBAAN LANGSUNG',
  'RESCUE PROGRESS': 'KEMAJUAN MENYELAMAT',
  'I Am Safe': 'Saya Selamat',
  'I am safe': 'Saya selamat',
  'Updating request...': 'Mengemas kini...',
  'Request Progress': 'Kemajuan Permintaan',
  'Request Acknowledged': 'Permintaan Diterima',
  'Team Assigned': 'Pasukan Ditugaskan',
  'On the Way': 'Dalam Perjalanan',
  'Rescue Completed': 'Menyelamat Selesai',
  'Waiting for update': 'Menunggu kemas kini',
  'Choose what best describes your situation. This will update your active rescue request.':
      'Pilih keadaan anda. Ini akan mengemas kini permintaan bantuan anda.',
  'Safe at Home': 'Selamat di Rumah',
  'I am safe and no longer need a rescue team.':
      'Saya selamat dan tidak lagi perlukan pasukan penyelamat.',
  'Confirm I am safe at home': 'Sahkan saya selamat di rumah',
  'Arrived at PPS': 'Tiba di PPS',
  'I have reached a temporary relief centre (PPS).':
      'Saya telah tiba di pusat pemindahan sementara (PPS).',
  'Confirm arrival at PPS': 'Sahkan tiba di PPS',
  'Not yet': 'Belum',
  'Water Rising': 'Air Naik',
  'Someone Injured': 'Ada Yang Cedera',
  'Need Medicine': 'Perlu Ubat',
  'We Have Moved': 'Kami Sudah Berpindah',
  'QUICK UPDATES': 'KEMAS KINI PANTAS',
  'Tap once to tell your rescue team what has changed.':
      'Tekan sekali untuk beritahu pasukan penyelamat apa yang berubah.',
  'Send by SMS now': 'Hantar SMS sekarang',
  'Share My Location': 'Kongsi Lokasi Saya',
  'Getting your location...': 'Mendapatkan lokasi...',
};
