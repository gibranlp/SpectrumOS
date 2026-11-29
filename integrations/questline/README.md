# Questline focus integration

The widget uses Questline's original `OpenTasks.mp3`, `NotificationSwarm.mp3`,
`water-alert.mp3`, and `focus-task-complete.ogg` effects, copied from `Questline-cli/assets/sounds`
under the included Questline MIT license. `questline-sound` reads the active
profile's sound-effects toggle and volume without modifying the database and
uses the native 20% maximum gain. Opening the widget and changing tabs play
OpenTasks; successful quest, sidequest and step completion plays the completion
effect; new Swarm notifications play NotificationSwarm, and hydration reminders
play water-alert. Hydration progress updates stay silent. Per-effect runtime locks
prevent overlapping copies. Playback uses the existing FFmpeg dependency.

`spectrum-focus.rs` is a companion executable built against Questline 2.0.0's
library. It uses Questline's `App::start_focus_session` and
`App::tick_focus_session`, including XP, session history, achievements, class
passives, and soundscape bonuses. It does not complete the selected task.

The included Linux x86_64 executable is installed as
`/usr/lib/spectrumos/questline-focus`. The Python `scripts/spectrum-focus`
controller keeps session state under `$XDG_STATE_HOME/spectrumos/focus`, prevents
overlapping sessions, and keeps sessions running when the shell is reloaded.
Pause stops the timer and soundscape; reset stops the session without rewards.
Interrupted sessions report an error and do not replay completion rewards.

Build the companion from an existing Questline 2.0.0 source checkout:

```sh
scripts/build-questline-focus /path/to/Questline-cli
```

The build uses a temporary copy of the checkout. It requires the Questline Cargo
dependencies in the local Cargo cache, and runs the companion's isolated reward
test before replacing the included executable. The original checkout stays
unchanged. Questline's MIT license is included alongside the executable.


## Widget settings

Open **Questline → Settings** to configure the Oath weekdays, streak start/end
hours, quest visibility horizon, and Hydration reminders (enabled state, glasses
per day, interval, active hours, and pause during focus). Use **Save settings** to
apply the form or **Reset changes** to reload the current profile's values.
Unsaved changes remain while switching widget tabs. At least one Oath weekday
must be selected; hours use the 24-hour clock and equal hours mean all day.

The adapter reads the existing Questline settings. The settings action validates
all values, checks the profile identity and original form values, and writes the
settings plus Questline's sync log and entity versions in one SQLite transaction.
It refuses a stale form after another client changes settings. The notification
service reloads Hydration configuration live; no separate widget configuration
or Questline binary rebuild is required.


## Treasury widget fields

The Spectrum widget requires Questline's `shell-action capabilities` response to
advertise `treasury_fields=true` before complete Treasury drafts may be saved.
`treasury-shell.patch` records the local CLI interface extension against the
previous Chronicles-enabled shell interface. The matching source is maintained
in the owner's Questline checkout; rebuild that CLI for future Desktop package
binary/source archives before publishing this widget change. The pinned SpectrumOS source bundle already includes these fields.

The adapter exposes the campaign's categories, every account including zero
balances, and all editable entry metadata. Uninitialized campaigns receive
read-only virtual choices from the CLI's canonical default templates and stable
IDs; normal TreasuryService creation seeds them on the first actual save.
Deleted accounts in initialized campaigns are never recreated by this display.
All ledger writes go through Questline's TreasuryService validation/history/sync,
with profile checks and stable autosave IDs. Currency follows the campaign.

The scrollable entry form supports Income, Expense, Transfer and Adjustment;
source account, type-specific category, transfer destination, related task,
entry/due/payment dates, vendor/source, description, notes, recurrence/custom
schedule and attachment reference. Attachments are stored as references, not
uploaded. Account/category selectors are campaign-scoped; stale choices,
same-account transfers and invalid dates remain unsaved drafts. Old clients get
an update message instead of silently ignoring the new fields. Edits preserve
omitted metadata and retain existing timestamps when the calendar date is unchanged.


## User accounts and savings

New entries in the CLI and widget offer only user-created accounts; original
built-in account links remain editable on historical transactions. Savings
accounts store Available/Invested status and a percentage with Monthly/Annual
period. Estimates are informational and never create transactions. The widget
has an explicit Savings settings editor; the CLI extends its account editor.
Available excludes all savings; Saved includes its invested and liquid subsets.

`savings-accounts.patch` applies after `treasury-shell.patch` and covers the
canonical model, schema-v5 migration, service totals/validation, terminal UI,
shell actions and encrypted sync. The owner's Questline checkout contains the
same changes. The pinned SpectrumOS source bundle includes these changes; upstream
release numbers alone do not identify the additional native patches. See the checkout's
`docs/treasury-savings.md` for formulas and compatibility details.


## Task fields and terminal refresh

`task-fields-refresh.patch` extends the shell API with validated task recurrence (None, Daily, Weekly, Monthly, Yearly), preserving recurrence when an update omits it. The capability response advertises `task_recurrence` and `task_live_refresh`. Priority uses Questline's existing Low/Medium/High field; steps keep priority without a recurrence field. The widget preserves both selections in autosaved/restored drafts and reads task recurrence from the same canonical database.

The terminal loop checks SQLite `PRAGMA data_version` once per second on its existing connection and reloads data caches after another connection commits. Widget completion already uses the native completion/reward API; this refresh makes its result visible in an open terminal without restarting it for every action. Open editor buffers are retained. An existing terminal process must be reopened once after installing the updated executable.

The local CLI was built offline with no tests from the source matching the previously installed binary plus this patch, avoiding unrelated checkout changes. Matching binary/source bundle metadata is recorded in `artifacts/questline-task-fields-20261024/cli-source-bundle.json`; the archive is staged in `packages/spectrum-desktop` and `repo/sources` for the next explicitly requested package publication. The subsequent pinned hydration bundle already includes these task-field and refresh changes. The owner's checkout contains the same two-file API/refresh changes; web app work remains paused.

## Hydration settings refresh

`hydration-settings.patch` fixes pending desktop reminders against the task-fields source bundle. The background notifier checks the current interval, active hours, focus-pause setting, enabled state, external-notification toggle, and daily goal before restoring or refreshing a reminder. Schedule changes withdraw the old reminder, invalidate its drink token, and rearm using the configured interval. SpectrumShell silently consumes the internal `hydration-clear` event. Legacy pending reminders are withdrawn once during migration.

The matching binary and source bundle is pinned by the desktop package recipe. It is built from the previously packaged Questline source plus these two notification modules; unrelated changes in the Questline checkout and web application are excluded. Publish this bundle with the next requested desktop package release.

## Post-release native sync history build

The native source audit found that the packaged hydration build already includes
Treasury fields, Savings accounts, recurring task fields, live task refresh, and
the hydration settings fixes. It still reports upstream version 2.0.3; the
version string alone cannot identify these SpectrumOS patches.

`sync-history.patch` adds the remaining native changes from the owner’s CLI
checkout: deferred history for a deleted ritual is quarantined once instead of
retrying forever, and terminal sync warnings direct the user to Sync details.
The build starts from the checksum-verified hydration source bundle and updates
only `src/app/mod.rs` and `src/services/sync_engine.rs`. Paused web-app work is
excluded. The recipe now pins the updated bundle. `bundle.json` records the source modules,
binary hash, archive hash, and feature contract, and is installed as
`/usr/share/doc/spectrum-desktop/questline-bundle.json` for future audits. The
next authorized desktop package publication must upload the staged archive.

## November 29 package candidate

The candidate bundle now contains the released Questline 2.0.4 Linux executable
and native Rust source from tag commit `db13cd852140c10a718b79f49a3794ec4a6d9d62`.
The executable checksum matches the November 26 release verification. The bundle
retains the audited feature contract and adds the released Stash integration.
`bundle.json` records the archive and binary checksums and source commit. The
archive is staged locally; upload it with the Sunday release before publication.
The Desktop candidate also pins Stash 1.0.2, preventing a package update from
replacing the newer standalone release with Stash 1.0.0.
