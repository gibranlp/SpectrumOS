# Stash updates with SpectrumOS

The normal SpectrumOS updater (`spectrum-update-run official`, `aur`, or `all`) checks the latest published stable Stash release after the package upgrade and ordered migrations succeed. The existing safety plan, confirmation, restore point, and package-manager flow remain in place. Flatpak updates still run in `all` mode.

`/usr/lib/spectrumos/stash-update --apply` installs the verified Linux x86_64 release into `/usr/bin/stash`. It requires root, so the runner uses the same sudo flow as package updates. It checks the published SHA256SUMS, optional GitHub asset digests, expected download size, and executable format before replacing the binary atomically. Failed downloads and verification leave the installed file untouched. Already-current binaries are not downloaded again; a known newer local release is preserved. Concurrent helper runs are locked, and a binary changed by another updater during a download is kept.

The packaged baseline is pinned to Stash 1.0.0 with its published checksum. `spectrum-desktop` continues to own `/usr/bin/stash`; this refresh follows Stash's existing system-wide self-update model. Pacman file checks can report that binary as changed after an upstream refresh. Future desktop upgrades can reinstall their bundled baseline, after which the SpectrumOS runner refreshes it again. Standalone `pacman -Syu` retains normal package behavior and does not perform this GitHub refresh.

Release identity is recorded in `/var/lib/spectrumos/stash/release.json`; the bundled identity is installed at `/usr/share/spectrumos/stash-release.json`. No music, downloaded podcasts, subscriptions, or user settings are modified.

Check without installing:

```sh
/usr/lib/spectrumos/stash-update --check
```

Retry only the Stash step after an offline or failed check:

```sh
sudo /usr/lib/spectrumos/stash-update --apply
```

A failed Stash refresh is reported separately and gives the overall runner a nonzero result; it does not undo successful package updates or prevent independent Flatpak updates. Package or migration failures skip the Stash refresh entirely.

The helper and bundle metadata are installed by both the desktop package recipe and the source installer. Regenerate the SpectrumOS source archive through the normal package-release preparation before building the next desktop package. No ISO build is needed to deploy or test this change.
