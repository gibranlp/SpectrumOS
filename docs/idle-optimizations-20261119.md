# Idle resource optimizations — 19 November 2026

The requested optimizations are implemented and deployed on this PC. Docker is excluded because it is an optional local installation. No daemon was disabled, and no ISO was built.

## Changes

- The existing resource monitor now owns one NetworkManager subscription, watched UKVM and Focus state, shared CPU telemetry, and the gaming controller. Shell reloads reuse that owner rather than spawning another network monitor. UKVM no longer starts a status command every second.
- Gaming detection retains its one-second response. Positive Steam candidates and the GameMode library are cached; unchanged power requests avoid repeated backend commands. State validation still repairs missing or corrupt requests.
- Focus updates every second while active. File watches detect external changes immediately, with a 30-second idle recovery check. Infrequent status helpers use longer recovery intervals while their normal event and user-action refresh paths remain available.
- Hidden Igor outfit animations pause. Spring animation stops after settling, and wardrobe refresh uses date checks and a five-minute recovery interval. Visible animation behavior is retained.
- Control Center settings, wallpaper gallery, and break reminder controls release their loaded content after 60 seconds closed. Editors and other views containing drafts remain retained.
- Notification connections follow their delegate lifetime. Native notification replacement, property updates, expiry, actions, gaming visibility, and Do Not Disturb remain covered by the existing integration suite.
- Inactive HotKey waits use two seconds instead of 200 milliseconds; incoming socket commands still wake immediately. The login lockout status provider caches unchanged policy and user data while continuing its lockout checks.
- The system widget uses measured CPU utilization from the shared monitor when fresh, with a labeled load-based fallback.

The installer and desktop, Igor, and SDDM package recipes include these changes. Nineteen installed runtime files were compared byte for byte against the final source. Package archives were not built or published.

## Measurements

The sampler reads systemd CPU accounting for six Spectrum user services, including helper processes and the shared resource monitor. Percentages refer to **one CPU core**, not the whole machine.

| Sample | Duration | Combined CPU | Shell cgroup memory at end |
| --- | ---: | ---: | ---: |
| Before deployment | 60 seconds | 14.738% | 502.59 MiB |
| First optimization iteration | 180 seconds | 9.4408% | 342.99 MiB |
| Final deployed implementation | 120 seconds | 12.5493% | 358.74 MiB |

The final sample used 14.85% less combined CPU than the before sample. Video playback was active during the final sample, so this is an observed session comparison, not a controlled idle benchmark. The first iteration measured 35.94% lower CPU but predates the final shared gaming controller and must not be presented as the final result. The final shared monitor accounts for 0.9409% of one core; its work is included in the combined total rather than hidden by moving it out of the shell cgroup.

Memory is lower after restarting the services, but cache age and lazy loading affect the comparison. This does not establish a lasting memory reduction of the same magnitude. No power, GPU, or frame-time measurement was made, so smoothness and battery gains are not quantified. A fully settled, media-inactive before/after comparison remains necessary for a precise idle savings claim.

A final 30-second helper sample also overlapped update checks. It identifies remaining periodic work but should not be treated as a clean idle measurement. Questline synchronization cadence and optional daemon policies were left unchanged to preserve behavior.

Machine-readable samples are in [idle-optimizations-20261119.json](idle-optimizations-20261119.json). Raw sample and test artifacts are retained locally under `artifacts/idle-optimizations-20261119/`. The original audit remains in [idle-resource-review-20261119.md](idle-resource-review-20261119.md).

## Verification

- Python regression group: 114 passed. Additional focused group: 62 passed, overlapping the first group.
- QML/integration checks: notifications 25, workspace 43, corner widgets 42, Focus 6, retained-content behavior 5, remote-control indicator 5, Igor runtime 11, and enforced breaks 8 passed. Watched session-state integration reported two checks and zero failures.
- Spanish and Portuguese translation completeness, Python compilation, shell syntax, patch application, package metadata generation, and whitespace checks passed.
- Three consecutive live shell reloads retained exactly one network subscription owned by the resource monitor.
- Live Game Mode on/off restored animation and power behavior and preserved bar profiles. Both shared-controller locks were held. No saved or active HotKey rules were present during its restart.
- A persistent native notification survived a live reload and a replacement with a short expiry closed successfully. An initial test attempt lacked permission to touch the installed shell file; it was rerun with the appropriate deployment permission.
- Installed Igor reports runtime 0.3.6. Shared telemetry is fresh and the notification IPC endpoint responds.

These checks cover functional behavior and animation lifecycle; they do not replace a frame-time benchmark.
