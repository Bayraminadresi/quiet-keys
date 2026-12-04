<p align="center"><img src="docs/icon.png" width="120" alt="Quiet Keys logo"></p>

<h1 align="center">Quiet Keys</h1>

<p align="center"><b>A Turkish keyboard for Android with F, Turkish Q and English Q layouts, a trackpad space bar and offline voice typing.</b></p>

<p align="center"><a href="https://github.com/Bayraminadresi/quiet-keys/releases/latest/download/QuietKeys-arm64-v8a.apk"><b>⬇ Download QuietKeys-arm64-v8a.apk</b></a><br>Android 11+ · 16 MB</p>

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
- **Autocorrect**: space fixes a word typed without Turkish marks ("cok" → "çok", "gorusuruz" → "görüşürüz") or with one slip ("mrehaba" → "merhaba"). Words you have typed before win. ⌫ right after brings back what you typed. Names in mid-sentence are left alone. Can be turned off.
- **Emoji**: the smiley at the left of the suggestion strip opens an emoji page with recent emoji and eight categories; matching words ("kalp", "love") also offer an emoji in the strip.
- **Clipboard history**: the clipboard icon at the right of the strip shows what you copied in the last hour; pin an item to keep it. Stored only on the phone, items Android marks as sensitive (passwords) are skipped. Can be turned off.
- **Offensive words hidden** (on by default): swear words never show up in suggestions or voice typing and are never learned. What you type by hand is left as you type it. The list is in `android/app/src/main/assets/blocked.txt`.
- **Text shortcuts**: set "adr" → your address in Settings; typing the shortcut offers the text first in the strip.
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

- **No internet access.** The app does not have Android's internet permission. It asks only for vibration and, for voice typing, the microphone.
- **Learning stays on the phone.** Word suggestions keep a list of the words you type and which word tends to follow which, in the app's private storage only (excluded from backups). Never from password fields or fields an app marks as private. Turn suggestions off or clear the learned words in Settings. Nothing you say is kept.
- **No account, no ads, no analytics.**
- **Open source.** Anyone can check that the keyboard does exactly what is described here.

## Setup

The first time you open Quiet Keys, a short tour shows each gesture as a small animation (you can see it again from Settings). The app speaks English or Turkish: it follows the phone's language, and you can pick one in the tour, in Settings or in Android's own per-app language setting (Android 13+). Then tap **Open** to switch it on in Android's keyboard list, then **Choose** to make it your keyboard.

To pass the app on without internet, use **Settings → Share the app → Send the app file (APK)** and send it with Quick Share or Bluetooth.

Quiet Keys was called Harf until version 1.2.0.

License: MIT
