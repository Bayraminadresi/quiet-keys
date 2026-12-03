/// Settings app strings in English and Turkish. English is the default.
class S {
  static String lang = 'en';
  static String _t(String en, String tr) => lang == 'tr' ? tr : en;

  static const appName = 'Harf';
  static const appVersion = '1.0.0';
  static const license = 'MIT';

  static String get tagline => _t('Turkish F and Q keyboard', 'Türkçe F ve Q klavye');
  static String get setup => _t('Setup', 'Kurulum');
  static String get step1 => _t('Turn on Harf', 'Harf\'i etkinleştir');
  static String get step1Body => _t('Switch Harf on in the keyboard list.', 'Klavye listesinde Harf\'i aç.');
  static String get step2 => _t('Choose Harf', 'Harf\'i seç');
  static String get step2Body => _t('Make Harf the keyboard you type with.', 'Yazarken kullanılan klavye Harf olsun.');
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
        '• Hold a key for accents and digits\n• Double-tap ⇧ for caps lock\n• Slide on space to move the cursor\n• Hold space or 🌐 to pick another keyboard',
        '• Aksan ve rakam için tuşa basılı tut\n• Büyük harf kilidi için ⇧ tuşuna iki kez dokun\n• İmleci taşımak için boşlukta kaydır\n• Başka klavye seçmek için boşluğa ya da 🌐 tuşuna basılı tut',
      );

  static String get privacy => _t('Privacy', 'Gizlilik');
  static String get privacyBody => _t(
        'Harf has no internet permission. It does not save, learn from or send anything you type.',
        'Harf\'in internet izni yok. Yazdığın hiçbir şeyi kaydetmez, öğrenmez, göndermez.',
      );
  static String get about => _t('Version', 'Sürüm');
}
