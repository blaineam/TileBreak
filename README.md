<p align="center">
  <a href="https://wemiller.com/apps/tilebreak/"><img src="docs/readme/icon.png" width="128" height="128" alt="Tile Break's app icon"></a>
</p>

<h1 align="center">Tile Break</h1>

<p align="center"><b>Match. Combo. Clear.</b></p>

<p align="center">
  <a href="https://apps.apple.com/app/id6772609707"><img src="docs/readme/app-store.png" height="44" alt="Get Tile Break on the App Store"></a>&nbsp;
  <a href="https://wemiller.com/apps/tilebreak/"><img src="docs/readme/website.png" height="44" alt="See more on the website"></a>
</p>

<p align="center">
  <img src="docs/readme/hero.webp" width="100%" alt="Four Tile Break screens: the home screen, the Blossom board on iPad, the full 144-tile Garden board, and the Torii board with animal tiles">
</p>

There's a special sadness in a mahjong board that was never winnable. You did everything right, and the last two tiles are sitting on top of each other, looking pleased with themselves.

That doesn't happen here. Tile Break deals every board by playing it through first, so there's always a way to clear it. Finding it is your job.

It's mahjong solitaire for iPhone and iPad: tap two free tiles that match, and keep going until the table is empty. On your Home Screen it goes by Tilebreak, all in one word.

## On the table

- **A long game or a short one.** Classic is the full 144 tiles on seven layouts. Arcade has sixteen smaller boards with bigger tiles, about one coffee long.
- **Streaks.** Quick matches multiply your score up to five times. A hint or a wrong tap ends the streak, so squint first.
- **Six themes, four sets of tiles.** Traditional faces, icons, garden plants or animals, on any theme you like. Each theme makes up its own music as you play.
- **Friends by link.** Clear one board together, or race on identical ones. They can join from iOS or any browser.
- **Records worth beating.** There are six leaderboards and 19 achievements, and your best shows up next to every result.
- **No fuss.** No ads, no tracking and no sign-in. Solo games work in airplane mode.

## Get it

[Tile Break is on the App Store](https://apps.apple.com/app/id6772609707) for iPhone and iPad, with iOS or iPadOS 26 or later.

You buy it once, and the whole base game is yours. If you'd like more, there are optional themed packs, each with six new board shapes, a table theme and music. You buy those once too, one at a time or as the Complete Collection, and you can claim one pack free.

## Build it yourself

You need a Mac with Xcode 26 or later. One more open-source project, [Tether](https://github.com/blaineam/Tether), runs the games with friends and has to sit next to this one:

```sh
mkdir teahouse && cd teahouse
git clone https://github.com/blaineam/Tether.git
git clone https://github.com/blaineam/TileBreak.git
open TileBreak/Tilebreak.xcodeproj
```

Choose your own team under Signing, then press Run. After a change to `project.yml`, run `xcodegen generate` to make the project file again.

Wondering how you deal a board that can always be won? You start with an empty table and work backwards. [How Tile Break works](docs/HOW-IT-WORKS.md) has that story, and the rest.

## Pull up a chair

Bugs, ideas and pull requests are all welcome. [Open an issue](https://github.com/blaineam/TileBreak/issues), or read [how to contribute](CONTRIBUTING.md) first. We keep things friendly here, and the [code of conduct](CODE_OF_CONDUCT.md) says how. For a security problem, please use **Report a vulnerability** on the Security tab.

## License

Tile Break's code is free software under the [GNU AGPL, version 3 or later](LICENSE). Read it, learn from it, change it and share it, as long as you pass the same freedoms on.

The name, icon and artwork stay with Tile Break, and [TRADEMARKS.md](TRADEMARKS.md) explains what that means for a fork. Parts made by other people keep [their own licenses](THIRD-PARTY-NOTICES.md).

<p align="center"><sub>Made by <a href="https://wemiller.com">Blaine Miller</a>, along with <a href="https://wemiller.com/apps/">a whole family of apps</a>.</sub></p>
