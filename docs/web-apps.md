# Web Apps V2

Open **Web Apps** from the launcher or press **Super + Ctrl + W**. The widget uses SpectrumShell's existing bottom-center Utility panel, dynamic palette, keyboard focus, Top-layer stacking, and shared motion.

Enter a URL such as `youtube.com` and select **Preview website**. Spectrum inspects the page and, when available, its web manifest. It selects an icon in this order: manifest, favicon, Apple touch icon, then a generated domain initial. Raster images and SVG icons are converted to a local PNG. The preview does not create a launcher entry. You can change the inferred name, choose another local icon, and add allowed domains before selecting **Create web app**.

Each app appears in SpectrumShell's normal launcher and in the widget with **Open**, **Edit**, and **Remove**. Create separate entries for personal and work accounts: identical URLs are allowed, and each entry has a different identity and independent cookies and local storage. Closing and reopening an app retains its sign-in data. Close an app before saving edits or removing it; the helper reports a clear error if it is still running. Removal asks for confirmation and deletes its launcher entry, icon, configuration, browser profile, and cache. Downloads you explicitly saved elsewhere are preserved.

## Runtime and navigation

`spectrum-webapp` starts an on-demand Chromium-family browser in app mode, hosted beneath a compact SpectrumOS tab bar. Brave is preferred, with Google Chrome and Chromium as fallbacks. Brave keeps its built-in Shields enabled. The desktop package includes Chromium. Each app uses its existing private browser user-data directory and cache. Authentication redirects and popup windows share that app's profile, independently of your personal browser and every other webapp. There is no idle Web Apps daemon.

The slim tab strip is 24 logical pixels high and shows page titles and close buttons, without an address bar or browser navigation toolbar. **Ctrl + Tab** cycles forward, **Ctrl + Shift + Tab** cycles backward, and **Ctrl + W** closes the current tab. **Ctrl + T** or the **+** button opens the app's home URL in another tab. Middle-click or Ctrl-click a link to open a background tab; add Shift to select the new tab. Background tabs load their website only when first selected, so opening YouTube videos in the background cannot start playback. Previously viewed tabs retain their normal playback behavior. Links with `target="_blank"` open a foreground tab. Downloads retain their browser behavior. Closing the final hosted tab closes the app.

Each running web app permits at most **five page tabs in total**, including sign-in popup windows and additional windows in its private profile. An attempt to open a sixth page shows “Five-tab limit. Close a tab before opening another.” Existing tabs stay open. Closing a tab immediately frees a slot. Shortcuts, middle clicks, scripted popups, and new windows all use the same limit. Sign-in popups retain their real browser opener and can close themselves after authentication.

The Qt Widgets host embeds actual XWayland browser app windows; it does not replace Brave or Chrome with Qt WebEngine. Native shortcuts are grabbed only within that app's host window, including when focus is inside the browser. A small isolated-world link handler routes new-tab gestures to the host; the tab bar is outside the website. The launcher controls the browser through inherited private pipes, with no debugging TCP port or extension installation. Its controller exits with the app and retains the Chromium sandbox.

App windows use XWayland because Chromium's native Wayland app mode overrides custom window identities. The tiled host uses `spectrum-webapp-<uuid>` for its launcher icon and second-launch activation. Internal browser windows use `spectrum-webapp-content-<uuid>` and a floating, non-animated compositor rule so creating a view does not split the tiled layout or resize existing pages. The Chromium sandbox stays enabled. The browser handles certificate checks, permissions, and popup protections.

The old domain list is retained for the embedded diagnostic engine, but does not restrict standalone browser login redirects. Popups can use a separate app-owned window in the same private profile. Existing Qt profiles remain in `profile/`; the native engine uses `browser-profile/` for Chrome/Chromium and `browser-profile-brave/` for Brave, so existing apps need a fresh sign-in once. Personal browser cookies are never imported or shared.

`SPECTRUM_WEBAPP_ENGINE=qt` selects the legacy embedded engine for diagnostics and regression testing. It retains the allowed-domain navigation policy and may be rejected by authentication providers.

## Owned paths

Paths honor the user's XDG base directories:

- `$XDG_DATA_HOME/spectrumos/webapps/apps/<uuid>/app.json`: version 2 configuration.
- The same app directory contains a content-versioned `icon-<hash>.png`, `profile/`, `browser-profile/`, `browser-profile-brave/`, and a runtime lock.
- A temporary `tabs-*/tab.html` within that app directory identifies new browser windows before the host attaches them. It contains no account data and is removed on normal exit.
- `$XDG_CACHE_HOME/spectrumos/webapps/<uuid>/`: engine cache, with a separate `browser/` subdirectory for the standalone engine.
- `$XDG_CACHE_HOME/spectrumos/webapps/previews/<token>/`: temporary preview metadata and icons. Used previews are removed after saving; unused previews expire during later inspections.
- `$XDG_DATA_HOME/applications/spectrum-webapp-<uuid>.desktop`: standard launcher registration.
- `$XDG_RUNTIME_DIR/spectrum-webapp-<uid>-<uuid>.sock`: same-user activation socket, removed on normal exit.

Defaults are `~/.local/share`, `~/.cache`, and the normal per-user runtime directory. App directories and metadata are private; launcher files are readable desktop entries. Nothing modifies personal Chromium, Chrome, Firefox, or other browser settings. Runtime session locks prevent profile sharing and protect against edits leaving an older domain policy active. The backend serializes inventory mutations and atomically writes configuration and launcher files, rolling back failed saves. Existing unrelated launcher files are protected by an ownership marker. Network inspection uses bounded resource sizes, redirects, timeouts, and verified TLS; unreachable sites can still be previewed using a generated icon.

## Integration and checks

`webapps-adapter list|preview|save|remove '<JSON>'` returns structured success/error JSON. `preview` accepts `url`; `save` accepts `id` for edits, `name`, `url`, `allowed_domains`, `preview_token`, and optionally `icon_path`. New entries require an inspection preview unless an explicit icon is provided. UI creation always passes through the preview form. `spectrum-shell-open webapps` routes through the existing focused-monitor IPC.

The desktop package and bootstrap profile depend on `python-pyqt6-webengine`; Pillow is already a desktop dependency. The installer and package recipes install the storage, runtime, and tab-host Python modules, two entry points, the widget, and its manager desktop entry. No engine process is started until an app is opened.

Validation commands:

```sh
python3 -m unittest tests.test_webapps
python3 tests/run_webapps_widget.py
python3 tests/run_webapps_runtime.py
python3 tests/run_webapps_browser.py
python3 tests/run_webapps_tabs.py
```

The legacy runtime integration test serves a temporary local site, rasterizes its manifest SVG, and launches the real engine three times to check persistent cookies/storage, account isolation, unique desktop identities, external navigation and popup routing, and profile/cache cleanup. It does not disable the Chromium sandbox. `tests/run_webapps_live.py` is an opt-in installed-session check that opens temporary apps, checks real Hyprland classes and launcher entries, verifies second-launch activation, and removes its own fixtures afterward. It must not run as a routine package check or against somebody else's active session.

Local validation also covered the existing corner-widget and Questline workspace suites. The local website preview was stopped as requested; changelog generation does not restart it.

The native browser test opens temporary apps against a local authentication fixture. It checks cross-domain redirects, login popups, persistent cookies, and separate accounts, then removes its temporary data. It never signs in to a real account.

`tests/run_webapps_tabs.py` checks both installed browsers headlessly: middle-click background tabs, the limit across tabs and windows, popup opener relationships, shared and persistent cookies, slot reuse, and final-tab cleanup. `tests/run_webapps_tabs_live.py` is an opt-in GUI check of the slim host in Brave and Chrome. It opens temporary apps and sends shortcuts only while its own test window has focus. It checks Ctrl+Tab, Ctrl+Shift+Tab, Ctrl+W, Ctrl+T, middle clicks, close buttons, the five-tab limit, and slot reuse. Do not run the live test as a routine package check or against somebody else's active session.

Switching to Brave starts a separate profile and requires a fresh sign-in. Existing Chrome app profiles are preserved; browser data is not copied between engines.

The creator and editor show Brave and Google Chrome as icon buttons under Browser, with an accent border and check mark on the selected browser. New apps select Brave initially. The choice is saved per app and used by its launcher. Automatic retains the existing Brave-first fallback order; explicit Brave or Chrome selections require that browser and do not fall back to another. Existing configurations without a browser field remain Automatic until edited; the editor initially selects Brave for those apps. Brave and Chrome retain separate app-specific profile directories, so switching browsers can require signing in again; existing sessions are preserved. Close an app before changing its browser.
