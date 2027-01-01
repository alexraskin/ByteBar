# Contributing to ByteBar

## Build and run

Open `bytebar.xcodeproj` in Xcode 27, select My Mac and press Command-R.
Look for ⇅ in the menu bar. ByteBar has no Dock icon.

Xcode builds use a placeholder bundle ID. Release builds use
`com.alexraskin.bytebar`, so the two keep separate preferences and usage history.

## Test

Check the counters, calendar logic and storage:

```sh
swiftc bytebar/Traffic.swift Tests/main.swift -o /tmp/bytebar-check
/tmp/bytebar-check
```

Run the same checks and build the universal release app:

```sh
bash .github/package.sh 1.2.3 /tmp/ByteBar.zip
```

Pull requests run this script too. It calls swiftc directly, so keep its
deployment target and sandbox settings in sync with Xcode.

## How it works

- ByteBar samples the Mac's `en` interfaces, typically Wi-Fi and Ethernet, once a
  second. A counter reset can drop a sample.
- Totals are stored in UserDefaults. They are saved about every 30 seconds while
  traffic flows, after each action and on quit.
- If saved totals can't be read, ByteBar keeps a copy under `totals.corrupt` and
  starts fresh.
- Versions up to 0.0.4 saved manual splits under `networks`. ByteBar combines them the
  first time it runs and leaves the original in place.

## Release

[Songmu/tagpr](https://github.com/Songmu/tagpr) maintains a release pull request on
pushes to `main`. Merging it creates a version tag. The same workflow then tests and
builds the app, publishes `ByteBar.zip` on GitHub Releases and updates
`Casks/bytebar.rb` in `alexraskin/homebrew-tap`. If the tap push fails, rerun the
failed job to reuse the published archive.

Release builds are ad-hoc signed and not notarized.

### Repository setup

- Under Settings → Actions → General, allow GitHub Actions to create pull requests.
- Add an Actions secret named `TAP_GITHUB_TOKEN` with Contents read/write access to
  `alexraskin/homebrew-tap`. It must be able to push to the tap's default branch.
