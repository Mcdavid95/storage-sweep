# Storage Sweep

A tiny native macOS app (about 2 MB, an 850 KB download, no dependencies) that turns your disk into a fantasy island: every folder is a territory sized by the space it takes, the biggest ones are the biggest monsters, and cleaning up is the game. It also recommends what's safe to delete.

## Download

**[⬇ Download Storage Sweep for Mac (.dmg)](https://downloads.unclejabs.com/storage-sweep)** · macOS 14+, Apple Silicon and Intel · also on [unclejabs.com](https://unclejabs.com/work/storage-sweep/)

Open the DMG, drag **Storage Sweep** into Applications, then open it. It's signed with a Developer ID and notarized by Apple, so it opens like any other app (macOS asks once to confirm an app downloaded from the internet). Updates install from inside the app.

## Build & run

Needs macOS 14+ and the Xcode Command Line Tools (`xcode-select --install`). No Xcode project. With the macOS 27 SDK, SwiftUI's `@State` macro needs full Xcode; on a Mac with only the Command Line Tools, `build.sh` falls back to the newest macOS 26 SDK (or pass `SDK=/path/to/MacOSX.sdk`).

```bash
./build.sh && open build/StorageSweep.app
```

Pass a folder to scan it straight away: `open build/StorageSweep.app --args --scan=$HOME/Downloads`

## Sharing it

```bash
VERSION=1.1 ./release.sh                                   # builds dist/StorageSweep.dmg
VERSION=1.1 NOTES="What's new in 1.1" ./cloudflare/publish.sh  # signs it and makes it the latest version
```

`release.sh` makes `dist/StorageSweep.dmg` (~0.8 MB): a universal app (Apple Silicon + Intel, macOS 14+), an Applications shortcut and `Read me.txt`. `publish.sh` checks the DMG really contains that version, signs it, and uploads to R2 in a safe order: the DMG, then the signed `release.json` update manifest, then the `latest` pointer. The download link and the in-app updater both serve the new version immediately.

**Signing and notarization:** with a Developer ID Application certificate in the keychain (`SIGN_ID`, a SHA-1 or name; defaults to the team 2FHVFN9BUP certificate) and a notary profile saved with `xcrun notarytool store-credentials storage-sweep …` (`NOTARY_PROFILE`), `release.sh` signs the app with the hardened runtime, notarizes and staples it, then does the same for the DMG, and checks that Gatekeeper accepts both. Notarization can take hours for a new team; if the wait times out, rerun with the printed id to pick up where it stopped without rebuilding: `VERSION=1.1 APP_NOTARY_ID=<id> ./release.sh`. `SIGN_ID=- ./release.sh` builds an unsigned DMG with `How to open.txt` (the "Open Anyway" steps) instead. Signed builds are identified by the team, not a hash of the file, so macOS keeps folder permissions across updates.

**Signing key:** updates are signed with an Ed25519 key at `~/.config/storage-sweep/update-signing.key` (never in the repo; back it up somewhere safe). Its public half is built into the app (`Updater.publicKey`), and the app refuses any update not signed by it. Without the key you can't ship updates to existing installs. `swift tools/update-key.swift public <keyfile>` prints the public key.

**Downloads are counted** by a Cloudflare Worker (`cloudflare/`): `downloads.unclejabs.com/storage-sweep` serves the latest DMG from R2 and records each real download in D1 (time, country, version, referring site, platform; no IPs). Resumed chunks, link previews and bots aren't counted; in-app updates are counted separately from new downloads, and update checks (`/storage-sweep/latest.json`) aren't counted at all. Stats: `downloads.unclejabs.com/stats` (password is the `STATS_PASSWORD` Worker secret; change it with `npx wrangler secret put STATS_PASSWORD` in `cloudflare/`). Older versions: `?v=1.0`. From 1.1 the app is signed and notarized, so people open it with a normal double-click; 1.0 was ad-hoc signed and needed **Open Anyway** once.

## Updates

**Storage Sweep › Check for Updates…**, the ⬆️ badge in the top bar, or the Updates section of the character sheet.

- **Check automatically** (on by default): at launch and then at most once a day the app fetches `latest.json` from `downloads.unclejabs.com`. Nothing about your files is sent.
- **Download and install automatically** (off by default): a found update downloads in the background and installs when you quit, or right away with **Restart Now**.
- Every update is checked before installing: size and SHA-256 must match the manifest, the manifest must be signed by the publisher's key, and the new app must have the right bundle ID, version and a valid code signature. The swap is done by a tiny helper after the app quits, and the old version is restored if anything fails.
- If the app is running from the disk image or hasn't been moved to Applications yet, it can't replace itself: it opens the new disk image so you can drag it over.
- `--update-feed=<url>` points a build at a test feed (e.g. `wrangler dev`, published with `WHERE=--local BASE=http://localhost:8787`).

## How it works

- **Scanner** (`Sources/Scanner.swift`): `fts(3)` walk, one thread per top-level subfolder. Counts allocated bytes (what's actually on disk), doesn't follow symlinks or cross into other volumes. Only folders are kept in memory; files are just summed.
- **Map**: your folder as a fantasy island. Each subfolder is a territory sized by its disk use, with organic borders, rivers running to the sea and a coastline (the squarified layout run through a smooth noise warp). Terrain follows the monster tier: 🌾 meadows → 🌳 woods → 🌲 forest → ⛰️ highlands → 🏔️ peaks. Territories get fantasy names (the real folder name shows underneath; press N to name one yourself). Walk your hero with WASD/arrows (⇧ sprint) or click; ⏎ enters, Esc leaves, F fights. Zoom with ⌘= / ⌘− / pinch: the camera follows the hero and a minimap appears. Unexplored land sits under fog; 💰 marks territories holding bounties. The ⓘ button explains everything.
- **Ranking**: the same folders as a leaderboard bar chart.
- **Size / Files** toggle switches the metric everywhere.

## Bounty board (cleanup recommendations)

After every scan, a rule-based advisor (`Sources/Advisor.swift`, no network, no AI) lists folders and files over 25 MB it recognises, in three groups:

- ✅ **Safe to delete**: app caches (`~/Library/Caches/*`, browser/editor caches), logs, Xcode DerivedData, framework build caches (`.next`, `.turbo`, …). Recreated automatically. One button slays them all.
- 🔁 **Rebuilt when needed**: project `node_modules`, Python venvs, Rust `target`, package caches (`~/.npm`, pnpm, Go modules, Gradle, Maven, Cargo…). Safe, but costs a re-download or rebuild.
- 👀 **Review first**: installers and archives in Downloads, big files untouched for 6+ months, iPhone backups, Ollama models, Xcode archives and simulators. Docker's disk image and the Trash are listed but must be handled outside the app.

Folders on the board get a 💰 badge on the map. Claiming a bounty earns bonus XP.

## Themes

Pick a world in the character sheet, on the welcome screen or under **World › Theme**. Each theme swaps the palette (each a validated one-hue tier ramp), the 5 hand-drawn monsters, place names, ranks, terrain, heroes, spell names and effects, ambience and jingles. Each theme remembers its own hero.

| Theme | Monsters (small → huge) | Feel |
|---|---|---|
| 🧙 Fantasy | Microbe · Gremlin · Ogre · Dragon · Titan | green islands, fireflies, serif italics |
| 🐺 Westeros (Game of Thrones) | Crow · Gold Cloak · The Mountain · Drogon · Night King | the Seven Kingdoms: house-sigil heroes, ravens, Dracarys, snowfall, engraved capitals |
| 🏴‍☠️ Pirates & Hunters (One Piece × Hunter x Hunter) | Den Den Mushi · Kiriko · Wano Oni · Pacifista · Sea King | Haki, Nen and the Grand Line: Wano-pink islands, falling petals, rounded lettering |
| 🤖 Futuristic | Glitch · Drone · Sentinel · Mech · Overmind | neon grid city, rising data, monospace |

Westeros and Pirates & Hunters are **fan themes**: they borrow place, character and technique names from their source works and are not affiliated with HBO, George R. R. Martin, Eiichiro Oda, Yoshihiro Togashi, Shueisha or Toei Animation. All artwork is original and drawn in code; no quotes, music or official art is used.

## The game

- Every folder is a monster, ranked by size: < 100 MB · < 1 GB · < 10 GB · < 50 GB · 50 GB+ (Microbe → Titan in Fantasy). All 20 monsters are drawn in code (`Sources/Sprites.swift`); themes live in `Sources/Themes.swift`.
- **Slay** a folder = Move to Trash (always recoverable). Bigger monsters give more XP. System folders, your home folder and its standard subfolders can't be slain. The top bar shows how much of what you slew still sits in the Trash, so the game never claims space that isn't free yet.
- **Spells** (keys 1–5, cost mana that refills over time and on every slay): ✨ Reveal lifts all fog · 🔮 Treasure Sense draws a golden trail to the richest bounty · 🌀 Teleport blinks to the biggest monster · 🔥 Fireball burns every ✅ safe bounty in the realm (to the Trash, with confirmation) · 🏠 Recall returns home.
- **Your hero**: pick from 12 heroes and name them in the character sheet (click your badge, top left). XP, levels, ranks, 15 achievements, a daily quest.
- **Sound** is synthesized at runtime (no audio files): each monster has its own voice, every spell its own sound. Volume and mute in the speaker menu.
- **Animation & ambience**: island rises from the sea while scanning, fireflies at night and pollen by day, drifting cloud shadows, breathing bosses, explosions, spell effects. All idle motion respects Reduce Motion.
- **Accessibility**: VoiceOver can reach every monster on the map (with Enter and Slay actions); Ranking is a plain list alternative to the map.
- Progress is saved in `UserDefaults` (`com.mcdavid95.storagesweep`).

## App icon

`assets/AppIcon.icns` (137 KB) is built from `assets/icon-source.jpg` by `swift tools/make-icon.swift assets/icon-source.jpg build/AppIcon.iconset && iconutil -c icns build/AppIcon.iconset -o assets/AppIcon.icns`. To keep it small it holds one PNG per pixel size up to 256 px (add `--large` for a 512 px slot). The release binary is built with `-Osize` and stripped, so the whole universal app is about 2 MB (an ~850 KB DMG).

Some folders (Mail, Safari, other apps' containers) are protected by macOS. Give the app Full Disk Access in System Settings › Privacy & Security to include them.
