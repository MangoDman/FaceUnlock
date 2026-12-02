<p align="center">
  <img src="Screenshots/readme/logo.png" width="128" alt="FaceUnlock logo">
</p>

<h1 align="center">FaceUnlock for Mac</h1>

<p align="center">
  Look at your Mac and it unlocks. iPhone Duo’s “Unlock with Front Camera”,<br>
  as a free menu bar app for macOS 26 and later.
</p>

<p align="center">
  <a href="https://github.com/MangoDman/FaceUnlock/releases/latest/download/FaceUnlock.dmg"><b>Download for Mac</b></a> ·
  <a href="https://faceunlock.app">Website</a> ·
  <a href="https://faceunlock.app/docs.html">Docs</a> ·
  <a href="https://faceunlock.app/changelog.html">Changelog</a> ·
  <a href="https://faceunlock.app/feedback.html">Feedback</a> ·
  <a href="RESEARCH.md">Research</a>
</p>

<p align="center">
  <img src="Screenshots/readme/unlock-compact.gif" width="420" alt="A padlock and a face beside the notch; the face turns into a tick and the padlock opens">
</p>

> [!WARNING]
> **A 2D camera is not Face ID.** A video of you, and possibly a good photo or mask, could unlock your Mac. To unlock, the app saves your login password in your keychain and types it on the lock screen. It is provided as is, with no warranty. Keep Touch ID or your password for anything that matters.

## Contents

- [Features](#features)
- [How it looks](#how-it-looks)
- [Install](#install)
- [Set up](#set-up)
- [Settings](#settings)
- [Examples](#examples)
- [Security and privacy](#security-and-privacy)
- [Build from source](#build-from-source)
- [Project layout](#project-layout)
- [Status](#status)
- [Credits and licence](#credits-and-licence)

## Features

| | |
|---|---|
| **Beside the camera** | A padlock one side of the notch, your face the other. The face turns into a tick. |
| **Shows you how** | The face turns or blinks to match what is asked, and message icons move. |
| **Every Mac** | Notch, Dynamic Island, or a floating pill where there is neither. |
| **Liveness checks** | Glare and device-frame detection, a blink or head depth, and an optional random head turn. |
| **Appearances** | Separate scans for glasses, a hat and one alternate look, and it keeps up with you over time. |
| **Touch ID still decides** | Password or Touch ID after a restart, a time limit, too many attempts, or (if you choose) a number of days. |
| **Looks when you arrive** | Open the lid or lock the Mac and the shape appears by itself and looks for you. One look per wake, and it hides if nobody is there. |
| **Works in the dark** | If the camera can’t see your face, a soft white light flows out from the shape and stays until you’re in. |
| **Touch ID and password too** | Open the Mac with either and the same ring turns into the tick. |
| **No camera, no problem** | With the lid shut it points you to Touch ID or your password. |
| **Presence** | Lock when you leave, with a five-second countdown ring, and keep the display awake while you’re looking. |
| **Lock screen stays lit** | After a lock the display stays on for as long as your Mac’s own setting allows, instead of going black in seconds. That setting, and how soon the password is needed, are shown in FaceUnlock’s Settings and kept in step with System Settings (changing the display time asks for your Mac password). |
| **Private** | No network requests. Face data is encrypted numbers, never pictures. |

## How it looks

### Unlocking

| Beside a notch or island | No notch |
|:---:|:---:|
| <img src="Screenshots/readme/unlock-compact.gif" width="400" alt="Compact unlock animation"> | <img src="Screenshots/readme/unlock-pill.gif" width="400" alt="Pill unlock animation"> |

### In the dark

If the camera can’t see your face properly (a poor picture of it, a dim flat picture, or, if you ask, no face at all), a soft white light flows out from the shape across the top of the screen. It follows the shape’s outline, drifts and thins away with no edge, and stays on until you’re in, through any failed tries. A face that is seen well never lights it. In **Automatic** (the default) the light starts gentle and, while your face is still hard to read, grows brighter and wider, up to the extra brightness your display can show, then holds once you match. A retry starts where the last try got to.

| Compact | Pill |
|:---:|:---:|
| <img src="Screenshots/readme/halo-compact.gif" width="400" alt="A soft white light flowing out from the compact bar in a dark room"> | <img src="Screenshots/readme/halo-pill.gif" width="400" alt="A soft white light flowing out from the pill in a dark room"> |

In **Settings → Appearance** you can switch it off, choose **Light Strength** (Automatic, Comfort, Balanced, Reliable, or **Max**: pure white at full strength with all of the display’s extra brightness) and **Light Size** (Automatic, Small, Medium or Large), or let it also light when no face can be seen.

### Touch ID, your password and the countdown

Open the Mac with Touch ID or your password and the shape carries on in the same ring: the fingerprint, or four password dots, spreads out to the ring, which closes into the tick. When you walk off, an open padlock sits in a ring that fills over the five seconds before the Mac locks.

| Touch ID | Password | Locking in 5 seconds |
|:---:|:---:|:---:|
| <img src="Screenshots/readme/touchid-tick.gif" width="250" alt="A fingerprint spreading out to the ring, which turns into a tick"> | <img src="Screenshots/readme/password-tick.gif" width="250" alt="Four password dots spreading out to the ring, which turns into a tick"> | <img src="Screenshots/readme/locking-countdown.gif" width="250" alt="An open padlock in a ring that fills over five seconds"> |

### Styles

| Notch | Dynamic Island | Pill |
|:---:|:---:|:---:|
| <img src="Screenshots/readme/style-notch.png" width="260" alt="Expanding notch style"> | <img src="Screenshots/readme/style-island.png" width="260" alt="Dynamic Island style"> | <img src="Screenshots/readme/style-pill.png" width="260" alt="Pill style"> |

Automatic picks the compact style beside a notch or island, and the pill otherwise. **Settings → Appearance** lets you choose **Notch**, **Pill** or **Compact** yourself.

| Mac | What happens |
|---|---|
| MacBook with a notch | A padlock one side of the camera, the face the other. Messages drop below |
| Dynamic Island MacBook Pro (touch display, macOS 27) | The island widens the same way. **Untested on that hardware** |
| No notch: Intel, M1 Air, 13-inch Pro, external displays | A pill drops from the top edge and floats |

There is no public island API, so it is detected from the built-in display reporting touch, and its size is an estimate from Apple’s press images.

## Install

1. Open `FaceUnlock.dmg` and drag FaceUnlock to Applications.
2. Open it. macOS warns you because it isn’t notarized by Apple. Click **Done**, **not Move to Trash**.
3. In **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
4. On the next box choose **Open Anyway** again (the highlighted button is **Move to Bin**), then use Touch ID.
5. FaceUnlock opens its **setup guide**. It walks you through each step. macOS never grants these by itself: you allow the camera with one click and switch Accessibility on yourself.

Only do this for software you trust, or [build it yourself](#build-from-source).

## Set up

<p align="center">
  <img src="Screenshots/readme/setup.gif" width="220" alt="The head turning left, right, up and down as the arcs light">
</p>

| 1. Get started | 2. Turn your head | 3. Done |
|:---:|:---:|:---:|
| <img src="Screenshots/readme/setup-intro.png" width="240" alt="Setup introduction"> | <img src="Screenshots/readme/setup-capture.png" width="240" alt="Head turn scan"> | <img src="Screenshots/readme/setup-done.png" width="240" alt="Setup complete"> |

The first time, FaceUnlock opens a **setup guide**: it walks through the camera, your face, your password and Accessibility, then shows the menu bar and lets you try an unlock. Reopen it from **Settings → General → Setup Guide**.

<p align="center">
  <img src="Screenshots/readme/guide-welcome.png" width="230" alt="The setup guide welcome screen">
  <img src="Screenshots/readme/guide-accessibility.png" width="230" alt="Step by step Accessibility instructions">
  <img src="Screenshots/readme/guide-all-set.png" width="230" alt="You are all set">
</p>

1. Choose **Set Up Face Recognition**. Look left, right, up and down as it asks, face the screen, and press **Done** when the tick draws.
2. Try **Settings → Face Unlock & Password → Test Recognition**. It types nothing and shows the match score.
3. Enter your Mac password and allow **Accessibility** (and **Notifications** if you like).
4. Turn on **Unlock with Front Camera** and confirm with Touch ID.
5. Lock with Control-Command-Q, wait a few seconds, move the pointer and look at the screen.

If anything goes wrong, use your password or Touch ID as usual. **Settings → Activity** shows what happened.

## Settings

| Face Unlock & Password | Security | Appearance |
|:---:|:---:|:---:|
| <img src="Screenshots/readme/settings-main.png" width="270" alt="Face Unlock and Password settings"> | <img src="Screenshots/readme/settings-security.png" width="270" alt="Security settings"> | <img src="Screenshots/readme/settings-appearance.png" width="270" alt="Appearance settings"> |

| Page | What’s there |
|---|---|
| Permissions | Everything FaceUnlock needs, with a tick or a button for each |
| General | Status, open at login, licences, support, detailed log |
| Appearance | Style, preview as another Mac, which display, light for dark rooms (strength, size, and when no face can be seen), setup guide |
| Face Unlock & Password | Password, appearances, the main switch, Test Recognition |
| Security | Standard, High or Maximum; attention, solitude, matching |
| Lock & Presence | Time limit (5 minutes to 3 hours), password at least every few days, attempts, your Mac’s own display-off times and password delay (kept in step with System Settings), lock when you leave |
| Alerts & Sounds | Sounds, haptics, where alerts appear |
| Activity | Recent unlocks and refused attempts |
| Privacy | Automatic face updates, Reset FaceUnlock |

Every option is explained at [faceunlock.app/settings](https://faceunlock.app/settings.html).

## Examples

What you’ll see, and why:

| Turn your head | Not recognized | Password required |
|:---:|:---:|:---:|
| <img src="Screenshots/readme/message-turn.png" width="270" alt="Turn Your Head Left"> | <img src="Screenshots/readme/message-failure.png" width="270" alt="Face Not Recognized"> | <img src="Screenshots/readme/message-password.png" width="270" alt="Password Required"> |

| Situation | Result |
|---|---|
| You wake the locked Mac and look at it | Recognized, tick, unlocked |
| You open the lid, or lock the Mac and then wake it | The shape appears by itself and looks once. If nobody is there it hides, and the display can sleep |
| Just locked by you (Control-Command-Q, the menu bar button) | Shows “Locked” and waits for a wake, or for you to be still a moment and then move |
| The camera can’t see your face (dim room, shadows) | A soft light flows out from the shape and stays until you’re in |
| You open the Mac with Touch ID or your password | The same ring: fingerprint or dots spread out and turn into the tick |
| Another face, or a detected spoof | Refused. 5 of these (or 3 or 4, your choice) require your password |
| Your face, but no blink or head turn | Point at the notch to retry. Each try counts towards the limit |
| App just launched, time limit passed (45 minutes by default), or typing failed | Password or Touch ID required |
| You lower a protection setting | Touch ID or your password is asked for first |
| Attempts refused while locked | Reported after you unlock |
| Lock When You Leave is on and you walk off | An open padlock in a ring counts five seconds, then it locks and the lock screen stays lit as your Mac’s setting says. **Moving the pointer or pressing a key ends the countdown at once** |
| Lid closed (external display) | No camera: the shape points to Touch ID or your password, or asks for the password if Touch ID can’t be used |

## Security and privacy

**Before your password is typed:**

1. The face matches yours (Balanced or Strict).
2. No screen glare or phone-shaped edges.
3. **High** (default): a blink, or the depth of your nose showing as your head turns slightly.
4. **Maximum**: also a head turn in a random direction. It is measured from straight ahead, and your head must have been square to the screen first, so only the asked way counts.
5. Optionally: eyes open and facing the screen, and nobody else in view.

**Hardening:**

- Lock and unlock notices from macOS are believed only when the screen itself agrees, since other programs can imitate them.
- Security choices are kept in your keychain. Lowering any, or changing face data, needs Touch ID or your password.
- The password is typed only while the screen is locked and your account is on screen, and is never retried after a failure.
- The installed release uses the hardened runtime. The development build does not.

**Your data:**

- Face data is stored as numbers, not pictures, encrypted in `~/Library/Application Support/FaceUnlock`.
- The password and encryption key are in your login keychain. There is no Secure Enclave protection for matching.
- The app makes no network requests.
- **Settings → Privacy → Reset FaceUnlock** deletes all of it.
- With **Update Face Data Automatically** on (the default), up to eight newer captures are kept beside your setup scan, after a face unlock or when your password follows a scan that didn’t unlock. A capture must still closely resemble the setup scan, and is dropped after 30 days unused or 60 matches.

Found a security problem? Please don’t post it publicly: email security@faceunlock.app.

## Build from source

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

Install a hardened release in `/Applications` (macOS may ask for permissions again):

```bash
./Tools/install.sh
```

Or build and run for development:

```bash
xcodegen generate && xcodebuild -project FaceUnlock.xcodeproj -scheme FaceUnlock -derivedDataPath build build && open build/Build/Products/Debug/FaceUnlock.app
```

Run the tests:

```bash
xcodegen generate && xcodebuild -project FaceUnlock.xcodeproj -scheme FaceUnlock -destination 'platform=macOS' test
```

Redraw the screenshots and animations (development builds only; `--demo` hides your details):

```bash
build/Build/Products/Debug/FaceUnlock.app/Contents/MacOS/FaceUnlock --snapshots shots --demo --backdrop picture.jpg
```

Intel Macs can run it on macOS 26 (macOS 27 drops Intel); `./Tools/install.sh` builds a universal app.

### Sounds

Effects timed to the animations play with trackpad haptics on the same beats. The files are in `Resources/Sounds`, and `Tools/make_sounds.py` composes them. **They are not under the MIT License:** use them only as part of FaceUnlock. Don’t sell, share or reuse them elsewhere ([details](LICENSE-ASSETS.md)).

## Project layout

| Folder | Contents |
|---|---|
| `Sources/Core` | Unlock rules, security settings, setup state machine, matching (unit tested) |
| `Sources/Vision` | Camera, face landmarks, embedding |
| `Sources/Liveness` | Glare, device-frame, head-depth and blink checks |
| `Sources/System` | Keychain, lock screen, display, notifications, activity log |
| `Sources/UI` | Setup, settings, glyph animations, notch panel |
| `Models` | SFace ([OpenCV Zoo](https://huggingface.co/opencv/face_recognition_sface), Apache-2.0), converted by `Tools/convert_sface.py`. An optional anti-spoofing model is [not included](ThirdParty/NOTICES.md) |
| `Tests` | Unit tests |
| `Tools` | Install, icon and model conversion scripts |

The website’s source is kept separately.

## Status

**Confirmed** on one MacBook Pro, macOS 27.0.1: recognition, real lock-screen unlocks with the liveness, typing and animation code, the face setup scan (including one with glasses), the dark-room light (lit, kept on through retries, gone at unlock), the direction of the Maximum head turn (measured: your own left and right read opposite signs, and the two readings agree), the Touch ID and password ticks, lock-when-you-leave with its countdown, and the lock screen staying lit after a lock.

**Not confirmed:** ending the lock countdown by moving or typing, changing the display-off time from FaceUnlock (it needs the macOS password prompt), photo and video attempts against the liveness checks (tested on simulated data only), the Maximum challenge, hat scans, another person, a real time-limit expiry, the card shown with the lid shut (with or without a Touch ID keyboard), Max and the brightest steps of the dark-room light on a real lock screen in a dark room (the display does grant the extra brightness: its headroom went from 1.2 to 5.3 times ordinary white), Intel Macs, and Macs without a notch or with a Dynamic Island. Masks are not supported.

## Credits and licence

### With thanks

FaceUnlock is inspired by Apple’s “Unlock with Front Camera” feature on iPhone Duo. It is an independent project: it is not made by, endorsed by or affiliated with Apple.

“Face unlock” is a common term for unlocking a device with your face. We don’t claim exclusive rights to those words, and this FaceUnlock is not connected with other apps that share the name. Its home is [faceunlock.app](https://faceunlock.app).

### What you may use

| Part | Terms |
|---|---|
| Source code | Free to use, change and share under the [MIT License](LICENSE) |
| Sounds | Included, but reserved. Use them only as part of FaceUnlock: no selling, sharing or reuse without written permission ([details](LICENSE-ASSETS.md)) |
| Logo design, animations and transitions | Our own work; only the logo design is inspired by Apple. No rights reserved, and others can use them too |

### Third-party work

- Face recognition uses the [SFace model](https://huggingface.co/opencv/face_recognition_sface) from OpenCV Zoo, under Apache 2.0.
- The app can load an [anti-spoofing model](https://github.com/facenox/face-antispoof-onnx), which is not included in this repository or the download.
- Full notices: [ThirdParty/NOTICES.md](ThirdParty/NOTICES.md).

Apple, Mac, iPhone, Face ID and Touch ID are Apple trademarks. Apple icons and artwork shown in the website and app belong to Apple, and other app icons to their owners.

The same credits are on [faceunlock.app/licence](https://faceunlock.app/licence.html).
