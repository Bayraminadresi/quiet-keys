import 'package:flutter/foundation.dart';

/// Settings app strings in English and Turkish. English is the default.
class S {
  static String lang = 'en';
  static String _t(String en, String tr) => lang == 'tr' ? tr : en;

  /// The app listens here so a language picked in the tour applies everywhere at once.
  static final langChanged = ValueNotifier<String>('en');
  static void setLang(String l) {
    lang = l;
    langChanged.value = l;
  }

  static const appName = 'Quiet Keys';
  static const appVersion = '1.3.0';
  static const license = 'MIT';

  static String get tagline => _t('Turkish F and Q keyboard', 'Türkçe F ve Q klavye');
  static String get setup => _t('Setup', 'Kurulum');
  static String get step1 => _t('Turn on Quiet Keys', 'Quiet Keys\'i etkinleştir');
  static String get step1Body => _t('Switch Quiet Keys on in the keyboard list.', 'Klavye listesinde Quiet Keys\'i aç.');
  static String get step2 => _t('Choose Quiet Keys', 'Quiet Keys\'i seç');
  static String get step2Body => _t('Make Quiet Keys the keyboard you type with.', 'Yazarken kullanılan klavye Quiet Keys olsun.');
  static String get open => _t('Open', 'Aç');
  static String get choose => _t('Choose', 'Seç');
  static String get done => _t('Done', 'Tamam');
  static String get tryHere => _t('Try it here', 'Burada dene');

  static String get layout => _t('Layout', 'Düzen');
  static String get switchBetween => _t('Globe key switches between', 'Dünya tuşu bunlar arasında geçer');
  static String get layoutF => 'Türkçe F';
  static String get layoutTrQ => 'Türkçe Q';
  static String get layoutQ => _t('English Q (QWERTY)', 'İngilizce Q (QWERTY)');

  static String get typing => _t('Typing', 'Yazma');
  static String get numberRow => _t('Number row', 'Sayı satırı');
  static String get numberRowBody => _t('Digits above the letters. Without it, hold a top-row key.', 'Harflerin üstünde rakamlar. Kapalıyken üst sıradaki tuşa basılı tut.');
  static String get autoCaps => _t('Auto capitals', 'Otomatik büyük harf');
  static String get autoCapsBody => _t('Capital letter at the start of a sentence.', 'Cümle başında büyük harf.');
  static String get doubleSpace => _t('Double-space full stop', 'Çift boşlukla nokta');
  static String get doubleSpaceBody => _t('Two spaces type ". "', 'İki boşluk ". " yazar');

  static String get feedback => _t('Key press', 'Tuşa basınca');
  static String get vibrate => _t('Vibrate', 'Titreşim');
  static String get sound => _t('Sound', 'Ses');

  static String get look => _t('Appearance', 'Görünüm');
  static String get theme => _t('Theme', 'Tema');
  static String get themeSystem => _t('System', 'Sistem');
  static String get themeLight => _t('Light', 'Açık');
  static String get themeDark => _t('Dark', 'Koyu');
  static String get keyHeight => _t('Key height', 'Tuş yüksekliği');
  static String get small => _t('Small', 'Küçük');
  static String get medium => _t('Medium', 'Orta');
  static String get large => _t('Large', 'Büyük');

  static String get language => _t('App language', 'Uygulama dili');

  static String get tips => _t('Tips', 'İpuçları');
  static String get tipsBody => _t(
        '• Hold space, then move your finger anywhere on the keyboard to move the cursor. Tap with a second finger to start selecting.\n• Slide left from ⌫ to delete whole words\n• Hold the comma key to type by voice\n• Hold a key for accents and digits\n• Double-tap ⇧ for caps lock\n• Hold 🌐 to pick another keyboard',
        '• Boşluğa basılı tut, sonra parmağını klavyenin her yerinde gezdirerek imleci taşı. Seçmeye başlamak için ikinci parmakla dokun.\n• Bütün kelimeleri silmek için ⌫ tuşundan sola kaydır\n• Sesle yazmak için virgül tuşuna basılı tut\n• Aksan ve rakam için tuşa basılı tut\n• Büyük harf kilidi için ⇧ tuşuna iki kez dokun\n• Başka klavye seçmek için 🌐 tuşuna basılı tut',
      );

  static String get voice => _t('Voice typing', 'Sesle yazma');
  static String get voiceBody => _t(
        'Hold the comma key and speak. Your speech is turned into text on the phone by Android\'s on-device recognizer; nothing is sent anywhere.',
        'Virgül tuşuna basılı tut ve konuş. Konuşman Android\'in cihaz üstü tanıyıcısıyla telefonda metne çevrilir; hiçbir yere gönderilmez.',
      );
  static String get mic => _t('Microphone', 'Mikrofon');
  static String get micBody => _t('Needed to hear you while you dictate.', 'Sesle yazarken seni duymak için gerekli.');
  static String get allow => _t('Allow', 'İzin ver');
  static String get openSettings => _t('Settings', 'Ayarlar');
  static String get pack => _t('Offline speech pack', 'Çevrimdışı ses paketi');
  static String get packInstalled => _t('Installed on this phone.', 'Bu telefonda yüklü.');
  static String get packDownloading => _t('Android is downloading it…', 'Android indiriyor…');
  static String get packAvailable => _t('Android downloads it once. Quiet Keys itself never goes online.', 'Android bir kez indirir. Quiet Keys\'in kendisi hiç internete çıkmaz.');
  static String get packUnknown => _t('Android could not tell. Try voice typing; if it asks for a pack, download it here.', 'Android bilgi vermedi. Sesle yazmayı dene; paket isterse buradan indir.');
  static String get packUnsupported => _t('This phone\'s recognizer has no offline pack for this language.', 'Bu telefonun tanıyıcısında bu dil için çevrimdışı paket yok.');
  static String get download => _t('Download', 'İndir');
  static String get needsAndroid12 => _t('Voice typing needs Android 12 or newer.', 'Sesle yazma için Android 12 veya üstü gerekir.');
  static String get noOnDevice => _t(
        'This phone has no on-device speech recognizer. Updating "Speech Services by Google" from the Play Store usually adds it.',
        'Bu telefonda cihaz üstü ses tanıyıcı yok. Play Store\'dan "Speech Services by Google" uygulamasını güncellemek genelde ekler.',
      );
  static String get voiceLang => _t('Voice language', 'Konuşma dili');

  // First-run tour.
  static String get skip => _t('Skip', 'Geç');
  static String get next => _t('Next', 'İleri');
  static String get start => _t('Get started', 'Başla');
  static String get showIntro => _t('Show the intro again', 'Tanıtımı tekrar göster');
  static String get welcomeTitle => _t('Welcome to Quiet Keys', "Quiet Keys'e hoş geldin");
  static String get welcomeText => _t(
        'A Turkish keyboard with F and Q layouts that works without the internet. Pick a language to start.',
        'İnternetsiz çalışan, F ve Q düzenli Türkçe klavye. Başlamak için bir dil seç.',
      );
  static String get tourLayoutsTitle => _t('F, Turkish Q or QWERTY', 'F, Türkçe Q ya da QWERTY');
  static String get tourLayoutsText => _t(
        'Tap the globe key to switch layouts. Choose which ones it cycles through in Settings.',
        "Düzen değiştirmek için dünya tuşuna dokun. Hangi düzenler arasında geçeceğini Ayarlar'da seçersin.",
      );
  static String get tourTrackpadTitle => _t('Hold space to move the cursor', 'İmleç için boşluğa basılı tut');
  static String get tourTrackpadText => _t(
        'The letters fade and the whole keyboard becomes a trackpad. Tap with a second finger to start selecting.',
        'Harfler kaybolur, klavyenin tamamı bir dokunmatik yüzeye döner. Seçmeye başlamak için ikinci parmakla dokun.',
      );
  static String get tourDeleteTitle => _t('Slide from ⌫ to delete words', 'Kelime silmek için ⌫ tuşundan kaydır');
  static String get tourDeleteText => _t(
        'Slide left and whole words light up. Lift your finger to delete them, or slide back to keep them.',
        'Sola kaydırdıkça bütün kelimeler seçilir. Parmağını kaldırınca silinir; geri kaydırırsan kalır.',
      );
  static String get tourVoiceTitle => _t('Hold comma to type by voice', 'Sesle yazmak için virgüle basılı tut');
  static String get tourVoiceText => _t(
        'Speak and the words appear as you talk. ✓ puts them in. The speech is turned into text on the phone.',
        'Konuştukça kelimeler belirir. ✓ metni ekler. Ses telefonun içinde metne çevrilir.',
      );
  static String get tourPrivacyTitle => _t('What you type stays with you', 'Yazdıkların sende kalır');
  static String get tourPrivacyText => _t(
        'Quiet Keys has no internet permission and keeps nothing you type or say. Next, turn Quiet Keys on and choose it.',
        "Quiet Keys'in internet izni yok; yazdığın ya da söylediğin hiçbir şeyi saklamaz. Sırada Quiet Keys'i etkinleştirip seçmek var.",
      );
  static String get chipNoInternet => _t('No internet', 'İnternet yok');
  static String get chipNothingSaved => _t('No logging', 'Kayıt yok');
  static String get chipVoiceOnPhone => _t('Voice on device', 'Ses cihazda');
  static String get chipOpenSource => _t('Open source', 'Açık kaynak');

  static String get privacy => _t('Privacy', 'Gizlilik');
  static String get privacyBody => _t(
        'Quiet Keys has no internet permission. It does not save, learn from or send anything you type or say.',
        'Quiet Keys\'in internet izni yok. Yazdığın ya da söylediğin hiçbir şeyi kaydetmez, öğrenmez, göndermez.',
      );
  static String get about => _t('Version', 'Sürüm');
}
