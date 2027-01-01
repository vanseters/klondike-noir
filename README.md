<p align="center">
  <img src="docs/icon.png" width="128" alt="App icon: an ace of hearts over a black and gold Art Deco card back">
</p>

<h1 align="center">Klondike Noir</h1>

<p align="center">
  Klondike solitaire in black, ivory and gold, written in Swift: a native SwiftUI app for Apple Silicon Macs<br>
  and a native GTK 4 app for Arch Linux and Omarchy on ARM.<br>
  A spotlit black table, Art Deco card backs, original engraved court cards, winnable deals rated from Easy to Grandmaster, stats, achievements
  and synthesized sound. No dependencies, no audio or image files.
</p>

<p align="center">
  <img src="docs/screenshot.png" width="840" alt="A new game in the Mac app: seven columns of cards on a spotlit black table, with the stock and empty foundations above">
</p>

<p align="center">
  <img src="docs/court-cards.png" width="420" alt="The twelve court cards: Jacks, Queens and Kings in each suit">
</p>

## Features

**Play**
- Standard Klondike: 7 tableau columns, 4 foundations, stock and waste, unlimited passes
- Draw One or Draw Three
- Drag and drop single cards or whole runs, or click a card to send it to the best legal spot
- Unlimited undo, restart the deal, and Auto Finish once every card is face up
- Pause: stops the clock and hides the table while you step away
- A "No more useful moves" warning that ignores pointless back-and-forth moves and knows which
  stock cards you can still reach

**Difficulty**
- Six levels, Easy to Grandmaster, plus plain random deals. The rules never change; the level picks the deal.
- Every level's deals were proven winnable by the built-in solver, then rated by how much backtracking the
  solver needed: Easy is the easiest 30% of winnable deals, then Medium 25%, Hard 20%, Expert 13%,
  Master 7% and Grandmaster the hardest 5%. Random deals may be unwinnable.

**Progress**
- Statistics per level and draw mode: games, wins, win rate, streaks, fastest and average win, high score
- XP for every game, player levels with rank titles from Novice to Grandmaster, and 10 achievements
- A started game you abandon or quit counts as a loss

**Look and sound**
- A noir look: a black table under a single spotlight, black-and-gold Art Deco card backs, ivory cards,
  and deep red as the only colour accent
- All card art drawn in code: double-ended, engraving-style portraits on the court cards, each suit in its own colours
- Sound effects synthesized at launch: riffle shuffle, draw, place, flip, foundation, undo and a win chime,
  with an on/off switch

## Install on a Mac

1. Download the latest **Klondike-Noir-vX.Y.Z.zip** from the [Releases page](https://github.com/vanseters/klondike-noir/releases/latest) and double-click it to unzip.
2. Drag **Klondike Noir** into your **Applications** folder.
3. Open it. The app is ad-hoc signed rather than notarized by Apple, so the first time macOS warns that it can't check it:
   - **macOS 15 Sequoia and later:** click **Done**, open **System Settings ▸ Privacy & Security**, scroll down and click
     **Open Anyway**, then confirm.
   - **macOS 13–14:** right-click (or Control-click) the app, choose **Open**, then click **Open**.

   You only need to do this once. Requires macOS 13 Ventura or later on an Apple Silicon Mac.

## Install on Omarchy or Arch Linux (ARM)

1. Download the latest **klondike-noir-X.Y.Z-1-aarch64.pkg.tar.xz** (or `.zst`) from the
   [Releases page](https://github.com/vanseters/klondike-noir/releases/latest). Linux packages start with version 1.1.0.
2. Install it. This also installs GTK 4 if you don't have it:

   ```bash
   sudo pacman -U ~/Downloads/klondike-noir-*-aarch64.pkg.tar.*
   ```
3. Open **Klondike Noir** from the app launcher, or run `klondike-noir`.

It is a native Wayland app that fits itself to whatever tile it's given. To have Hyprland float it instead, add a window
rule for the class `io.github.vanseters.KlondikeNoir`. Statistics and settings are kept in
`~/.local/share/klondike-noir/save.json`. Remove the game with `sudo pacman -R klondike-noir`.

## Releases

Pushing a tag like `v1.1.0` builds both apps on GitHub Actions and publishes them as a Release
(notes come from `docs/release-notes/<tag>.md`).

## Build it yourself

### Mac

Requirements: an Apple Silicon Mac, macOS 13 Ventura or later, and Xcode 15+ or just the Command Line Tools
(`xcode-select --install`). The code avoids SwiftUI's `@State` macro, whose compiler plugin ships only
with full Xcode.

```bash
git clone https://github.com/vanseters/klondike-noir.git
cd klondike-noir
./make-app.sh            # builds "build/Klondike Noir.app" (ARCH=x86_64 ./make-app.sh for Intel)
open "build/Klondike Noir.app"
```

Other ways to run it:

- `swift run -c release` runs it straight from the terminal
- Open `Package.swift` in Xcode, pick the **KlondikeNoir** scheme and **My Mac**, and press ⌘R
- `swift test` runs the engine tests

### Linux

Requirements: Swift 5.9 or later, GTK 4.12 or later and the PulseAudio client library, with their development files
(`apt install libgtk-4-dev libpulse-dev` on Ubuntu 24.04; `pacman -S gtk4 libpulse` on Arch). Sound works with PipeWire too.

```bash
swift run klondike-noir   # run it straight from the terminal
swift test                # engine tests plus the Linux app's own
./make-linux.sh           # builds build/klondike-noir-linux-<arch>.tar.gz
```

Swift isn't packaged for Arch Linux ARM, so the released package is built on Ubuntu for ARM with the Swift runtime
linked in, then packaged by `packaging/arch/PKGBUILD` and tested on Arch Linux ARM.

## Keyboard shortcuts

On Linux, use Ctrl in place of ⌘. Ctrl+Q quits.

| Action | Keys |
| --- | --- |
| New game | ⌘N |
| Restart this deal | ⌘R |
| Pause / resume | Space (or ⌘P) |
| Undo | ⌘Z |
| Draw from the stock | ⌘D (or click it) |
| Auto Finish | ⌘F |
| Statistics | ⌘⇧S |
| Sound on/off | ⌘⇧M |

## Scoring

| Action | Points |
| --- | --- |
| Any card to a foundation | +10 |
| Waste to tableau | +5 |
| Turn over a tableau card | +5 |
| Foundation back to tableau | −15 |
| Recycle the waste (Draw One only) | −100 |

## How it's built

```
Sources/KlondikeCore/      Pure Swift, no UI, builds and tests on Linux too:
                           rules, scoring and undo, the solver, difficulty levels and the
                           library of rated deals, stuck-position detection, stats and XP,
                           sound synthesis, table layout and the court-card artwork data
Sources/KlondikeNoir/      The SwiftUI app: window and menus, board layout, drag and drop,
                           card art (including CourtArt), statistics window, audio playback
Sources/KlondikeLinux/     The GTK 4 app: the same game drawn with Cairo and GTK's scene graph,
                           with sound through PulseAudio or PipeWire
Sources/CGtk4, CPulseSimple  Module maps that let Swift call those C libraries
Tests/KlondikeCoreTests/   Engine tests, including 200 randomized games checking invariants
Support/                   Info.plist and app icon used by make-app.sh
Tests/KlondikeLinuxTests/  Tests for the Linux app's timing, statistics and saving
packaging/                 Linux menu entry, icons, Arch package and a headless launch test
make-linux.sh              Builds the Linux app into a tarball
make-app.sh                Builds and ad-hoc signs "build/Klondike Noir.app"
```

The rated deal library (`DealLibraryData.swift`) was generated offline by running the solver on
8,000 random deals. Deals are reproduced from seeds by the engine's own shuffle, so they are identical
on every machine.

## License

[GNU General Public License v3.0](LICENSE). You're free to use, study, change and share this code,
but anyone who distributes a modified version must release its source under the same license.
