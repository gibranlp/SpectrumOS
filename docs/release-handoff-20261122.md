# November 22, 2026 update handoff

The November 22 weekly updates are published to signed Stable and installed on this PC. Desktop 1.1.41-2, Hyprland 1.0.7-1 and SDDM 1.0.2-1 join the already-published Igor 0.3.7-1. See [package verification](package-release-20261122.json) and [website verification](site-release-20261122.json). The ISO download is unchanged.

## Required changes

- Web Apps V2: bottom-center manager, Super + Ctrl + W, metadata/icon preview, launcher entries, separate persistent browser sessions, Brave-first standalone windows with Chrome/Chromium fallbacks, editing, and complete removal. See [Web Apps](web-apps.md).
- Optional enforced breaks: themed full-screen countdown and input blocking, ten-second advance notice, two snoozes with 5/10/30-minute choices, and short conditional widget help.
- Separate, larger Game Mode toggle above bar profiles, with Super + Shift + Z and the corresponding Keyboard Shortcuts entry.
- Search in Keyboard Shortcuts.
- Notifications in Game Mode while retaining Do Not Disturb; reliable replacement, property updates, and expiry for notifications such as Thunar drive-unmount messages.
- Shared background monitoring and gaming controller, fewer status subprocesses, watched UKVM and Focus state, selective closed-view release, hidden Igor animation suspension, and the HotKey and login-status optimizations documented in [the implementation report](idle-optimizations-20261119.md).
- Keep the underlying bar, widget, display, recorder/update, login, Questline, and Stash fixes in the package release. The website changelog was shortened at the user’s request; that editorial change does not remove fixes from the release.

## Package inputs

| Package | Published version | Inclusion check |
| --- | --- | --- |
| spectrum-desktop | 1.1.41-2 | Include the final shell, scripts, shared monitor, Web Apps modules and desktop entry, `python-pyqt6-webengine` dependency, service unit, and regression checks. |
| spectrum-igor | 0.3.7-1 | Pirate Igor is the free default for November 23–29. The new allowlisted runtime archive includes the prior runtime patches; see `igor-week.md` and the Igor-only release report. |
| spectrum-sddm | 1.0.2-1 | Include the lockout-status cache and its tests, together with prior login feedback changes. |
| spectrum-hyprland | 1.0.7-1 | Include the updated `configs/hyprland/keybindings.lua` so installed systems receive Super + Shift + Z and Super + Ctrl + W. |

All three pending packages were built with Arch devtools in clean chroots, with checks enabled. Desktop uses immutable source revision `ef3e11bd85c898c5`; Hyprland and SDDM use `0db8129a2ce95c5f`. Both source archives and the pinned Questline sync-history archive are published and verified over HTTPS. The signed snapshot retains the other eight package payloads unchanged.

Local installation verified 312 runtime files, the Questline and Stash binaries, active shell/resource-monitor/Questline/login-lockout services, and an error-free Hyprland configuration. Twenty previously unowned files from manual deployments were backed up before the package manager took ownership of their exact paths. Follow `repo/README.md` for future releases. No ISO build was performed.

## Website notes

Checkout: `/home/gibranlp/gibranlp-spectrum/spectrum-site`.
The November 22 entry has 20 sections in English and Spanish, including Pirate Igor, Questline widget settings and the latest torrent handoffs. Web Apps copy describes the shipped standalone browser behavior and its fresh-sign-in migration. Older releases remain intact. Pirate is featured as Week #04 using the November 23 build date; Star Trooper, Detective and Winter remain selectable in Past Igors.

The site is published at `https://spectrum.gibranlp.dev`. Local browser checks verified both languages, Pirate artwork, archive selection and no JavaScript errors. Publication verified the generated pages, CSS, JavaScript and Pirate asset over HTTPS while preserving repository snapshots, ISO metadata and the existing ISO download.

The performance entry intentionally avoids promising a fixed percentage: the measured final session included video playback and differs from a controlled idle workload.

## Verification completed

The final Desktop package log reports 889 Python test executions and 808 passes from qmltestrunner, plus the Quickshell integration suites; one expected Python test was skipped. All required package checks passed. Earlier stale capture/shortcut expectations and the Bar Extras test's need for Quickshell's built-in tray module were corrected before the successful build. Spanish and Brazilian Portuguese source translations are complete. Detailed build, signature, payload and deployment evidence is retained under `artifacts/package-release-20261122`.
