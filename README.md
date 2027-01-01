# ByteBar

See how much data your Mac has used this month, right in the menu bar.

ByteBar is a small, native macOS app that counts Wi-Fi and Ethernet traffic.
It's handy for keeping an eye on a hotspot or a capped connection.

- Download and upload totals for today and this month
- A separate total for metered connections, such as a phone hotspot
- Separate counters for different networks, such as home and work
- Optional launch at login
- No account, no analytics and no third-party dependencies

## Install

Requires macOS 14 Sonoma or later, on Apple silicon or Intel.

### Homebrew

```sh
brew install --cask alexraskin/tap/bytebar
```

### nix-darwin

With [Homebrew](https://brew.sh) installed and an up-to-date
[nix-darwin](https://github.com/nix-darwin/nix-darwin), add ByteBar to your configuration
and rebuild:

```nix
homebrew = {
  enable = true;
  casks = [
    {
      name = "alexraskin/tap/bytebar";
      trusted = true;
    }
  ];
};
```

`trusted` lets Homebrew load this cask from a third-party tap. Without it, the cask
may be skipped. nix-darwin doesn't upgrade installed casks unless you set
`homebrew.onActivation.upgrade = true`.

### Manual download

Download `ByteBar.zip` from the
[latest release](https://github.com/alexraskin/ByteBar/releases/latest), unzip it
and move ByteBar to your Applications folder.

### First launch

ByteBar isn't notarized by Apple, so macOS may block it the first time. If you're
comfortable running it, try to open it once, then go to **System Settings →
Privacy & Security** and click **Open Anyway**.

## Use

Look for ⇅ and your monthly total in the menu bar, and click it for the details.
To start ByteBar automatically, turn on **Launch at Login** in **Preferences**.

### Track networks separately

ByteBar starts with one counter for everything. To track a network on its own:

1. Connect to the network, then click **Split** to start a new counter.
2. When you change networks, pick the matching counter from the menu.

Switching is manual: all traffic goes to the selected counter until you pick another.
**Remove Split** merges counters. Your usage is kept, but the separate totals can't
be restored.

### Reset

**Reset totals** clears the selected counter. **Undo Reset** brings back its most
recent reset until the end of the month.

## Privacy

ByteBar reads the byte counters macOS keeps for each network interface. It doesn't
look at your traffic, the sites you visit or your Wi-Fi network names. It runs in the
macOS App Sandbox, makes no network connections and keeps your totals on your Mac.

## Accuracy

- ByteBar only counts while it's running.
- Traffic on your local network counts too, such as file sharing and backups.
- Days and months follow your Mac's calendar, not your provider's billing cycle.
- Totals are saved about every 30 seconds, so a crash can lose a little usage.

Use your provider's figures for billing.

## Uninstall

```sh
brew uninstall --cask bytebar
```

Add `--zap` to delete your saved usage as well. If you use nix-darwin, remove ByteBar
from your configuration first. If you installed ByteBar by hand,
quit it and move it to the Trash.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md)
for how to build, test and release ByteBar.

## License

[MIT](LICENSE)
