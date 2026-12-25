# Sözcük

Sözcük is a small Mac app for people who are learning English. Select a word in any app, and its page in the [Longman Dictionary](https://www.ldoceonline.com/) opens next to your cursor. You can read the meaning, see examples and hear the word.

## Install

You need a Mac with Apple Silicon and macOS 15 or later.

1. Download `Sozcuk.dmg` from [Releases](https://github.com/uabali/sozcuk/releases/latest).
2. Open it and drag **Sozcuk** to **Applications**.
3. Open the app. macOS shows a warning because Apple has not checked this app. If you trust it, go to **System Settings > Privacy & Security** and click **Open Anyway**.
4. In **Privacy & Security > Accessibility**, turn on Sözcük. The app needs this to read the word you select.

The app does not update itself. To update, download the new version. You may need to turn on Accessibility again.

You can also build it yourself with Xcode:

```bash
./scripts/build-dmg.sh
```

## Use

1. Double-click a word.
2. Click the small icon that appears, or press `⌥D` (Option + D).
3. Longman may ask about cookies the first time. Choose once, and the app remembers it.

Press `Esc` to close the window. You can also type a word in the window. The app menu is in Turkish.

## How it works

1. The app reads the text you selected. If an app does not share its text, `⌥D` copies the text for a moment and then puts your old clipboard back.
2. It cleans the text. For example, `"Achieve,"` becomes `Achieve`.
3. It opens the real Longman page in a small window. It does not copy or save the dictionary content.
4. It plays the British sound first, then the American one. You can change this in Settings.
5. It saves the word, the date and how many times you looked it up.

The app is written in Swift and uses WebKit, the web engine in macOS. It has no server and needs no API key.

## Privacy

- Your selection is not sent until you click the icon or press `⌥D`.
- The app does not read password fields.
- Your word history stays on your Mac.

## Tests

```bash
swift test
```

This is a personal project. It is not connected to Longman or Pearson.
