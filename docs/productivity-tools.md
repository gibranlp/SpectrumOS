# Clipboard history, unified search, and Night Color

## Unified search

Press **Super + D** to open the existing application launcher with unified search.
An empty query lists applications. Type to find applications, open windows,
Favorites, Questline tasks/Scrolls/campaigns, desktop tools, filename matches, and
calculations. The source buttons use the current palette, highlight the selected
source, and wrap onto additional rows when needed. Select a source, then use
Up/Down and Enter or click a result. Escape closes the panel.

In All sources, matching applications stay above windows, files, Favorites, and
other sources, including when slower results arrive. Within each group, name
prefix matches come first.

Applications use their desktop entries and normal UWSM launch path. Window results
focus an existing window. Select a Favorite to show the installed browser icons.
Use Left/Right to select a browser and Enter to open, or click its icon. Up/Down
continues to select results. The current default browser is selected first when
available; choosing another browser for a result does not change your system default.
Clicking the Favorite row itself uses the default browser. Links open through the
existing Favorites helper, preserving its URL validation and use counters; opening
errors are reported in the launcher.
Questline results open the matching item in the native widget; a result from a
different or replaced profile is rejected. Search reads Questline through a
read-only database connection and does not enable cloud synchronization.

Use `= 12 * 3` for calculations, or enter a simple arithmetic expression. Numbat
also supports expressions with units after `=`. Selecting a calculation copies
its result. Search never executes arbitrary shell commands.

File and folder search covers the computer's indexed local filesystems, including
Home, system folders, and mounted drives. No saved folder or separate search widget
is needed. All sources are searched together by default; the themed buttons can
narrow the results. Filename matching starts at two characters, ignores case,
and treats punctuation literally. Results show their parent folder; Enter opens
the containing folder and selects the file in Thunar, or opens a folder directly.

The plocate index refreshes automatically about every five minutes. New files and
newly mounted drives appear after the next refresh; deleted entries are filtered
out immediately. The first index must finish before file results are available.
The index respects directory access permissions. Virtual filesystems, network
shares, caches, Git metadata, snapshots, trash, dependency folders, and container
storage are excluded. This searches names, not document contents. Up to 32 file
and folder results are shown; use a more specific name to narrow the results.
Administrators can refresh immediately with `sudo systemctl start plocate-updatedb.service`.
Packaged policy is `/usr/share/spectrumos/search/updatedb.conf`; the index stays at
`/var/lib/plocate/plocate.db`. The old saved search folder is no longer read.

Activating a folder result opens that folder in Thunar. Activating a file result
opens its containing folder in Thunar and selects the matching file. If selection
through Thunar's D-Bus service is unavailable, the containing folder still opens.
You can then open, edit, copy, or choose an application from Thunar, including for
files without an associated application. Search does not directly launch file contents.

Questline search also
matches task descriptions and Scroll text within its bounded recent-item query.

Results are loaded only while searching. Late responses are discarded when the
query or source changes. Search queries and result lists are not persisted.
Unavailable sources are reported while other sources can continue working.

## Clipboard history

Open **Clipboard history** from More, unified search, its launcher entry, or
**Super + Ctrl + C**. History shows text previews and thumbnails for copied PNG,
JPEG, WebP, GIF and BMP images. SpectrumOS captures appear as **Screenshot**
entries as soon as the image is taken, including when you close the annotation
editor without saving. Saving an edited version also copies that version.
Select **Copy**, then paste in the destination
application. Enter in the search field copies the first matching item. Search
matches text previews, image format names, and the Screenshot label.

Press **Print**, choose **Copy text from area**, and drag over text on the screen.
Recognition runs locally and copies plain text. It appears in Clipboard History
when history is enabled. The capture is temporary and leaves no screenshot
in Pictures. Recognition uses English by default and also checks Spanish or
Portuguese when the desktop language is set to one of those languages.

Choose **Scan QR code** in the same menu and select the full code. The first
decoded text result is ready to paste, and links stay as text. Both capture modes
show a preview of what was copied. Clipboard History keeps the full result when
history is enabled.

- **Pause history** stops saving new entries; existing history remains usable.
- **Pin/Unpin** keeps up to ten items ahead of ordinary entries.
- **Delete** removes one entry. **Clear history** asks before deleting all entries,
  including pins. Neither operation clears the current system clipboard.
- **Keep history after signing out** is optional and off by default. Changing
  persistence asks for confirmation and clears both stores before switching.

Limits are 100 items, 2 MiB per text item, 16 MiB and 50 megapixels per image,
and 64 MiB of stored original payload. Duplicate
content is stored once. Invalid UTF-8, oversized payloads, unsupported formats,
and clipboard events marked sensitive/empty/clear are not stored. Applications
do not always supply sensitive-content hints: pause history before copying
secrets when necessary. Clipboard history is independent of UKVM's opt-in sharing.

The session store is private SQLite data under
`$XDG_RUNTIME_DIR/spectrumos/clipboard/`; it lasts until the login runtime directory
is removed and survives watcher restarts.
Optional persistent data uses
`$XDG_STATE_HOME/spectrumos/clipboard/history.sqlite`. Settings are in
`$XDG_CONFIG_HOME/spectrumos/clipboard.json`. The watcher is
`spectrum-clipboard.service`, with two event-driven wl-paste subscriptions for
text and images. It does not poll clipboard contents. Clearing history is not a
guarantee of erasure from filesystem snapshots or external backups.

## Night Color

Open **Night Color** from More, unified search, its launcher entry, or
**Super + S**. The widget uses the shared compact top-right panel geometry,
Top layer, and motion beneath the bars and frame for every bar position.

Enable Night Color, choose whether to use a daily schedule, adjust the color
temperature from **2500 K to 6500 K**, and select **Apply**. Lower temperatures are
warmer. Start and end use local time in 24-hour `HH:MM` format and must differ.
Schedules can cross midnight. Turn scheduling off to keep warm colors active all
day, or disable Night Color and Apply to restore normal colors.

The initial settings are disabled, scheduled, **20:00–07:00**, and **4500 K**.
Changes apply to all displays with a four-second eased transition, limited to
two temperature updates per second to reduce display-commit stalls. The adapter
owns the daily schedule and retargets changes from the current temperature without
restarting hyprsunset. One Night Color notification appears when a transition
finishes, including returning to normal colors. Hyprsunset owns the actual color transformation. SpectrumOS does
not change hardware brightness or gamma. The color transformation is separate
from screenshot/screen-recording pixels. Do not run another color-transform owner
alongside SpectrumOS Night Color.

Hyprland's `render.ctm_animation` is disabled in the packaged appearance defaults.
Night Color already interpolates temperature, so compositor fades would restart
for every intermediate update and cause unnecessary display work.

Settings and the generated dedicated hyprsunset configuration live under
`$XDG_CONFIG_HOME/spectrumos/night-color/`. The engine receives its own
`engine/` configuration home and reads `engine/hypr/hyprsunset.conf`; personal
Hyprland configuration is preserved. This also avoids the custom-config argument
parser bug in packaged hyprsunset 0.4.0. The service is
`spectrum-night-color.service`; it keeps the engine running with an identity matrix
when disabled so switching off can fade back to normal colors. The isolated engine
configuration has no profiles that could interrupt a transition.
The widget reports missing hyprsunset and an enabled-but-inactive service.

## Combined Dashboard calendar

The Dashboard combines **Evolution appointments** with **Questline task and step
deadlines** in its existing month view and agenda. Open it with
**Super + Shift + H**, then select a day. Appointments show their local start/end
time or **All day**, calendar name, and location when supplied. Tasks keep their
existing urgency colors; appointments use the calendar colors configured in
Evolution. A day can show separate dots for deadlines and appointment calendars.

Select **Calendars** to choose which enabled Evolution calendars appear. The
initial selection follows Evolution; changes here are saved only in SpectrumOS
and do not change Evolution's own calendar selection or account settings. Select
**Open Evolution** to manage calendars and accounts. Evolution Data Server can
supply events while Evolution's window is closed. Connected calendars still depend
on their existing account configuration, authentication, and available cached data.

Select an appointment to open that calendar item in Evolution, including a recurring
occurrence when supplied. Select a task or step to open its existing Questline view.
SpectrumOS does not copy tasks into calendars, change appointments, send invitations,
or provide another sync/reminder engine. Appointment editing and reminders stay in
Evolution; Questline notifications and sync retain their existing behavior.

## Notification and timer sounds

New notifications use `Sounds/notification.wav` as the desktop fallback sound.
The timer widget uses `Sounds/timer.mp3` when its countdown completes. Both assets
are installed into `/usr/share/spectrumos/sounds/` by the desktop package and installer.

Do Not Disturb and gaming mode mute these sounds.
The **Sounds: on/off** button in notification history separately mutes desktop
notification and timer sounds, including Questline notification cues. Its preference
is saved in `~/.config/spectrumos/notification-sounds.ini` and survives shell restarts.
Sounds played independently by applications remain under those applications' controls.

Replacements, progress updates,
and notifications with `suppress-sound`, `sound-file`, or `sound-name` hints do not
trigger the fallback. Telegram, WhatsApp/Whatsie, Discord/Vesktop, Signal, Slack,
and Questline keep their own sounds. App names and desktop identifiers identify
these exclusions; desktop notifications cannot universally reveal whether an app
also plays audio independently. Questline's existing sound preferences remain in use.
Repeated notifications do not overlap the same effect. Playback uses the current
audio output at 60% player volume and follows the system volume and mute controls.

The adapter expands recurring events, moved exceptions and exclusions, converts
timed events to the system's local time zone, and displays multi-day events on each
occupied date. All-day and midnight end times are exclusive. It reads the visible
month when the Dashboard opens or changes month, and refreshes once per minute
while open. Closed dashboards do not poll appointments. Late responses from a
previous month are ignored. Appointment contents are not written to a SpectrumOS
cache or search history.

Selection preferences are private JSON in
`$XDG_CONFIG_HOME/spectrumos/calendar.json`. Reads use Evolution Data Server's
public read APIs through `calendar-adapter`; no Evolution configuration files or
calendar objects are edited. Each calendar query has a four-second process limit;
up to 64 selected calendars and 2000 agenda rows are returned per month. Unavailable
sources and limits are reported without disabling Questline deadlines. Open Evolution
for the complete calendar when a source is unavailable or a limit is reached.

## Implementation and validation

Backends: `scripts/calendar-adapter`, `scripts/clipboard-adapter`, `scripts/unified-search-adapter`, and
`scripts/night-color-adapter`. Views: `ClipboardHistory.qml`, `Launcher.qml`,
`NightColor.qml`, `Dashboard.qml`, `QuestlineCalendar.qml`, and
`EvolutionCalendarState.qml`. Widgets reuse the existing shell routing and lazy content.
The shell service starts the clipboard and Night Color units as session peers;
shell configuration reloads do not create duplicate subscriptions.

Run `python3 -m unittest tests.test_productivity_tools` for storage, schedule,
read-only search, and activation-boundary checks. Run
`python3 tests/run_productivity_widgets.py` for isolated widget controls, and
`QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software python3 tests/run_launcher.py`
for launcher discovery, source selection, and late-result handling. These checks
use temporary homes/fixtures; they do not modify the user's clipboard or displays.

Calendar checks: `python3 -m unittest tests.test_calendar_adapter`,
`python3 tests/run_calendar_integration.py`, and
`QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/qml/tst_QuestlineCalendar.qml`.
`python3 tests/check_calendar_eds.py` starts a private temporary D-Bus session and
local Evolution calendar to verify recurrence exceptions, exclusions, all-day spans,
selection persistence and read-only access. It does not use the user's accounts.

## Launcher result actions

Select a result to see its available actions. Files offer **Open**, **Preview**,
**Reveal**, **Copy path**, and **Create task**. Enter retains Reveal in Thunar;
Ctrl+Enter opens the associated application, Ctrl+P previews, and Ctrl+Shift+C
copies the path. Preview displays bounded text, images, folder listings, or
metadata for binary files; it does not render PDF pages. Escape returns from
preview before closing search. Create task opens a Questline draft with the file
name and path; saving remains explicit.

Applications expose the shortcuts declared by their desktop entries. Questline
tasks offer Edit, a 25-minute Focus session, Complete, and Campaign; campaigns
offer New task and New note. Actions retain the selected Questline profile and
reject stale results. Named commands include microphone mute and a 25-minute
focus session; search never runs arbitrary typed shell commands.
