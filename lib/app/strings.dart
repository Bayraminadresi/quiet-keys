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
  static const appVersion = '1.25.1';
  static const license = 'MIT';

  static String get tagline =>
      _t('Turkish F and Q keyboard', 'Türkçe F ve Q klavye');
  static String get setup => _t('Setup', 'Kurulum');
  static String get step1 =>
      _t('Turn on Quiet Keys', 'Quiet Keys\'i etkinleştir');
  static String get step1Body => _t(
    'Switch Quiet Keys on in the keyboard list.',
    'Klavye listesinde Quiet Keys\'i aç.',
  );
  static String get step2 => _t('Choose Quiet Keys', 'Quiet Keys\'i seç');
  static String get step2Body => _t(
    'Make Quiet Keys the keyboard you type with.',
    'Yazarken kullanılan klavye Quiet Keys olsun.',
  );
  static String get open => _t('Open', 'Aç');
  static String get choose => _t('Choose', 'Seç');
  static String get done => _t('Done', 'Tamam');
  static String get tryHere => _t('Try it here', 'Burada dene');

  static String get layout => _t('Layout', 'Düzen');
  static String get switchBetween => _t('Hold ?123 to switch between', "?123 tuşuna basılı tutunca bunlar arasında geçersin");
  static String get layoutF => 'Türkçe F';
  static String get layoutTrQ => 'Türkçe Q';
  static String get layoutQ => _t('English Q (QWERTY)', 'İngilizce Q (QWERTY)');

  static String get typing => _t('Typing', 'Yazma');
  static String get numberRow => _t('Number row', 'Sayı satırı');
  static String get numberRowBody => _t(
    'Digits 1 to 0 along the top of the keyboard. When off, hold a top-row key for a digit.',
    'Klavyenin en üstünde 1–0 rakamları. Kapalıyken rakam için üst sıradaki harfe basılı tut.',
  );
  static String get autoCaps => _t('Auto capitals', 'Otomatik büyük harf');
  static String get autoCapsBody => _t(
    'Capital letter at the start of a sentence.',
    'Cümle başında büyük harf.',
  );
  static String get doubleSpace =>
      _t('Double-space full stop', 'Çift boşlukla nokta');
  static String get doubleSpaceBody =>
      _t('Two spaces type ". "', 'İki boşluk ". " yazar');

  static String get feedback => _t('Key press', 'Tuşa basınca');
  static String get vibrate => _t('Vibrate', 'Titreşim');
  static String get sound => _t('Sound', 'Ses');
  static String get glide => _t('Glide typing', 'Kaydırarak yazma');
  static String get glideBody => _t(
    'Slide your finger over the letters of a word without lifting it. Other words it could be appear in the strip; ⌫ takes the word back.',
    'Parmağını kaldırmadan kelimenin harflerinin üstünden geçir. Olabilecek diğer kelimeler şeritte çıkar; ⌫ kelimeyi geri alır.',
  );
  static String get spell => _t('Red line under typos', 'Yanlış kelimenin altındaki kırmızı çizgi');
  static String get spellOurs => _t(
    'Drawn by Quiet Keys: tapping the word opens no box, so you can fix it yourself.',
    'Quiet Keys çiziyor: kelimeye dokununca pencere açılmaz, kendin düzeltirsin.',
  );
  static String get spellOther => _t(
    'Drawn by another app, which opens a box when you tap the word. To stop that, tap here and choose Quiet Keys as the spell checker.',
    'Başka bir uygulama çiziyor ve kelimeye dokununca pencere açılıyor. Açılmasın diye buraya dokun, yazım denetleyici olarak Quiet Keys\'i seç.',
  );
  static String get spellOff => _t(
    'Off in Android\'s settings. Tap to open them.',
    'Android ayarlarında kapalı. Açmak için dokun.',
  );
  static String get split => _t('Split keyboard', 'Bölünmüş klavye');
  static String get splitOff => _t('Off', 'Kapalı');
  static String get splitSideways => _t('Sideways', 'Yan tutunca');
  static String get splitAlways => _t('Always', 'Her zaman');
  static String get deleteDust => _t('Dust when deleting', 'Silerken toz efekti');
  static String get deleteDustBody => _t(
    'Deleted letters crumble into little grains above the keys.',
    'Silinen harfler tuşların üstünde küçük parçalara ayrılıp savrulur.',
  );
  static String get vibrateStyle => _t('Vibration feel', 'Titreşim hissi');
  static String get vibrateLight => _t('Light', 'Hafif');
  static String get vibrateClick => _t('Click', 'Tık');
  static String get vibrateRich => _t('Rich', 'Doygun');
  static String get vibrateCrisp => _t('Crisp', 'Keskin');
  static String get vibrateStrength => _t('Strength', 'Yoğunluk');
  static String get vibrateLength => _t('Fullness (length)', 'Doygunluk (süre)');
  static String get vibrateCustomBody => _t(
    'Moving a slider switches to your own feel and plays it. Longer feels fuller; shorter and stronger feels crisper. Pick a feel above to go back.',
    'Kaydırıcıyı oynatınca kendi hissine geçer ve çalar. Uzun olan daha dolgun, kısa ve güçlü olan daha keskin hissettirir. Üstten bir his seçerek geri dönersin.',
  );

  static String get look => _t('Appearance', 'Görünüm');
  static String get theme => _t('Light or dark', 'Açık veya koyu');
  static String get colorTheme => _t('Colour theme', 'Renk teması');
  static String get colorThemeBody => _t(
    'Each theme has its own light and dark version; the one above decides which is used.',
    'Her temanın kendi açık ve koyu hâli var; hangisinin kullanılacağını üstteki seçim belirler.',
  );
  static String get themeSystem => _t('System', 'Sistem');
  static String get themeLight => _t('Light', 'Açık');
  static String get themeDark => _t('Dark', 'Koyu');
  static String get keyHeight => _t('Key height', 'Tuş yüksekliği');
  static String get keyboardHeight =>
      _t('Keyboard height', 'Klavye yüksekliği');
  static String get lower => _t('Lower', 'Daha alçak');
  static String get taller => _t('Taller', 'Daha yüksek');
  static String get reset => _t('Reset', 'Sıfırla');
  static String get suggest => _t('Word suggestions', 'Kelime önerileri');
  static String get suggestBody => _t(
    'A row above the keys suggests words from what you have typed before. Learned only on this phone, never in password fields.',
    'Tuşların üstündeki satır, daha önce yazdıklarından kelime önerir. Yalnız bu telefonda öğrenilir; şifre alanlarında asla.',
  );
  static String get clearLearned => _t('Learned words', 'Öğrenilen kelimeler');
  static String get learnedBody => _t(
    'Words the keyboard learned from your typing, most used first. Tick the ones it should forget.',
    'Klavyenin yazdıklarından öğrendiği kelimeler, en çok kullanılan üstte. Unutmasını istediklerini işaretle.',
  );
  static String get learnedSearch => _t('Search words', 'Kelime ara');
  static String get learnedEmpty => _t('No words yet', 'Henüz kelime yok');
  static String get learnedNoMatch => _t('No such word', 'Böyle bir kelime yok');
  static String times(int n) => _t(n == 1 ? 'typed once' : 'typed $n times', '$n kez yazıldı');
  static String deleteWords(int n) => _t(n == 1 ? 'Delete 1 word' : 'Delete $n words', '$n kelimeyi sil');
  static String deleteWordsTitle(int n) =>
      _t(n == 1 ? 'Delete 1 word?' : 'Delete $n words?', '$n kelime silinsin mi?');
  static String get deleteWordsBody => _t(
    'The keyboard forgets these words and how often you typed them.',
    'Klavye bu kelimeleri ve kaç kez yazdığını unutur.',
  );
  static String deletedWords(int n) => _t(n == 1 ? '1 word deleted' : '$n words deleted', '$n kelime silindi');
  static String get clearAll => _t('Delete all words', 'Bütün kelimeleri sil');
  static String get backup => _t('Back up and restore', 'Yedekle ve geri yükle');
  static String get backupBody => _t(
    'Settings, shortcuts and learned words in one file. It holds words you have typed, so keep it somewhere safe. Restoring sets the settings as in the file and adds its shortcuts and words to yours.',
    'Ayarlar, kısayollar ve öğrenilen kelimeler tek dosyada. Dosyada yazdığın kelimeler bulunur, güvenli bir yerde sakla. Geri yükleyince ayarlar dosyadaki gibi olur; kısayollar ve kelimeler buradakilere eklenir.',
  );
  static String get backupMake => _t('Back up', 'Yedekle');
  static String get backupRestore => _t('Restore', 'Geri yükle');
  static String get backupDone => _t('Backup saved', 'Yedek kaydedildi');
  static String get backupFailed => _t('Could not save the backup', 'Yedek kaydedilemedi');
  static String get restoreFailed => _t('Could not read the file', 'Dosya okunamadı');
  static String get restoreInvalid => _t('This is not a Quiet Keys backup', 'Bu bir Quiet Keys yedeği değil');
  static String restored(int words, int shortcuts) => _t(
        'Restored: settings, $shortcuts shortcuts, $words new words',
        'Geri yüklendi: ayarlar, $shortcuts kısayol, $words yeni kelime',
      );
  static String get wordList => _t('Turkish word list', 'Türkçe kelime listesi');
  static const wordListCredit =
      'FrequencyWords, Hermit Dave (OpenSubtitles 2018) · CC BY-SA 4.0\ngithub.com/hermitdave/FrequencyWords';
  static String get exportLearned => _t('Export as text', 'Metin olarak dışa aktar');
  static String exportedTo(String name) => _t('Saved to Downloads: $name', 'İndirilenler klasörüne kaydedildi: $name');
  static String get exportFailed => _t('Could not save the words', 'Kelimeler kaydedilemedi');
  static String learnedWords(int n) =>
      _t(n == 1 ? '1 word' : '$n words', '$n kelime');
  static String get clear => _t('Clear', 'Sil');
  static String get save => _t('Save', 'Kaydet');
  static String get autocorrect => _t('Autocorrect', 'Otomatik düzeltme');
  static String get autocorrectBody => _t(
    'Space fixes a mistyped word ("cok" → "çok", "mrehaba" → "merhaba"). Press ⌫ right after to undo it.',
    'Boşluk, yanlış yazılan kelimeyi düzeltir ("cok" → "çok", "mrehaba" → "merhaba"). Hemen ardından ⌫ geri alır.',
  );
  static String get filterOffensive => _t('Hide offensive words', 'Ayıp kelimeleri gizle');
  static String get filterOffensiveBody => _t(
    'Swear words never show up in suggestions or voice typing, and are not learned. What you type by hand stays as you type it.',
    'Küfürler önerilerde ve sesle yazmada hiç çıkmaz, öğrenilmez. Elle yazdığın her şey yazdığın gibi kalır.',
  );
  static String get clipHistory => _t('Clipboard history', 'Pano geçmişi');
  static String get clipHistoryBody => _t(
    'What you copy stays for an hour, pinned items until you remove them. Kept only on this phone; passwords are skipped.',
    'Kopyaladıkların bir saat, sabitlediklerin sen silene kadar durur. Yalnız bu telefonda tutulur; şifreler alınmaz.',
  );
  static String get shortcuts => _t('Text shortcuts', 'Metin kısayolları');
  static String shortcutCount(int n) => n == 0
      ? _t('None yet: e.g. "adr" → your address', 'Henüz yok: örneğin "adr" → adresin')
      : _t(n == 1 ? '1 shortcut' : '$n shortcuts', '$n kısayol');
  static String get shortcutsBody => _t(
    'Type a shortcut and its text shows first in the suggestion strip; tap it to put it in.',
    'Kısayolu yazınca metni öneri şeridinde ilk sırada çıkar; dokununca yazılır.',
  );
  static String get shortcutsEmpty => _t('No shortcuts yet. Add one with +.', 'Henüz kısayol yok. + ile ekle.');
  static String get shortcutAdd => _t('New shortcut', 'Yeni kısayol');
  static String get shortcutEdit => _t('Edit shortcut', 'Kısayolu düzenle');
  static String get shortcutKey => _t('Shortcut', 'Kısayol');
  static String get shortcutKeyHint => _t('e.g. adr', 'örn. adr');
  static String get shortcutKeyError => _t('One word, no spaces', 'Tek kelime, boşluksuz');
  static String get shortcutText => _t('Text', 'Metin');
  static String get shortcutTextHint => _t('What it writes', 'Yerine yazılacak metin');
  static String get cancel => _t('Cancel', 'Vazgeç');
  static String get clearLearnedTitle =>
      _t('Clear learned words?', 'Öğrenilen kelimeler silinsin mi?');
  static String get clearLearnedBody => _t(
    'Suggestions start again from nothing. This cannot be undone.',
    'Öneriler sıfırdan başlar. Bu geri alınamaz.',
  );
  static String get small => _t('Small', 'Küçük');
  static String get medium => _t('Medium', 'Orta');
  static String get large => _t('Large', 'Büyük');

  static String get language => _t('App language', 'Uygulama dili');

  static String get tips => _t('Tips', 'İpuçları');
  static String get tipsBody => _t(
    '• Hold space, then move your finger anywhere on the keyboard to move the cursor. Tap with a second finger to start selecting.\n• Slide left from ⌫ to delete whole words\n• Hold the mic key and speak; lift to insert, slide up to cancel\n• Hold a key for accents and digits\n• Double-tap ⇧ for caps lock\n• Hold ?123 to switch layout or keyboard\n• Tap a suggestion to use it; hold it to forget the word\n• The smiley at the left of the strip opens emoji, the clipboard at its right your copied texts, with a search; hold it for select, copy, cut and paste keys\n• Type a sum and = (25*4=) to get the result in the strip\n• Slide over a word\'s letters without lifting your finger to write it\n• Select text and tap TT in the strip for small letters, First Letters or CAPITALS\n• ⌫ right after an autocorrection brings back what you typed',
    '• Boşluğa basılı tut, sonra parmağını klavyenin her yerinde gezdirerek imleci taşı. Seçmeye başlamak için ikinci parmakla dokun.\n• Bütün kelimeleri silmek için ⌫ tuşundan sola kaydır\n• Mikrofona basılı tutup konuş; bırakınca eklenir, iptal için yukarı kaydır\n• Aksan ve rakam için tuşa basılı tut\n• Büyük harf kilidi için ⇧ tuşuna iki kez dokun\n• Düzen ya da klavye değiştirmek için ?123 tuşuna basılı tut\n• Öneriye dokununca yazılır; basılı tutunca kelime unutulur\n• Şeridin solundaki gülen yüz emojileri, sağındaki pano kopyaladıklarını açar, içinde arama da var; basılı tutunca seçme, kopyalama, kesme ve yapıştırma tuşları gelir\n• Bir işlem ve = yaz (25*4=), sonucu şeritte çıkar\n• Parmağını kaldırmadan harflerin üstünden geçerek kelimeyi yaz\n• Metni seçip şeritteki TT simgesine dokununca küçük harf, İlk Harfler Büyük ve BÜYÜK HARF sırayla gelir\n• Otomatik düzeltmeden hemen sonra ⌫ yazdığını geri getirir',
  );

  static String get voice => _t('Voice typing', 'Sesle yazma');
  static String get voiceBody => _t(
    'Hold the mic key next to the comma and speak.'
        ' Lift your finger to insert the words.'
        ' Say "comma", "full stop", "question mark" or "new line" for punctuation.'
        ' Your speech is turned into text on the phone by Android\'s on-device recognizer; nothing is sent anywhere.',
    'Virgülün yanındaki mikrofon tuşuna basılı tut ve konuş.'
        ' Parmağını kaldırınca metin eklenir.'
        ' Noktalama için "virgül", "nokta", "soru işareti" ya da "yeni satır" de.'
        ' Konuşman Android\'in cihaz üstü tanıyıcısıyla telefonda metne çevrilir; hiçbir yere gönderilmez.',
  );
  static String get mic => _t('Microphone', 'Mikrofon');
  static String get micBody => _t(
    'Needed to hear you while you dictate.',
    'Sesle yazarken seni duymak için gerekli.',
  );
  static String get allow => _t('Allow', 'İzin ver');
  static String get openSettings => _t('Settings', 'Ayarlar');
  static String get pack => _t('Offline speech pack', 'Çevrimdışı ses paketi');
  static String get packInstalled =>
      _t('Installed on this phone.', 'Bu telefonda yüklü.');
  static String get packDownloading =>
      _t('Android is downloading it…', 'Android indiriyor…');
  static String get packAvailable => _t(
    'Android downloads it once. Quiet Keys itself never goes online.',
    'Android bir kez indirir. Quiet Keys\'in kendisi hiç internete çıkmaz.',
  );
  static String get packUnknown => _t(
    'Android could not tell. Try voice typing; if it asks for a pack, download it here.',
    'Android bilgi vermedi. Sesle yazmayı dene; paket isterse buradan indir.',
  );
  static String get packUnsupported => _t(
    'This phone\'s recognizer has no offline pack for this language.',
    'Bu telefonun tanıyıcısında bu dil için çevrimdışı paket yok.',
  );
  static String get download => _t('Download', 'İndir');
  static String get needsAndroid12 => _t(
    'Voice typing needs Android 12 or newer.',
    'Sesle yazma için Android 12 veya üstü gerekir.',
  );
  static String get noOnDevice => _t(
    'This phone has no on-device speech recognizer. Updating "Speech Services by Google" from the Play Store usually adds it.',
    'Bu telefonda cihaz üstü ses tanıyıcı yok. Play Store\'dan "Speech Services by Google" uygulamasını güncellemek genelde ekler.',
  );
  static String get voiceLang => _t('Voice language', 'Konuşma dili');

  // First-run tour.
  static String get skip => _t('Skip', 'Geç');
  static String get next => _t('Next', 'İleri');
  static String get start => _t('Get started', 'Başla');
  static String get showIntro =>
      _t('Show the intro again', 'Tanıtımı tekrar göster');
  static String get welcomeTitle =>
      _t('Welcome to Quiet Keys', "Quiet Keys'e hoş geldin");
  static String get welcomeText => _t(
    'A Turkish keyboard with F and Q layouts that works without the internet. Pick a language to start.',
    'İnternetsiz çalışan, F ve Q düzenli Türkçe klavye. Başlamak için bir dil seç.',
  );
  static String get tourLayoutsTitle =>
      _t('F, Turkish Q or QWERTY', 'F, Türkçe Q ya da QWERTY');
  static String get tourLayoutsText => _t(
    'Pick the one you type with. Later, hold ?123 and slide to switch.',
    'Yazacağın düzeni seç. Sonra ?123 tuşuna basılı tutup kaydırarak değiştirirsin.',
  );
  static String get tourTrackpadTitle =>
      _t('Hold space to move the cursor', 'İmleç için boşluğa basılı tut');
  static String get tourTrackpadText => _t(
    'The letters fade and the whole keyboard becomes a trackpad. Tap with a second finger to start selecting.',
    'Harfler kaybolur, klavyenin tamamı bir dokunmatik yüzeye döner. Seçmeye başlamak için ikinci parmakla dokun.',
  );
  static String get tourDeleteTitle => _t(
    'Slide from ⌫ to delete words',
    'Kelime silmek için ⌫ tuşundan kaydır',
  );
  static String get tourDeleteText => _t(
    'Slide left and whole words light up. Lift your finger to delete them, or slide back to keep them.',
    'Sola kaydırdıkça bütün kelimeler seçilir. Parmağını kaldırınca silinir; geri kaydırırsan kalır.',
  );
  static String get tourVoiceTitle =>
      _t('Hold the mic to type by voice', 'Sesle yazmak için mikrofona basılı tut');
  static String get tourVoiceText => _t(
    'Speak while holding; lift your finger to insert the words, slide up to cancel. The speech is turned into text on the phone.',
    'Basılı tutarken konuş; parmağını kaldırınca metin eklenir, iptal için yukarı kaydır. Ses telefonun içinde metne çevrilir.',
  );
  static String get tourGlideTitle =>
      _t('Slide over the letters', 'Harflerin üstünden kaydır');
  static String get tourGlideText => _t(
    'Draw a word without lifting your finger. Other words it could be appear in the strip; ⌫ takes the word back.',
    'Parmağını kaldırmadan kelimeyi çiz. Olabilecek diğer kelimeler şeritte çıkar; ⌫ kelimeyi geri alır.',
  );
  static String get tourCaseTitle =>
      _t('Select, copy, change the capitals', 'Seç, kopyala, harfleri çevir');
  static String get tourCaseText => _t(
    'Select text and tap TT for small letters, First Letters or CAPITALS. Hold the clipboard icon for arrows, select, copy, cut and paste keys.',
    'Metni seçip TT simgesine dokun: küçük harf, İlk Harfler Büyük ya da BÜYÜK HARF. Pano simgesine basılı tutunca ok, seç, kopyala, kes ve yapıştır tuşları gelir.',
  );
  static String get tourMoreTitle => _t('And more', 'Daha fazlası');
  static String get tourMoreText => _t(
    'Red lines under typos without a box over them, sums like 25*4=, a searchable clipboard, a split keyboard, eight themes and a backup of your words. All in Settings.',
    'Kutu açmayan yazım denetimi, 25*4= gibi hesaplar, aranabilen pano, bölünmüş klavye, sekiz tema ve kelimelerinin yedeği. Hepsi Ayarlar\'da.',
  );
  static String get chipSpell => _t('Spell check', 'Yazım denetimi');
  static String get chipSums => _t('25×4 = 100', '25×4 = 100');
  static String get chipClipboard => _t('Clipboard', 'Pano');
  static String get chipSplit => _t('Split keyboard', 'Bölünmüş klavye');
  static String get chipThemes => _t('8 themes', '8 tema');
  static String get chipBackup => _t('Backup', 'Yedekleme');
  static String get tourLearnTitle =>
      _t('It learns your words', 'Kelimelerini öğrenir');
  static String get tourLearnText => _t(
    'Type a new word once and its first letters bring it up in the suggestions next time. Learning stays on this phone; hold a suggestion to forget it.',
    'Yeni bir kelimeyi bir kez yaz, sonraki sefer ilk harflerinde önerilerde çıkar. Öğrenme yalnız bu telefonda kalır; unutması için öneriye basılı tut.',
  );
  static String get tourLearnBadge => _t('Learned', 'Öğrendi');
  static String get tourPrivacyTitle =>
      _t('What you type stays with you', 'Yazdıkların sende kalır');
  static String get tourPrivacyText => _t(
    'Quiet Keys has no internet permission. Word suggestions learn only on this phone, never in password fields, and you can clear them any time.',
    "Quiet Keys'in internet izni yok. Kelime önerileri yalnız bu telefonda öğrenir, şifre alanlarında asla; istediğin an silebilirsin.",
  );
  static String get chipNoInternet => _t('No internet', 'İnternet yok');
  static String get chipNothingSaved =>
      _t('Learns on phone', 'Cihazda öğrenir');
  static String get chipVoiceOnPhone => _t('Voice on device', 'Ses cihazda');
  static String get chipOpenSource => _t('Open source', 'Açık kaynak');

  static const githubUrl = 'https://github.com/Bayraminadresi/quiet-keys';
  static String get shareApp => _t('Share the app', 'Uygulamayı paylaş');
  static String get shareAppLink => _t('Share download link', 'İndirme bağlantısını paylaş');
  static String get shareAppApk => _t('Send the app file (APK)', 'Uygulama dosyasını (APK) gönder');
  static String get shareAppApkSub => _t('Works without internet: Quick Share, Bluetooth', 'İnternetsiz çalışır: Quick Share, Bluetooth');
  static String get shareAppText => _t(
        'Quiet Keys is a Turkish keyboard with F and Q layouts, a trackpad space bar and offline voice typing. No internet permission: $githubUrl',
        "Quiet Keys, F ve Q düzenli, boşluk tuşu trackpad'li ve internetsiz sesle yazmalı bir Türkçe klavye. İnternet izni yok: $githubUrl",
      );
  static String get shareFailed => _t('Could not share', 'Paylaşılamadı');

  static String get privacy => _t('Privacy', 'Gizlilik');
  static String get privacyBody => _t(
    'Quiet Keys has no internet permission and sends nothing anywhere. Word suggestions keep the words you type only on this phone (never from password fields); turn them off or clear them above.',
    "Quiet Keys'in internet izni yok, hiçbir yere bir şey göndermez. Kelime önerileri yazdığın kelimeleri yalnız bu telefonda tutar (şifre alanlarından asla); yukarıdan kapatabilir ya da silebilirsin.",
  );
  static String get about => _t('Version', 'Sürüm');
}
