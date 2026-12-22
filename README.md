<p align="center"><img src="docs/icon.png" width="120" alt="Quiet Keys logo"></p>

<h1 align="center">Quiet Keys</h1>

<p align="center"><b>A Turkish keyboard for Android with F, Turkish Q and English Q layouts, a trackpad space bar and offline voice typing.</b></p>

<p align="center"><a href="https://github.com/Bayraminadresi/quiet-keys/releases/latest/download/QuietKeys-arm64-v8a.apk"><b>⬇ Download QuietKeys-arm64-v8a.apk</b></a><br>Android 11+ · 17 MB</p>

---

## Layouts

- **Türkçe F**: the standard Turkish F order (f g ğ ı o d r n h p q w), with ğ ı ü ş ö ç on their own keys.
- **Türkçe Q**: QWERTY with ğ ü, ş i and ö ç where Turkish Q keyboards have them.
- **English Q**: plain QWERTY; Turkish letters and accents are on long press.

Pick one in the app, and choose which ones you can switch between: hold **?123** and slide to a layout. There is no globe key, so the space bar stays wide.

## Typing

- Correct Turkish capitals: i → İ and ı → I.
- Capital letter at the start of a sentence, and two spaces type ". " (both optional).
- Hold a key for accents (â ê î û) and, on the top row, digits. An optional number row is there too.
- Double-tap ⇧ for caps lock. Hold ⌫ to keep deleting, or slide left from ⌫ to select whole words and delete them when you let go.
- Symbol pages with ₺, a number pad for number and phone fields, and an Enter key that shows Search, Send, Next or Done when the app asks for it.
- **Word suggestions** in a row above the keys, learned from what you have typed before: completions of the word you are typing, and the word that usually comes next. Tap one to use it, hold it to forget the word. Can be turned off.
  The last word before an app's own send button is learned too, once the field empties.
- **A large Turkish dictionary** (about 42,000 words, with their everyday endings) fills the suggestions from the first day and knows far more words when correcting.
- **Autocorrect**: space fixes a word typed without Turkish marks ("cok" → "çok", "gorusuruz" → "görüşürüz") or with one slip ("mrehaba" → "merhaba"). Words you have typed before win. ⌫ right after brings back what you typed. Names in mid-sentence are left alone. Can be turned off.
- **Glide typing**: slide your finger over the letters of a word without lifting it. Other words the line could mean appear in the strip; ⌫ takes the whole word back. Works on all three layouts, can be turned off.
- **Red line without the box** (Android 12+): Quiet Keys has its own offline spell checker. Choose it in Android's settings (there is a shortcut in the app) and tapping a misspelled word only puts the cursor there, with no "Add to dictionary / Delete" box over it.
- **Emoji**: the smiley at the left of the suggestion strip opens an emoji page with recent emoji and eight categories; matching words ("kalp", "love") also offer an emoji in the strip.
- **Clipboard history**: the clipboard icon at the right of the strip shows what you copied in the last hour; pin an item to keep it. Stored only on the phone, items Android marks as sensitive (passwords) are skipped. Can be turned off. The magnifying glass searches it: type a word and the matching texts appear above the keys.
- **Editing keys**: hold the clipboard icon (or tap the pencil next to it) for arrows, start and end of the line and the text, select, select all, copy, cut and paste.
- **Capitals**: select text and tap the TT icon in the strip for small letters, First Letters or CAPITALS, in turn.
- **Split keyboard**: the keys in two halves, one for each thumb, when the phone lies sideways or always.
- **Sums**: type `25*4=` and the result appears in the strip, one tap away. + − × ÷, brackets, decimals and percentages work.
- **Offensive words hidden** (on by default): swear words never show up in suggestions or voice typing and are never learned. What you type by hand is left as you type it. The list is in `android/app/src/main/assets/blocked.txt`.
- **Text shortcuts**: set "adr" → your address in Settings; typing the shortcut offers the text first in the strip.
- **Learned words** in Settings: see every word the keyboard learned and how often you typed it, search them, and delete the ones you pick.
- **Back up and restore**: settings, shortcuts and learned words in one file that you save where you like. The clipboard is not included. Restoring adds the words and shortcuts to the ones on the phone.
- Light, dark or system theme, a slider for the keyboard height, an optional number row along the top, optional vibration and sound. Settings in English and Turkish.

## Moving the cursor

- **Hold the space bar**: the letters fade away and the whole keyboard becomes a trackpad. Move your finger anywhere on it to move the cursor, up and down too in multi-line fields. Tap with a second finger to start selecting text, tap again to stop.
- **Slide on the space bar** for a quick move left or right.

## Voice typing

Hold the 🎤 key next to the comma and speak; lift your finger to insert the words, or slide up first to cancel (slide back down to keep them). A quick tap keeps it listening hands-free; tap the panel to finish. Pauses do not stop the recording.

Say punctuation as words: "virgül", "nokta", "soru işareti", "ünlem", "iki nokta", "yeni satır" (English: "comma", "full stop", "question mark", "new line"…). The word after a full stop gets a capital.

Speech is recognised **on the phone** by Android's on-device recognizer, so it works in airplane mode. Setup in the app takes two taps: allow the microphone, then download the offline speech pack for Turkish or English (Android downloads it once; Quiet Keys itself has no internet access). Voice typing needs Android 12 or newer and a phone with on-device recognition (most phones with Google services).

On Android 13 and newer the keyboard records the microphone itself and streams it into one continuous recognition session, so no words are lost between sentences and the recognizer's start tone does not play. The waveform follows how loudly you speak.

## Privacy

- **No internet access.** The app does not have Android's internet permission. It asks only for vibration and, for voice typing, the microphone and the audio setting that turns the microphone back on when another app left it muted (never during a call).
- **Learning stays on the phone.** Word suggestions keep a list of the words you type and which word tends to follow which, in the app's private storage only (excluded from backups). Never from password fields or fields an app marks as private. Turn suggestions off or clear the learned words in Settings. Nothing you say is kept.
- **Backups are yours.** A backup is written only when you ask for it, to the place you pick. It holds words you have typed, so keep it somewhere safe.
- **No account, no ads, no analytics.**
- **Open source.** Anyone can check that the keyboard does exactly what is described here.

## Setup

The first time you open Quiet Keys, a short tour shows each gesture as a small animation (you can see it again from Settings). The app speaks English or Turkish: it follows the phone's language, and you can pick one in the tour, in Settings or in Android's own per-app language setting (Android 13+). Then tap **Open** to switch it on in Android's keyboard list, then **Choose** to make it your keyboard.

To pass the app on without internet, use **Settings → Share the app → Send the app file (APK)** and send it with Quick Share or Bluetooth.

Quiet Keys was called Harf until version 1.2.0.

## License

The app and its code: MIT.

The large Turkish word list, `android/app/src/main/assets/words_tr_big.txt`, is adapted from the Turkish 2018 list of [FrequencyWords](https://github.com/hermitdave/FrequencyWords) by Hermit Dave (made from OpenSubtitles 2018) and is under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Changes: misspellings, offensive words and most foreign words and names were removed, and names of places and peoples got their capital. `tool/build_big_list.py` makes it; it checks spelling with the Turkish dictionary from [wooorm/dictionaries](https://github.com/wooorm/dictionaries) (MIT), which is not part of the app.
