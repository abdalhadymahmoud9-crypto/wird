# wird · وِرد

An Android app for memorising the Quran (حفظ), built around one idea: a small,
fixed portion you see again and again until you say you have it.

## How it works

- **The daily wird is the size of Surat Al-Fatiha.** Seven ayat, about 29 words,
  taken in order from the mushaf and worked out from the day, so it only changes
  when the day changes.
- **You see the whole of it on every open.** Not two ayat at a time: the entire
  day's portion is on screen at once, and the bookmark is saved, so closing and
  reopening picks up exactly where you were.
- **It repeats all day.** Opening the app again brings the same portion back and
  records one more pass. Nothing advances by itself.
- **You decide when you are done.** The main button, `الورد دا أنا حافظه، هات اللي
  بعده`, records the portion as memorised and brings the next one immediately.
  That tap is the only thing, besides a new day, that moves the portion forward.
- **Guard.** The app can sit over a chosen app (for example the clock or the
  calculator) and show the day's wird before you can use it, so a moment of idle
  time becomes a moment of revision.
- **Counter.** A tasbih counter with a goal, kept across restarts and days.
- **Reminder.** An optional daily reminder.

Everything works offline. The Quran text ships inside the APK; no network is
used at any point.

## Download

The current APK is on the [latest release](../../releases/tag/wird-apk-latest):
`app-debug.apk`. Android will ask you to allow installing from an unknown
source; that is expected for a direct download.

## Build

Requires JDK 17 and the Android SDK with build-tools 34.

```bash
echo "sdk.dir=$ANDROID_HOME" > local.properties
./gradlew assembleDebug
```

The APK lands in `app/build/outputs/apk/debug/app-debug.apk`.

The two Arabic typefaces are downloaded on first build (`fetchFonts` in
`app/build.gradle`) rather than stored in this repository.

### Signing

No key material is in this repository. CI reads the keystore from the
`WIRD_KEYSTORE_B64` secret (with `WIRD_STORE_PASSWORD`, `WIRD_KEY_ALIAS`,
`WIRD_KEY_PASSWORD`), writes it to a temporary file for the build, and deletes it
afterwards. Without those secrets the build still runs, just unsigned. One
stable key means a new build installs over the previous one instead of failing
with "app not installed".

## Tests

`.github/workflows/wird-runtime-test.yml` boots a real Android 14 emulator and
checks the behaviour that matters: the new build installs over the previously
published one without uninstalling and keeps the saved bookmark, the first launch
renders the whole day's wird (every ayah of the portion, counted from the ayah
marks in the rendered text, not just what fits on screen), reopening repeats the
same wird and records the pass, a cold start after a force-stop resumes the same
wird, the same cold start works with the network off, the memorised action moves
the portion on and survives a restart, the reader/counter/settings screens open,
the guard gate shows the whole wird and enforces its minimum time, dark mode
renders, and the process does not crash. Screenshots of every screen are attached
to the release.

## Fonts

- **IBM Plex Sans Arabic** - SIL Open Font License 1.1,
  https://github.com/IBM/plex
- **Amiri** - SIL Open Font License 1.1, https://github.com/aliftype/amiri

Both are distributed under the OFL, which requires this notice to travel with
them.

## License

MIT, see [LICENSE](LICENSE).
