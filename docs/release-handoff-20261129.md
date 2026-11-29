# November 29, 2026 updates

Published to Stable and installed on the development PC on November 28 at the
owner's request. The bilingual website at https://spectrum.gibranlp.dev now carries
the November 29 changelog. Package and source downloads were verified over HTTPS.

| Package | Published version |
| --- | --- |
| spectrum-desktop | 1.1.62-1 |
| spectrum-hyprland | 1.0.12-1 |
| spectrum-theme | 1.0.2-1 |
| spectrum-magnet | 0.1.1-1 |

The other seven signed packages retain their previous payloads. Igor remains
0.3.7-1. The desktop's post-transaction migration selects Original Igor once per
existing user and preserves subsequent outfit choices. Igor runtime code and
artwork are unchanged. The website's Igor sections and existing assets were
verified byte-for-byte unchanged.

Desktop includes the wardrobe compatibility fix, authoritative external GameMode
registrations for Battle.net and other launchers, and the prepared November 29
shell and widget updates. The bundled applications are Questline 2.0.4 and
Stash 1.0.2. The website lists 17 November 29 changes in each language.

## Verification

The final Desktop clean-chroot build passed 940 Python test executions and 817
qmltestrunner tests, plus its Quickshell integration checks. The focused desktop
migration, gaming, power and monitor group passed 68 tests. All four updated
packages retain verified clean-build evidence; payload verification matched 280
reviewed runtime files. Production package, database and snapshot signatures were
verified across the complete 11-package candidate.

Local deployment backed up 26 previously unowned files before adopting them into
the package. All 325 checked installed runtime files match the package payloads,
and the bundled Questline and Stash binaries match. Shell, resource monitoring,
Questline services, clipboard and Night Color are active. Hyprland reports no
configuration errors. The recent shell journal contains no warning entries.
Original Igor is selected; live Battle.net detection holds Gaming and Performance.

The website passed English and Spanish browser checks at 1440- and 390-pixel
widths with 17 entries, working release tabs, no horizontal overflow, no JavaScript
errors and no failed asset requests. Publication preserves repository snapshots,
ISO metadata and the download counter backend.

## Immutable sources

- Desktop: `spectrumos-source-1.0.0-9756c317d7704515.tar.zst`, SHA-256
  `d863d09783cbedaceff7ca0ad9671298a1bf8f6b9bf2fa63271f04d842a92671`.
- Theme, Hyprland and Magnet: `spectrumos-source-1.0.0-5f849fc5f0cf9d46.tar.zst`, SHA-256
  `f69f74adb233bb4519a6b5dffd600062bae7a687412c05b959947e46fa40a106`.
- Questline: `questline-2.0.4-spectrum-release-be61dc84263877a5.tar.zst`, SHA-256
  `be61dc84263877a5594cc1ca7067386b58b00d27ecb76504d023413e52ede728`.

All three archives are published under `/sources/`. Stable snapshot creation time
is `2026-11-28T21:32:35+00:00`. The production signing subkey is
`0F4B4D2D8AE036D1972B89192F4F88BAFD59BA24`.

## Upstream dependency observation

Official Arch metadata still lists Quickshell 0.3.2-1, built against Qt 6.12.0,
while the clean chroot supplies Qt 6.12.1. Its existing version warning remains;
all final chroot checks passed with that combination. The local PC uses matching
Qt 6.12.0 and its installed shell was verified. No third-party package was
replaced or republished under Spectrum's signing identity.

Evidence is in `artifacts/package-release-20261129/` and the earlier preparation
directory. Versioned publication reports are `docs/package-release-20261129.json`
and `docs/site-release-20261129.json`. No ISO build was performed.
