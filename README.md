https://github.com/user-attachments/assets/6c8c8702-e811-45f7-b42f-e2fe8030c3ae

<h1 align="center"><img src="docs/images/nano-icon.png" width="40" height="40" align="top" alt=""> Nano</h1>

<p align="center">
  Your notch, brought to life. A free, open source island for your Mac.
</p>

<p align="center">
  <a href="https://github.com/valenxi0/Nano/releases/latest">Download</a> ·
  <a href="https://trynano.app">Website</a> ·
  <a href="https://github.com/valenxi0/Nano/issues/new?template=bug_report.yml">Report a bug</a> ·
  <a href="https://ko-fi.com/valenxi">Support on Ko-fi</a>
</p>

---

Nano lives at the top of your screen, around the notch or floating below the
menu bar on Macs without one. Hover it for a dashboard. It also speaks up when
something happens: a volume change, AirPods connecting, a timer ending, or a
coding agent waiting on you.

Everything runs on your Mac. No account, no analytics, no ads.

## What it does

**The island and dashboard**
- Music controls for Apple Music, Spotify, and QQ Music
- Calendar with today's events and meeting links
- Weather for a place you choose
- Focus timer with breaks
- Camera mirror (nothing is recorded)
- File tray: drop files on the island, drag them out later, or AirDrop them
- Volume, brightness, Bluetooth and charging cards that replace the macOS ones

**Add-ons you turn on when you want them**
- **Agents.** See what your coding agents are doing, how much of your usage
  limit is left, and approve or answer them from the island. Works with Claude
  Code, Codex, Cursor, Gemini CLI, Grok, Kimi, OpenCode, Pi, Devin, Cline,
  Qwen Code, Kilo and Goose.
- **Quill.** Voice dictation that runs on your Mac. Hold a shortcut, talk, and
  the text is typed where your cursor is. Pick from Parakeet, Whisper and other
  local models.
- **Sketch.** Talk while you mark up the screen, and send both to your agent.
- **Cue.** A to-do list for each project, with prompts and screenshots. It can
  sync with Reminders, Todoist and other apps.
- **Mixer.** Volume for each app.
- **Agent Quota.** Codex’s remaining seven-day quota from Grafana, with its reset time. By 0ruuid.
- **System Monitor.** CPU, memory, startup and external disk capacity, and live upload/download.
  Add it in Bits, then open it from Settings or place its widget in the dashboard.
  Reorder or hide cards and pick a grid/list layout and dot, bar or numeric style.
  Click CPU or Memory to see the top apps and processes by usage. Sampling runs
  only while the monitor or its widget is visible; app sampling runs only in details.

To set up Agent Quota, enable it in **Settings → Bits**, then open **Agent Quota**
in the sidebar. Enter the Grafana HTTPS address, data source UID, optional
organization ID and host label, and a password or service account token. Nano
saves the connection in your Mac’s Keychain after **Test and save** succeeds.
Add the widget to a Medium or Status strip slot in **Settings → Dashboard**.
The quota refreshes automatically about every five minutes. This Bit does not
require Agents or change its official Codex usage readings.

**Look and feel**
- Notch or floating placement
- Regular or Mini island, with adjustable width and distance from the top edge
- Solid Black, Liquid Glass or Hybrid appearance
- Choose and arrange the widgets on the dashboard

## Install

1. Download the latest `Nano-x.y.z.dmg` from
   [Releases](https://github.com/valenxi0/Nano/releases/latest).
2. Open it and drag Nano to Applications.
3. Open Nano. Setup walks you through what you want and the permissions each
   part needs.

Requires macOS 14.6 or later on an Apple silicon Mac.

Nano follows the macOS interface language by default and supports English, Turkish,
and Simplified Chinese (简体中文). To override it, open **Settings → General →
Interface language**, select a language, and restart Nano.

Start a song in QQ Music for Mac, then choose **QQ Music** or **Automatic** in
**Settings → General → Music → Player**. Nano reads the track, artist, cover
(when available), and progress from macOS Now Playing. Playback controls work
while QQ Music owns that session. The GitHub Actions preview includes the
`media-control` helper; for other builds, install it with `brew install media-control`.

Nano checks GitHub once a day for a new release and tells you on the island.
You can turn that off in Settings › Privacy & About. Updates keep your settings
and permissions.

## Permissions

Nano asks only when you turn on something that needs it.

| Permission | Used for |
| --- | --- |
| Accessibility | Quill typing text, and jumping to an agent's window |
| Microphone | Quill and Sketch |
| Screen Recording | Sketch |
| System audio | Mixer |
| Calendar | The Calendar widget |
| Reminders | Syncing Cue with Reminders |
| Location | Weather, if you use your current location |
| Automation | Music controls, and jumping to Cursor or T3 Code sessions |
| Bluetooth | Accessory cards |
| Camera | The camera mirror |
| Full Disk Access and Contacts | Showing your Mac's notifications on the island, with contact photos (optional) |

## Privacy

- Agent activity, cues, dictation and settings stay on your Mac.
- Usage checks go straight to each agent's provider with the sign-in it
  already has. Nano never copies your credentials.
- Weather sends only the location you saved.
- The update check asks GitHub for the latest release. Nothing about you is sent.
- Speech models are downloaded only when you pick one.

## GitHub Actions preview builds

Download the Apple Silicon DMG from the latest successful **Build Nano DMG**
run in the repository’s **Actions** tab (GitHub sign-in required). Mount it and
double-click **Sign and Install Nano Preview.command**. Quit Nano and Nano Preview
before installing so they do not write to the same data simultaneously.

The installer uses a valid **Apple Development** identity already in your Mac’s
keychain. It installs only `/Applications/Nano Preview.app` and keeps the
`com.nanoapp.Nano.CIPreview` bundle identifier. It verifies that updates match
the previous locally signed app’s identity before replacing it. The first switch
from an ad-hoc preview can prompt for permissions again. This is for personal
testing, not notarized distribution. GitHub builds the DMG without any signing
secrets; the installer does not compile Nano.

## Build from source

Use Xcode 16.4 or later. Builds made with newer SDKs can also use the
system glass on macOS 26 and touch display detection on macOS 27.

To build the same Apple Silicon Preview locally, install CMake and run
`tools/build-local-preview.sh`. The DMG is in `Build/`. To build and update
an installed Preview in one command, quit Nano and run
`tools/build-local-preview.sh --install`. It uses the Preview installer and
checks the existing signing identity before replacing the app.

```sh
git clone https://github.com/valenxi0/Nano.git
cd Nano
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
# set DEVELOPMENT_TEAM in that file to your Apple team ID
open Nano.xcodeproj
```

Build and run the `Nano` scheme. To check that it compiles without signing:

```sh
xcodebuild -project Nano.xcodeproj -scheme Nano -configuration Debug \
  CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER=com.nanoapp.Nano.CompileOnly build
```

Sign with the same certificate every time you build. If the signature changes,
macOS forgets Nano's Accessibility permission and Quill can no longer type.
`tools/install-local-signed.sh` builds, signs and installs a copy that keeps
its permissions.

Weather needs a WeatherKit-enabled App ID, so it is off in builds signed with
a development certificate.

## Report a bug or ask for a feature

Use **Report a Bug** in Nano's menu bar menu or at the bottom of the Settings sidebar.
It opens a GitHub issue with your Nano and macOS versions filled in. You can
also [open an issue](https://github.com/valenxi0/Nano/issues/new/choose)
directly.

## Support Nano

Nano is free and stays free. If it's useful to you, a one-time tip on
[Ko-fi](https://ko-fi.com/valenxi) helps me keep building it. It's optional and
unlocks nothing.

## Credits

- Sketch's idea comes from [Scrawl](https://github.com/kitlangton/scrawl) by
  Kit Langton.
- The agent "working" orb is a SwiftUI port of
  [thinking-orbs](https://github.com/Jakubantalik/Libraries) by Jakub Antalik.
- Local speech runs on [FluidAudio](https://github.com/FluidInference/FluidAudio),
  [whisper.cpp](https://github.com/ggml-org/whisper.cpp) and
  [llama.cpp](https://github.com/ggml-org/llama.cpp).

Full licenses are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## License

[MIT](LICENSE) © valenxi
