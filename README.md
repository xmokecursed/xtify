<div align="center">

<img src="assets/icon/logo.png" alt="Xtify logo" width="120" />

# Xtify

**A clean, ad-free music player for Androids & Windows. Search any song, play it, keep your favourites offline.**

[Download](../../releases/) · [Install](#install) · [How it works](#how-it-works)

</div>

---

## Screenshots

. Android
| Home | Search | Player |
| :---: | :---: | :---: |
| ![Home](docs/Xtify-home.jpg) | ![Search](docs/Xtify-search.jpg) | ![Player](docs/Xtify-player.jpg) |

| Library | Downloads | Playlist |
| :---: | :---: | :---: |
| ![Library](docs/Xtify-library.jpg) | ![Downloads](docs/Xtify-download.jpg) | ![Queue](docs/Xtify-autoplaylists.jpg) |

. Windows
| Home | Search | Player |
| :---: | :---: | :---: |
| ![Home](docs/Xtify-desktop-home.png) | ![Search](docs/Xtify-desktop-search.png) | ![Playlist](docs/Xtify-desktop-playlist.png) |

| Library | Downloads | Playlist |
| :---: | :---: | :---: |
| ![Library](docs/Xtify-desktop-library.png) | ![Lyrics](docs/Xtify-desktop-lyrics.png) | ![Import](docs/Xtify-desktop-importing.png) |

---

## Features

**Listen**
- Search songs and artists and play them. The first song after opening the app can take a bit longer to start.
- **Auto-queue:** when a song ends, Xtify picks the next one. Use the gear next to *Up next* to choose **similar songs** or **same artist only**. Not in the mood for the pick? The refresh button next to it swaps it for another song. It also leans towards what you like and away from what you skip (see *Recommendations* below).
- **Recommendations:** Xtify learns your taste from what you play, finish, like, download, add to playlists and skip. Home then shows *Artists you may like* (artists you have not played yet, each with a mix to play) and *Songs you may like*, both built from songs similar to the ones you love. *Not interested* hides a song or artist for good, and *Library → Settings → Taste and recommendations → Your taste* shows what Xtify learned and lets you correct it.
- **Made for you:** a mix for each artist you listen to, with a **Download all** button. Choose how many mixes there are and how long they are in Settings.
- Play next, add to queue, reorder, shuffle and repeat.
- Background play, with lock-screen and notification controls.
- Remembers the last song and where you stopped.
- **Lyrics** from lrclib.net, highlighted line by line in time with the song when synced lyrics exist, with a full-screen view. They load when you ask for them, or by themselves if you turn on *Always load lyrics* in Settings. Downloads keep their lyrics for offline use.
- Mostly Spotify/YTMusic premium experience.

**Keep**
- **Playlists and Favourites**, with modern sorting and a filtering options.
- **Import playlists** from Spotify and YouTube links into playlists of their own. Import as many as you like: a progress bar shows how far each one is, and a report afterwards says how many songs were imported and which ones failed and why. It lives in the Library, under Artists.
- **Download a whole playlist** or a whole artist mix with one button.
- **Downloads** with title, artist and cover art written into the file.
- **Offline mode:** with no internet, only your downloads show and play.
- History of the last 30 songs, or up to 200 if you choose that in Settings.
- **Backup:** save Favourites and your playlists as one file, plain or locked with a passphrase, and add them back later on this device or another. It lives in Library → Settings → Backup.

**Everyday**
- **Settings** with an (i) on every option that says what it does and what it costs: auto-queue, lyrics, history size, artist mixes, taste and recommendations, download folder, YouTube sign-in, Discord presence on Windows, backup and the privacy status.
- No ads.
- No subscription bs.
- Only songs.

---

## Install

1. Download `xtify-*.apk` or `XtifySetup.*` from the [Releases page](../../releases/).
2. Open it on your phone and allow installs from your browser or file manager if asked.

Signing in to YouTube is optional (see below).

### Build it yourself

Needs [Flutter](https://docs.flutter.dev/get-started/install) (Dart 3.13+) and the Android SDK.

```bash
git clone https://github.com/xmokecursed/xtify.git
cd xtify
flutter pub get
flutter run
```

There is no server to set up. Search, recommendations and playlist import all run inside the app.

---

## YouTube sign-in (optional)

Most songs play without it. YouTube sometimes refuses requests that don't look signed in (*"Sign in to confirm you're not a bot"*), and signing in fixes that.

- You log in on a normal Google page inside the app. Xtify NEVER sees your password.
- Only the session cookies are kept, encrypted, in the app's private storage on your phone. They are only ever sent to YouTube.
- If the login expires, a *Sign in again* notice will appear again.
- Tip: use a secondary Google account. Automated-looking use can, *rarely, get an account flagged.

---

## Privacy and security

Xtify has no account and no server of its own. What it knows about you stays on your device.

- Your playlists, favourites, history, searches, settings, taste points, sign-in cookies and the log of what the app did are stored encrypted. The key is kept by the system: in the Android Keystore on Android, and tied to your Windows account on Windows. Other programs that open Xtify's files only see scrambled data.
- This protects the files from other programs and from anyone who copies them. It cannot stop malware that fully controls your device while you are signed in, because such malware can ask the system for the key in the same way Xtify does.
- Downloaded songs and their cover art are normal audio and image files you can play anywhere, so they are not encrypted.
- Lyrics are public text from lrclib. They are cached as plain files named after the song's ID, so they are not encrypted. The short crash note Android writes when the app crashes (the error and its stack) is plain text too.
- Android's cloud backup is off for Xtify, so nothing from the app is uploaded to a backup. *Library → Settings → Backup* saves your playlists to a file you keep yourself.
- A playlist backup file is saved where you choose. Without a passphrase it is plain text that any program can read, so lock it with a passphrase if that folder is not private. The passphrase is never stored: if you forget it, only that file is unreadable and your playlists in Xtify are not affected. The file never holds history, settings, downloads or the YouTube sign-in.
- What Xtify learns about your taste is only a list of points for songs and artists. It stays on your device, is never sent anywhere and is not part of a playlist backup. To find similar songs it asks YouTube Music for the songs related to a few of your favourites, at most six per refresh and reused for two weeks. Only the song IDs are sent, and without your sign-in. In *Library → Settings → Taste and recommendations* you can stop the learning, hide the lists, look at the points or erase them. Songs you like, download or put in playlists still count for the lists on Home even with learning off, because Xtify reads them from your library when it makes the lists.
- *Library → Settings → Privacy and storage* shows whether your data is encrypted on this device and which key storage is used.
- If Xtify cannot unlock its saved data, it never deletes, resets or replaces anything by itself. It tells you, keeps everything untouched and tries again at the next start. Starting over is only offered when the system says the key is gone, and only after you confirm.
- Switching versions is safe. What an older version saved in between is merged into your data instead of being discarded, and data written by a newer version is left exactly as it is. Versions before 3.5.0 cannot read the encrypted files, so they show an empty library, but nothing is deleted and updating again brings everything back. The taste points follow the same rule: an older version ignores them without touching them, and a version that finds points written by a newer one leaves them as they are.

---

## Xtify vs Spotify & YouTube Music

**Gains:** free and ad-free, background play and downloads without Premium, no clutter, and all your data stays on your phone as normal tagged audio files.

**Trade-offs:**
- Not an official app. It relies on YouTube, so songs can stop playing until the app is updated after a YouTube change. It goes against YouTube's Terms of Service; use it at your own risk.
- Sound quality is whatever YouTube provides.
- No podcasts, sharing or Chromecast. The catalogue is YouTube's, so a song may come as a different version (live, remix) than you expected.
- Android Version 12+ only (the release APK targets 64-bit ARM). No cloud sync.
- Might add support for older versions of Android if i figure out how to.

---

## How it works

[![Architecture diagram of xmokecursed/xtify](https://gitdiagram.com/xmokecursed/xtify/diagram.png)](https://gitdiagram.com/xmokecursed/xtify?utm_source=readme&utm_medium=picture)

![diagram](docs/xtify-diagram.png)

---

## Troubleshooting

| Problem | Try |
| --- | --- |
| Songs not playing, or "not a bot" error | Sign in (or sign in again) from the strip above the player. |
| Some songs failed to import | The report under *Library → Import a playlist* lists every failed song and why. Songs with no match on YouTube Music, and private or deleted videos, cannot be imported. |
| A Spotify playlist stopped after about 100 songs | Spotify only shares about the first 100 songs of a playlist link. The report says how many were left out. |
| Download fails | Check you're online and the download folder still exists. Downloading many songs quickly can get your IP temporarily flagged by YouTube. |
| A "Saved data is locked" notice at the top, and playlists or history are missing | Nothing was deleted. Close Xtify and open it again, it tries again at every start. If the notice says the key is gone (after a Windows password reset or reinstall, a reset of the phone's key storage, or when Xtify was opened as a different Windows user), tap *Details → Start fresh* to begin with an empty library. The old files are kept in a separate folder. |
| A "Some saved data was left untouched" notice | Either a newer version of Xtify saved that data, or it could not be read this time (a virus scanner can hold a file for a moment). It is left exactly as it is and changes to it are not saved. If it could not be read, close Xtify and open it again. If a newer version saved it, update Xtify to use it again; *Details → Set aside* moves it into a separate folder if you would rather carry on with this version. |
| Playlists or history look empty after installing an older version | Versions before 3.5.0 cannot read the encrypted files. Nothing was deleted. Update again and everything is back, together with what you did in the older version. |
| Home shows fewer or shorter artist mixes than before | Check *Library → Settings → Library and Home*. Mixes are made from your listening, so lowering the numbers only hides or shortens them and raising them builds them again. Nothing you saved is deleted. A mix can only hold what YouTube Music lists for the artist plus the songs you played, so a very high number may change little. |
| Home shows no *Artists you may like* or *Songs you may like* | They need an internet connection and a little listening first: play, like or download a few songs and open Home again. They are made at most every 12 hours (every hour after your library changes). Check that *Recommendations on Home* is on in *Library → Settings → Taste and recommendations*. Nothing is wrong if it says *Learning is off* and you turned that off yourself. |
| A song or artist keeps coming up that I do not like | Tap *Not interested* on it. Skipping it a few times also lowers it, and *Library → Settings → Taste and recommendations → Your taste* shows what Xtify currently thinks, with a button to allow hidden things again or to reset it all. |
| I forgot the passphrase of a backup file | That one file cannot be opened by anyone, Xtify included. Your playlists in the app are not affected. Save a new backup from *Library → Settings → Backup*. |
| Something else is broken | Library → settings icon → *Help → Copy debug info*, and send it with your report. |

---

## Disclaimer

Xtify is an independent personal project, not affiliated with YouTube, Google or Spotify. It hosts no music. You are responsible for how you use it. Please support the artists you love.

## Creator

[Xmoke](https://xmoke.is-a.dev)
