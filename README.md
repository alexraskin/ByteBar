# ByteBar

A native macOS 14+ menu bar network monitor. Click the monthly total to see
daily, monthly and metered usage for the selected network.
Open **Preferences** to enable **Launch at Login** or choose **About ByteBar**
to see the installed version.
If macOS requires approval, follow the link to Login Items in System Settings.

## Run

Open `bytebar.xcodeproj` in Xcode 27, select My Mac and press Command-R.
Look for ⇅ in the menu bar. ByteBar has no Dock window or external dependencies.

## Separate networks manually

Click **Split** after switching access points or plugging in Ethernet. ByteBar
starts a new counter immediately, using the connection type and a number when needed.
Use the Network picker to resume a previous counter. All traffic goes to the
selected counter, even if several interfaces are active.

Select a counter and click **Remove Split**. With two counters this returns to
**All networks**. With more, choose which counter receives the selected usage
or choose **Combine All Networks**. ByteBar asks before merging. Merging preserves usage and combines reset
backups, but removes the separate breakdown for the merged counters.

**Reset totals** clears only the selected counter. **Undo Reset** restores its
most recent reset within the current calendar month, even after relaunching.
Usage recorded since the reset is retained. Yesterday’s traffic stays out of
today’s total.

## What counts

ByteBar samples this Mac's en interfaces (typically Wi-Fi and Ethernet) each
second while running. Local transfers count. Totals use local calendar days
and months and persist in UserDefaults. ByteBar saves about every 30 seconds while
traffic flows, after each action and on quit, so a crash can lose up to 30 seconds.
If saved totals cannot be read, it keeps a copy under `networks.corrupt` and starts fresh. ByteBar does not inspect packet contents or read Wi-Fi names.

Counter resets or wraps can drop a sample. Use your carrier’s records for billing.

## Check the counters and calendar logic

```sh
swiftc bytebar/Traffic.swift Tests/main.swift -o /tmp/bytebar-check
/tmp/bytebar-check
```

[MIT license](LICENSE)

## Homebrew

After the first release, install with `brew install --cask alexraskin/tap/bytebar`.
Release builds are ad-hoc signed and have no Apple notarization. Gatekeeper
may block first launch. If it does, try to open ByteBar once, then go to
System Settings → Privacy & Security and click **Open Anyway**. The cask leaves
macOS quarantine protection intact.

`brew uninstall --zap --cask bytebar` also deletes saved usage history.

## Publishing

Pull requests run the tests and build the release package.

Use a public GitHub repository with `main` as its default branch. Under
Settings → Actions → General, allow GitHub Actions to create pull requests.
Add an Actions secret named `TAP_GITHUB_TOKEN` with Contents read/write
access to `alexraskin/homebrew-tap`. The token must be able to push to the
tap's default branch.

[Songmu/tagpr](https://github.com/Songmu/tagpr) maintains a release PR on
pushes to main. Merge it to create a version tag. The same workflow uses
that tag to run tests, build a universal macOS app and publish `ByteBar.zip`
on GitHub Releases. It updates `Casks/bytebar.rb` in the tap with the version
and SHA-256. If the tap push fails, rerun the failed job to reuse the
published archive.

To test packaging locally with Xcode installed, run
`bash .github/package.sh 1.2.3 /tmp/ByteBar.zip`. Packaging uses swiftc
directly. Keep its deployment target and sandbox settings in sync with Xcode.
The release bundle ID is `com.alexraskin.bytebar`, so its preferences and
usage history are separate from the Xcode placeholder build.
