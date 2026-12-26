# Sözcük

Sözcük is a small Mac app for people who are learning English. Select a word in any app, and its page in the [Longman Dictionary](https://www.ldoceonline.com/) opens next to your cursor. You can read the meaning, see examples and hear the word.

<p align="center">
  <img src="docs/lookup.png" width="360" alt="Sözcük shows the Longman page for the word achieve">
  &nbsp;
  <img src="docs/history.png" width="360" alt="History tab with the words you looked up">
</p>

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

### Install with your AI agent

Do you use an AI agent that can run commands on your Mac, such as Claude Code or Codex? Copy this prompt and paste it into your agent:

```text
Install the Mac app Sözcük for me from https://github.com/uabali/sozcuk

1. Check my Mac first. It needs Apple Silicon (arm64) and macOS 15 or later. If it does not match, stop and tell me.
2. Tell me that Apple has not checked (notarized) this app, and ask me if I want to continue. Wait for my answer.
3. Download the DMG to a new temporary folder, only from this address:
   https://github.com/uabali/sozcuk/releases/latest/download/Sozcuk.dmg
4. Check the file with "hdiutil verify", then open it with "hdiutil attach -nobrowse".
5. If /Applications/Sozcuk.app already exists, ask me before you replace it. Quit the app first.
6. Copy Sozcuk.app to /Applications with "ditto". Do not use sudo.
7. Run "codesign --verify --deep --strict /Applications/Sozcuk.app". If it fails, stop and tell me.
8. Eject the DMG, delete your temporary folder, and open the app.
9. If macOS blocks the app, do not turn off any security settings. Tell me to go to System Settings > Privacy & Security and click "Open Anyway".
10. Ask me to turn on Sözcük in System Settings > Privacy & Security > Accessibility. I must do this step myself.
11. When I am ready, tell me how to test it: double-click an English word, then click the small icon or press Option + D.

Use simple words, and tell me what you did at the end.
```

## Use

1. Double-click a word.
2. Click the small icon that appears, or press `⌥D` (Option + D).
3. Longman may ask about cookies the first time. Choose once, and the app remembers it.

The window has three tabs: **Sözlük** (dictionary), **Geçmiş** (your word history) and **Ayarlar** (settings). The app is in Turkish.

| Keys | Action |
|---|---|
| `⌘1` `⌘2` `⌘3` | Change the tab |
| `⌘L` | Type a word |
| `Esc` | Close the window |

The app blocks ads in its own window. You can turn this off in Settings. If you like your own browser more, turn on **Seçilen kelimeyi tarayıcıda aç** (open the selected word in the browser).

## How it works

1. The app reads the text you selected. If an app does not share its text, `⌥D` copies the text for a moment and then puts your old clipboard back.
2. It cleans the text. For example, `"Achieve,"` becomes `Achieve`.
3. It opens the real Longman page in a small window. It does not copy or save the dictionary content.
4. It plays a sound only when you click **UK** or **US**. If you want automatic sound, turn it on in Settings.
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
