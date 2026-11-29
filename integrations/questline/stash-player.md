# Stash music inside Questline

On Linux, both `cargo run` and the SpectrumOS launcher show Stash in tab `[5]`,
including when Stash is not installed. `SPECTRUM_STASH_PLAYER=0` explicitly selects
the standalone Questline music view.

When Stash is missing, the tab shows a clickable download action. Enter or `d`
opens the official GitHub latest-release asset for the platform; `g` opens the
release page. Unsupported binary architectures use the release page instead.
No installation script runs automatically. Executable discovery respects
`STASH_BINARY`, then checks `PATH` and standard Unix installation locations.
The library reconnects automatically after installation, with `r` available for
an immediate retry. Missing installations do not start background retry workers.

The verified upstream release currently is v1.0.0, published November 18, 2026.
It predates the local shared-engine work. New distributions need an updated
Stash release carrying that interface; adding a link does not publish a release.

The tab now browses Stash's configured music library directly. Up/Down selects a
track, Enter plays it, `/` searches, `f` adds a music folder, and `r` rescans.
In the folder field, Tab completes directory paths and displays ambiguous matches;
Tab/Shift+Tab or Up/Down cycles them, Enter adds the chosen folder, and Escape
cancels. Empty input starts in the home directory; spaces and Unicode are supported.
Space or `p` toggles playback, `b`/`n` selects the previous/next track, `s` pauses,
and `+`/`-` adjusts volume. Mouse selection, double-click playback, and scrolling
are supported. Focus sounds remain in Questline's Focus sessions.

The first library request starts `stash --service` if no engine is running.
This engine uses Stash's own configuration, library, audio implementation,
playback queue, and MPRIS controls without opening a terminal. Playback continues
when switching Questline tabs or closing the frontend. An existing Stash desktop
player serves the same library requests. One session lock prevents duplicate
audio engines, and a private user runtime socket exposes bounded JSON requests.
Questline playback requests must identify a track in the engine's current library
view. The full Stash browser can additionally play existing audio files outside
that library through its native audio interface.

Opening Stash separately focuses its existing window or starts `stash --client`
to attach the full native Stash interface to the background engine. Direct
terminal launches also attach the full interface when an engine is already
running. The browser, player, radio, podcasts, library, and healer retain their
normal interface; audio commands, queue, playback metadata, lyrics, and visualizer
state are shared with the engine. Attached interfaces do not create another audio
device or MPRIS player, Discord presence, or duplicate listening statistics.
Closing an attached interface leaves the shared player running. Track metadata and media controls never fall
back to another MPRIS player. Play and Pause requests are idempotent.

Stash checks the running engine before initializing the terminal. If an older
windowless service lacks the native interface and is stopped, Stash verifies its
owner and command, replaces it with the current binary, and restores its volume.
An active old service is left running and produces an actionable recovery
message. A compatible running engine is reused without restarting it. Check the
live runtime socket when deploying updates; a sandbox process listing may not
include the host desktop's processes.

Sources live in `~/Questline-cli` and `~/stash`. Each integration directory has
`stash-player.patch` for the initial shared controls and `stash-library.patch`
for the embedded library/background engine. Stash also has
`full-shared-ui.patch` to restore the full frontend for direct and launcher starts,
then `service-compatibility.patch` for safe legacy-service recovery.
Apply those Stash patches in order; for Questline, apply its player and library
patches followed by `stash-folder-completion.patch` and `stash-download.patch`. Review against current
sources when preparing new bundles. The matching source
manifests record before/after hashes. Published bundle metadata still describes
the published binaries; local installation does not publish new packages.

Validation covers library rendering and input, track selection and stale-page
protection, standalone Focus behavior, launcher reuse, and a private-session
end-to-end test using temporary silent WAV files. Build Questline's
`stash_integration` test executable and Stash, then run:

```sh
dbus-run-session -- python3 tests/check_stash_library.py \
  --stash /path/to/stash/target/release/stash \
  --questline-test /path/to/Questline-cli/target/debug/deps/stash_integration-HASH
```

That test starts the engine through Questline's client, plays and pauses a track,
checks filtering and invalid requests, and attaches/closes a standalone frontend
while verifying that the same engine remains alive. It isolates all music,
configuration, state, runtime files, and media-bus traffic from the user's data.
