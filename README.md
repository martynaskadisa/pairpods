<img src="visuals/header.png" alt="PairPods: One Mac. Two headphones. The app window shows audio playing on two pairs of AirPods Max.">

# PairPods

A minimal, beautifully crafted Mac app for sharing audio between two headphones. Works with AirPods, AirPods Max and other Bluetooth headphones.

- **One click.** Choose two headphones and press Share Audio. PairPods connects them and moves your Mac's sound to both.
- **A volume for each.** Yours can be loud while theirs is quiet.
- **Nothing in the background.** macOS does the playing, so sound keeps going on both even after you quit the app.

## Install

Requires macOS 26 and a Mac with Apple silicon.

[Download the DMG](https://github.com/martynaskadisa/pairpods/releases/latest/download/PairPods.dmg), or use Homebrew:

```sh
brew install martynaskadisa/tap/pairpods
```

## Build from source

Needs Xcode 26.

```sh
./build.sh            # builds PairPods.app
./build.sh --install  # also copies it to /Applications and opens it
```

To build a signed and notarized `PairPods.dmg` and update the Homebrew cask, you need [uv](https://docs.astral.sh/uv/) and a paid Apple Developer team:

```sh
APPLE_TEAM_ID=… ./dmg.sh
```

## How it works

PairPods creates a Core Audio multi-output device from the two headphones and makes it the Mac's sound output. Stop Sharing removes it again.

## License

[MIT](LICENSE)
