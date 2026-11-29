SpectrumOS idle resource review — 19 November 2026

The strongest opportunity is to reduce repeated background helper execution and hidden UI work while preserving the existing animations, refresh rates, widgets, notifications, and integrations. The shell service consumed substantially more CPU than the Quickshell process itself. Its memory is a worthwhile second target, especially the lifetime of hidden views and objects retained across configuration reloads.

This is a review and measurement report. Production source, settings, services, and display behavior were left unchanged. The only repository additions/updates for this task are review artifacts and project memory.

**Evidence and scope.** The accompanying [measurement summary](idle-resource-review-20261119.json) records the samples and methods. Collection helpers are retained under `artifacts/idle-resource-review-20261119/`; their output location is `/tmp/spectrum-idle-review`. The review covered the running user/system services, 123 shell QML components, the 134-entry backend directory by subsystem, session startup, compositor configuration, installed Igor runtime, resource monitoring, gaming, UKVM, media, notifications, synchronization, widget lifecycle, and screen-idle behavior. This does not constitute a line-by-line correctness review of every backend or external application's source. All 123 shell QML files and nine selected backend files compared with their installed versions matched: 132/132.

**Measurement conditions.** Sampling started at 14:36:44 UTC / 09:36:44 Cancun time. There were 181 observations spanning 179.91 seconds, divided into three approximately 60-second windows. CPU and cgroup counters were sampled every second; proportional memory every 30 seconds. Further observations included a 30-second DRM/thread sample, a 30-second shell-child sample, a separate 20-second CPU profile, and repeated read-only backend timings.

The PC exposed 12 logical CPUs and approximately 15.49 GiB RAM, running Linux Zen 7.3.4, Hyprland 0.57.2, Quickshell 0.3.2, spectrum-desktop 1.1.39, and spectrum-igor 0.3.5. Displays were 3840×2160 at approximately 60 Hz and 1920×1080 at 60 Hz, scale 1. The primary display used Standard/Islands at the left; the secondary used Minimal. Animations and Igor were enabled. Gaming, Focus, break reminders, and the screensaver were inactive; no notification popup was queued at the inventory snapshot.

Existing applications exited during collection. Browsers and messaging applications were present initially. The terminal and Codex remained active for this audit. Therefore these are measurements of an existing, settling desktop session, rather than a controlled clean-login idle benchmark. No applications were closed by the audit. The collector itself averaged 4.91% of one core, approximately 0.41% of machine CPU capacity; this cost is outside the SpectrumOS service cgroups.

**How to read the figures.** In the component tables, 100% CPU means one logical CPU fully occupied. Divide by 12 to compare with total-machine capacity. Process CPU uses counter differences over the sampling interval, not the lifetime `%CPU` shown by an initial `ps` snapshot. Cgroup CPU includes short-lived descendants, which per-process snapshots can miss.

Cgroup RAM is the kernel's service charge, including charged file cache and descendants. PSS apportions shared process mappings, whereas RSS counts every resident mapping in that process. These metrics answer different questions and should not be added together. GPU VRAM is separate from system RAM. The relevant counter definitions are documented in the [Linux proc documentation](https://docs.kernel.org/filesystems/proc.html) and [DRM usage-statistics specification](https://docs.kernel.org/gpu/drm-usage-stats.html).

**Observed whole-machine usage.**

| Window | Total-machine CPU | RAM used: total minus available | RAM available | Swap used |
| --- | ---: | ---: | ---: | ---: |
| First minute, applications still active/exiting | 7.42% | 6.04 GiB | 9.45 GiB | 0 MiB |
| Second minute, workload settling | 4.24% | 2.79 GiB | 12.70 GiB | 0 MiB |
| Third minute, settled session with audit running | 3.03% | 2.78 GiB | 12.70 GiB | 0 MiB |

RAM values are end-of-window readings; CPU values cover each entire window. The original pre-sample snapshot was approximately 5.5 GiB used. The large subsequent reduction came with application exits, not an OS optimization. A clean-login minimum has not been measured.

**SpectrumOS service overhead.**

| Service | Average CPU, one-core scale | Median cgroup RAM | Assessment |
| --- | ---: | ---: | --- |
| SpectrumShell and its helpers | 15.163% | 461.87 MiB | Main CPU and shell-memory target |
| Questline background sync | 0.573% | 62.70 MiB | Secondary; preserve synchronization semantics |
| Workspace assignment watcher | 0.095% | 7.41 MiB | Already inexpensive |
| HotKey service | 0.022% | 8.14 MiB | Already inexpensive |
| Questline desktop reminders | 0.006% | 25.68 MiB | Already inexpensive |
| Resource warning monitor | 0.005% | 9.27 MiB | Already inexpensive |
| These six services combined | 15.865% | 575.07 MiB | About 1.32% total-machine CPU |

The shell service alone used 16.98%, 14.44%, and 14.07% of one core in the three windows. Its cgroup RAM ranged from 459.25 to 489.79 MiB. The wider service lifetime peak reported by systemd was approximately 909 MiB; that historical peak is not an idle baseline or evidence of a leak.

Quickshell itself averaged 4.04% of one core, 468.36 MiB RSS, and 379.39 MiB PSS. The service-versus-process difference was approximately 11.13 percentage points of one core, attributable to other processes charged to the service, including transient helpers. Hyprland averaged 3.31% of one core and 161.67 MiB PSS. The automatic-gaming controller's direct CPU averaged 0.65% of one core; its children incur additional service CPU.

**Graphics and smoothness.** The GPU-wide busy counter ranged from 10% to 17%, median 13%, during the mixed session. A separate 30-second sample of readable DRM clients showed graphics-engine activity of approximately 6.38% for Ghostty, 3.03% for Hyprland, and 0.24% for Quickshell. These engine figures cover a different interval and a subset of clients; they are not additive components of the GPU-wide busy percentage. Active terminal rendering is material to the apparent desktop-idle GPU load.

Quickshell had a render thread with approximately 65 context switches per second. This indicates recurring work worth investigating, but is not a measurement of presented FPS or proof of unnecessary rendering. Visible Igor motion and other legitimate activity must be distinguished from hidden animations. GPU-wide VRAM fell from a maximum of approximately 2.47 GiB to approximately 1.06 GiB as applications exited. No wattage, frame-time distribution, display-off baseline, or active-screensaver GPU baseline was measured.

**Helper profiling.** A separate `perf` capture collected 506 hardware-cycle samples over 20 seconds with zero lost samples. Grouping by process/thread name attributed 90.89% of sampled cycles to `python3`. The detailed sample contained interpreter import, compilation, garbage-collection, and teardown work. This strongly supports reducing helper churn, but does not identify a particular Python script with that percentage. It also does not mean Python consumed 90.89% of machine CPU: this is a relative cycle distribution within a short, separate profile.

Read-only command microbenchmarks, including child CPU, were:

| Command | Repetitions | Mean CPU time | Mean elapsed time |
| --- | ---: | ---: | ---: |
| `ukvm status --json` | 10 | 6.24 ms | 15.46 ms |
| `performance-mode --json` | 3 | 33.47 ms | 63.60 ms |
| `system-adapter --telemetry-json` | 3 | 36.81 ms | 63.63 ms |
| `system-adapter --json` | 3 | 109.52 ms | 113.71 ms |

These are warm, standalone command timings. Multiplying them by source polling rates gives a rough floor for those specific calls, not the complete cost of launching them from the live shell. In particular, UKVM's standalone CPU cost at once per second is approximately 0.62% of one core; it cannot explain the whole 11.13-point helper difference.

The 30-second child observation also confirmed recurring helper launches and systemctl/Hyprland queries. Sampling short-lived processes gives incomplete launch counts and incomplete per-helper CPU attribution; those counts are not treated as exact rates.

**Prioritized improvements.**

| Priority | Change | Evidence | Functional and smoothness requirements |
| --- | --- | --- | --- |
| First | Consolidate background state collection and stop broad unchanged refreshes | Shell service CPU materially exceeds its UI process; Python dominates the separate cycle profile | Immediate signal-driven updates, initial snapshot, reconnection, and bounded fallback; no reduction in animation rate |
| First | Fix lifetime/ownership of persistent helpers across reloads | Two `nmcli monitor` children of the same Quickshell PID were observed | Exactly one effective network subscription; reloads retain notification ownership and active session behavior |
| First | Gate hidden outfit animation and settle spring calculations | Installed Igor outfit layer animations run based on motion type without an explicit visibility/activity condition | Pause hidden work while retaining animation phase; visible motion, music reactions, previews, and transitions remain smooth |
| Next | Optimize automatic gaming detection and idle reconciliation | Every-second process-environment scan and every-five-second reconciliation in source | Preserve Steam/Proton and launcher detection, manual off overrides, restoration, and error recovery |
| Next | Separate persistent widget state from retained visual trees | CachedContent retains opened instances; panels exist per monitor | Preserve drafts, selections, queued actions, and fast reopening; release inactive visuals selectively |
| Later | Reduce low-value idle file/clock refreshes | Focus file reread every second while idle; other periodic refreshes duplicate watches | Keep active timers accurate and preserve external state changes |
| Later | Inspect Questline sync's idle wakeups | About 0.57% of one core | Preserve encryption, conflict handling, retries, and sync freshness |

Specific implementation detail follows so these recommendations are reviewable.

1. **Shared state and subprocess churn.** `configs/spectrum-shell/UkvmControlState.qml` starts UKVM status every second regardless of whether remote control is active. Prefer a persistent status subscription supported by the daemon, or add one if its current interface lacks it. Retain an expiry heartbeat and reconnect handling: the remote-control indicator must never become stale. A slower polling interval alone changes detection latency and should not be the main fix.

   `configs/spectrum-shell/shell.qml` has a global 60-second refresh that launches nine backends, although several corresponding files are already watched. Split stable settings from live telemetry. Keyboard layout, workspace icons, recorder state, and saved preferences can update on changes; active panels can request fresh detail when opened. Use an occasional recovery sweep for missed events. Preserve immediate event delivery and recovery after a daemon or file is replaced.

   Prefer extending existing long-running/shared sources rather than introducing a separate daemon for every widget. The existing PipeWire and MPRIS integrations demonstrate the right pattern. Qt recommends asynchronous, event-driven work and profiling binding activity to protect frame responsiveness in its [Qt Quick performance guidance](https://doc.qt.io/qt-6/qtquick-performance.html).

2. **Reload lifetime.** Two live `nmcli monitor` processes belonged to Quickshell, started at 09:21:40 and 09:27:43. Source declares one network-monitor Process. Retention across reload generations is a hypothesis requiring a controlled reproduction; duplicate listeners themselves are observed. The older listener was not terminated during this review. Test repeated reloads and verify stable helper count, tracked-notification ownership, timer count, thread count, and memory after settling. Avoid treating all warm caches as leaks.

3. **Igor animation gating.** Installed `Spectrum/Igor/IgorOutfitLayer.qml` starts infinite `cycle` and `clock` animations from outfit motion type. Add effective visibility/activity gating, including hidden preview and offscreen-monitor cases. Use pause/resume when animation phase is part of the visual behavior. Installed `IgorIllustration.qml` also advances outfit springs on each frame while visible with an outfit; stop integration after the spring settles and restart it when a target changes. Verify all supported outfits before rollout. This code belongs to the separately packaged Igor runtime, so it needs its own source/package change rather than an ad hoc shell-only patch.

   The review has not established how much of the observed render-thread activity comes from these paths. This is a strong source-level candidate with an outstanding attribution step, rather than a measured percentage saving.

4. **Gaming controller.** `scripts/spectrum-gaming-session` scans user processes and reads environments every second to detect Steam IDs. It also invokes `performance-mode --game-reconcile` every five seconds. Cache library initialization and stable process identity data, use available GameMode/launcher events where possible, and narrow repeated environment reads. Preserve correctness across exec, PID reuse, Steam launchers, Proton descendants, and Battle.net; blindly caching a negative result by PID is insufficient.

   In `scripts/performance-mode`, reconciliation reads the backend and writes the game-request/count state even when requests are unchanged. Add a verified no-op path while retaining stale-state repair and ownership transitions. Avoid reducing reconciliation reliability merely by extending its interval. The current controller already publishes status only when changed, and the power-status helper already has a 30-second cache and a fast TuneD profile-file path; retain those optimizations.

5. **Idle Focus and preferences.** `shell.qml` rereads the Focus state file once per second even in the idle phase, despite a file watcher. Use the watcher plus a slower idle recovery check, and retain active countdown updates. Check atomic file replacement, start from another process, cancellation, completion, and suspend/resume. Igor wardrobe state similarly has watches plus a 60-second helper refresh; distinguish changes that require a refresh from unchanged state while keeping date-based outfit selection correct.

6. **RAM without draft loss.** `CachedContent.qml` intentionally retains instances after first use. This supports draft preservation and responsive reopening. Move durable models and drafts outside visual loaders before selectively releasing expensive hidden views, catalog delegates, images, previews, and effect buffers. Start with heavy, infrequently reopened views; preserve lightweight frequently used controls. Consider one shared model with per-monitor presentation rather than duplicate complete UI/model trees. Measure cold-open and reopen latency, not just RAM after unloading.

7. **Other services.** Resource warnings and the workspace watcher are already small. HotKey sleeps in bounded socket waits when inactive; its approximately 0.022%-of-one-core result makes a rewrite low priority. The login-lockout status helper polls once per second and was approximately 0.15% of one core and approximately 21 MiB charged RAM; event-driven updates could help later, with security behavior and greeter availability preserved. Questline reminder delivery is also already cheap. Sync is a separate native process, so its optimization requires inspection/profiling of that implementation, beyond the thin SpectrumOS wrapper.

8. **Graphics, screen-off, and apparent CPU figures.** Keep compositor refresh rates, blur appearance, widget transitions, and active animation quality. Reduce invalidations and work on hidden, locked, or powered-off surfaces. Explicitly validate the animated screensaver and DPMS states separately; a running animated screensaver is a different workload from a static desktop. `system-adapter` currently derives its displayed `load` percentage from load average divided by CPU count, rather than a CPU-utilization delta. A future shared telemetry collector should distinguish those metrics so the UI agrees with measured utilization.

**Additional system services and optional policy changes.** The running desktop also includes services beyond the six SpectrumOS user units. Snapshot charges included Proton VPN approximately 359 MiB, Docker approximately 128 MiB, containerd approximately 84 MiB, Tailscale approximately 70 MiB, TuneD plus tuned-ppd approximately 51 MiB, and Transmission approximately 7 MiB. These are service charges from a later snapshot, not PSS or an application-free OS minimum. Several had nearly zero observed direct process CPU.

Those services support real features. Automatically disabling VPN, container availability, network discovery, printing, Bluetooth, synchronization, or seeding would require behavioral tradeoffs. Socket activation or explicit on-demand startup may suit some installations, but container autostart, VPN reconnection, remote discovery, and background downloads must be checked first. This is separate from the no-regression optimization plan. Existing installer support already socket-activates CUPS; the active discovery services should not be described as an accidental printing daemon bug.

Wallpaper restoration and hardware-color synchronization are largely startup/action work. Package builds, the installer, site tooling, and update installation consume resources when invoked rather than forming the measured idle shell baseline. File search, service panels, app-store jobs, brightness/mouse refreshes, recorder polling, media-progress work, notifications, and many widget timers already have activity/visibility gates. Improve specific gaps instead of globally throttling all timers.

**Validation and acceptance plan.** Establish a reproducible cold-login baseline and a warmed session after opening/closing every widget, with the same displays, theme, and background applications. Repeat three-minute windows after a settling period. Compare per-service CPU, PSS, cgroup RAM, helper launches, file writes, and GPU engine activity. Repeat after multiple reloads to distinguish caches from growing retained generations.

Exercise active music and artwork, Igor visits and previews, remote-control activation, notifications, both bar orientations/styles, all four profiles, Focus, enforced breaks, games starting/stopping, network changes, sleep/wake, screensaver, lock, and display-off/resume. Capture frame-time distributions and opening latency. At 60 Hz, the frame budget is approximately 16.7 ms; preserve the current visible behavior and compare missed-frame rates rather than relying on average FPS alone.

A useful first engineering milestone is a substantial reduction in shell-service CPU and helper launches with unchanged visible behavior, followed by measured reductions in retained-view RAM. Savings are not established until these A/B checks run. The present report does not claim a fixed RAM reduction, a wattage improvement, a clean-boot minimum, or a completed optimization.

The next implementation pass should begin with helper/lifecycle tracing and a single targeted change, followed by the same measurements, then hidden-animation gating and view retention. This order addresses the measured cost while keeping regressions attributable.
