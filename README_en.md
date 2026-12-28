<div align="center">

<img src="Resources/AppIcon-night.png" alt="Skylight App Icon" width="96" height="96" />

# Skylight

**Keep Your MacBook Safely Awake with Lid Closed · Daikin Air Sensor (LAN / IoTCloud) · Zero-Privilege Traffic Monitor · Optical Liquid Glass Dynamic Notch · AI Quotas and Codex Activity**

[简体中文](README.md) | **English**

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://github.com/W-H-Chen/Skylight/releases)
[![Architecture](https://img.shields.io/badge/Arch-Apple%20Silicon%20%26%20Intel-blue)](https://github.com/W-H-Chen/Skylight/releases)
[![Release](https://img.shields.io/github/v/release/W-H-Chen/Skylight?color=orange)](https://github.com/W-H-Chen/Skylight/releases)
[![Changelog](https://img.shields.io/badge/Changelog-v4.0-green)](CHANGELOG.md)

</div>

---

**Skylight** is a native Swift menu bar and notch utility for macOS. Choose the modules you need for indoor air quality, keeping your Mac awake, local network traffic and AI subscription quotas.

**First use** · The tour opens automatically in the center of your screen. Explore the notch, top handle, Crystal Orb, Live Activities, menu panel and separate window. Click the notch demo to switch pages or try a sample task to see a simulated conversation. In the menu demo, each click of Continue moves the slider once through Air, Awake, Traffic and Quota. Choose tabs on the last page and click **Done** to save. **Skip** keeps your settings. Replay in **Settings → About**. All demos use sample data and request no access.

| Core Module | Highlights & Why It Matters |
| :--- | :--- |
| **Keep Your MacBook Safely Awake with Lid Closed** | Keep builds, downloads, and local servers running with the lid closed — **works out of the box even on unsigned/Ad-hoc builds** (no paid Apple Developer account required) with a hardened restricted helper and independent guard daemon that **automatically restores sleep on crash, 120s hang, or overheating**. Includes separate AC/Battery profiles, **video-playback idle pause**, lid-open lock control, and smooth preview dimming. |
| **Daikin Air Sensor (LAN + IoTCloud)** | Designed for Daikin Air Sensors (e.g., `BRY88AB151K` / BRY88 series). Supports **multiple LAN endpoints + multiple IoTCloud MQTT accounts** (China & US nodes) with automatic online source selection, live PM2.5 / PM10 / CO₂ / Temp / Humidity / TVOC cards, and lifetime local SQLite trend charts. |
| **Zero-Privilege Network Traffic Monitor** | No SIP changes or kernel extensions required. Real-time per-app, per-network, and per-domain traffic accounting with automatic proxy/VPN deduplication, live speed graphs, 7×24 hourly heatmaps, monthly quotas, abnormal upload alerts, and **CSV / JSON export**. |
| **AI quotas** | View multiple Codex logins and the current Antigravity CLI account. Set an interval for each account, get quota warnings and follow local tasks in the notch. |
| **Optical Liquid Glass Dynamic Notch** | Built for MacBook Notch displays with Metal-accelerated live screen-edge refraction (**Liquid Glass / Gradient / Pure Black**). Hover the notch to reveal live air readings, a non-activating Awake toggle, and a live network speed pill. |
| **History Storage Manager (v3.5)** | Inspired by Telegram Storage Usage: category donut chart, selective time-range cleanup, **lossless-aggregate history compression** (with transparent inline explanation), and a stepped maximum storage limit that automatically prunes oldest records first. |

---

## Real-World Showcase

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/photo-menubar-popover.jpg" alt="Real-world photo: Menu Bar Popover and Hover Trend" width="100%" /><br />
      <sub><b>Menu Bar Popover & Hover Trend</b> — Translucent glass cards with side history chart</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/photo-notch-liquid-glass.jpg" alt="Real-world photo: Liquid Glass Dynamic Notch" width="100%" /><br />
      <sub><b>Optical Liquid Glass Notch</b> — Live screen-edge refraction right under the MacBook notch</sub>
    </td>
  </tr>
</table>

---

## Feature Highlights

### 1. Keep Your MacBook Safely Awake with Lid Closed (Awake Module)
- **Sync Keyboard Backlight** is on by default. Full dimming to 0% or external-only mode turns down the built-in keyboard light on supported Macs. Normal dimming and previews leave it alone. Manual changes and Caps Lock take priority. The panel reports issues with the private lighting interface.
- **Status** checks idle and display sleep requests, idle lock prevention and hotspot replies under the active power profile. Low Power Mode does not turn off Awake. Lid closure, explicit software sleep and low battery can still put a Mac to sleep.
  - Details & Repair shows effects per app and up to three recent non-maintenance sleeps from today and yesterday. Possible senders come from the same PID in the prior two minutes of local power logs. Incomplete logs can leave a sender unknown.
  - Optional session repair retries only Skylight’s own missing assertions after two consecutive checks, up to twice. Hidden windows use a 30-second check only when repair is enabled. No global changes. A separate session choice can keep the lock and dim timers running during video playback.
  - When enabled with Awake, hotspot checks send a single ICMP probe to a recognized local gateway about once a minute with one short retry on silence. A reply shows local reachability at that time. Internet service, reconnection and connectivity during sleep are not guaranteed.
- **External Displays Only (experimental)**. With the lid open, connect an extended display and turn off mirroring. Choose Turn Off Built-in on that display and confirm within 15 seconds. This session-only switch works independently of Awake and the lid helper. It uses a private macOS display interface whose availability may change.
  - Keep On & Unlocked is opt-in. Use it only in trusted spaces. Manual locking remains available. An active timed lock takes priority. An active Keep On profile controls the display directly. Stopping Awake ends the extra keep-on request without changing the external layout.
  - Skylight attempts to restore the built-in display on timeout, target disconnect, lid close, system sleep or quit. If unconfirmed, open the lid and retry or quit Skylight. Use a visible physical screen because virtual displays and dummy plugs may also appear as monitors.
- **Other Sleep Requests**. Both Awake windows share one sample about every 10 seconds while visible. The list describes possible effects. It cannot identify who changed the global sleep switch.
- **Closed-Lid Operation with Layered Safety Guards**:
  - **Works without a paid Apple Developer account**: Ad-hoc/unsigned builds install a hardened restricted helper at `/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset` (accepting only 4 fixed actions via direct `execve`, no shell, single-user `visudo`-validated `sudoers`, per-call ownership/symlink/SHA-256 checks) paired with an independent `SkylightLid --guard` pipe monitor. Apple-signed builds automatically use macOS native `SMAppService`.
  - **Automatic Crash, Hang & Thermal Rollback**: If the app crashes (`SIGKILL`), stops heartbeating for 120 seconds, or hits critical thermal pressure (or serious pressure while closed), the guard automatically restores macOS sleep. Authorization can be revoked in one click at any time.
  - **Respects External Overrides**: Releases only Skylight's own power assertions, warns when another tool already disabled sleep, and never fights external sleep restorations.
- **Independent Power Adapter & Battery Profiles**:
  - Configure separate timers (`15m`–`8h` / custom), closed-lid behavior, lock strategy, video idle pause, and idle display dimming for AC and Battery power.
  - Preselect **Stop Awake on Next Lid Close** as a one-time cross-power action that restores your saved presets afterward.
- **Granular Screen Lock, Lid-Open & Video Protection**:
  - Four screen modes: **System** (follows macOS Lock Screen password delay), **Lock** (custom seconds/minutes/hours up to 24h), **Keep Unlocked**, and **Keep On & Unlocked**.
  - **Lock on Lid Open** toggle: when off during Closed-Lid Awake, closing the lid dims the internal backlight to 0% without triggering display-off locking so reopening wakes unlocked; when on, reopening locks immediately.
  - **Pause Idle Timer During Video Playback**: Detects display-sleep assertions from Safari/WebKit, Chromium browsers, Firefox, IINA, VLC, QuickTime, and more while excluding pure audio and paused states.
  - **Smooth Built-In Display Dimming**: Previews 35% of the brightness drop up to 5 seconds early, fades smoothly to target brightness, and restores instantly on keyboard/mouse input.
  - Supports **Caps Lock / Custom Global Hotkeys** (with Secure Input password-field protection and CJK input-source guard), on-demand local hotspot probes, and a non-activating Notch Awake toggle.

### 2. Daikin Air Sensor Monitoring (LAN + IoTCloud)
- **Dual-Channel Multi-Source Connectivity**: Manage **multiple LAN endpoints** (strict private/local host validation) and **multiple IoTCloud MQTT accounts** (`China · mqtt.fjrcn.cn` & `US · mqtt.fjrcn.com`) with automatic device discovery and online source preference.
- **6-Metric Live Readings & Comfort Bands**: Real-time **PM2.5, PM10, CO₂, Temperature, Humidity, and TVOC** with unified severity badges and customizable persistent menu bar readouts.
- **Full Lifetime Local History**: SQLite (WAL mode) archives all readings locally across **24h / 7D / 30D / 6M / All** ranges with **frosted-glass trend windows** and **point-tracking hover detail cards** (showing value, timestamp, and aggregated min/max/sample count).

### 3. Zero-Privilege Local Network Traffic Monitor
- **Works Out of the Box (No SIP Changes)**: 1-second traffic accounting per app, network, and remote domain with automatic proxy/VPN deduplication attributing proxied traffic back to originating apps.
- **Complete Analytics Suite**:
  - **Overview**: Monthly total, quota progress & month-end projection, 7-day curve, and Top Apps with drill-down.
  - **Analysis**: **Apps** & **Sites & Services** views across **10m – Month**, **Curve** vs. **7×24 Hourly Heatmap**, per-network filters (Wi-Fi / Ethernet / Hotspot), and **CSV (formula-injection safe) / JSON export**.
  - **Live Throughput**: Rolling **60s / 5m / 15m** speed graph, separated LAN rate, clickable active processes, plus menu bar and Notch live speed pills.
  - **Quotas & Alerts**: Monthly/weekly/daily global limits, per-network caps, per-app rules, and **sustained abnormal upload alerts**.

### 4. AI subscriptions and local Codex activity

Select the services you want in **Quota**. Use **Manage** to change them later. The bars and numbers show **remaining** quota. Hover to see the percentage used. A weekly-only plan shows one window. Reset countdowns appear alongside dates and times in your Mac’s local time zone. Click a card’s last successful update time to refresh just that account. The top refresh button checks all enabled accounts.

| Subscription | Setup |
| --- | --- |
| Codex | The official Codex tool uses [App Server](https://learn.chatgpt.com/docs/app-server) to read limits, reset times and [available banked resets](https://help.openai.com/en/articles/20001498-how-resets-work-in-codex) for the local login and separate accounts. Skylight displays reported counts and known expirations without redeeming resets. |
| Antigravity | Install [Antigravity CLI](https://antigravity.google/docs/getting-started/?tab=cli) version 1.5.22 or later and sign in with Google. [`agy usage --json`](https://antigravity.google/docs/cli/commands/usage/) reports quotas by model group. A desktop-only installation or Gemini API-key login cannot supply this report. |

**Adding accounts** · In **Quota → Manage**, choose **Browser sign-in** or **Device code**, then click **Add account**. The controls appear directly in Quota on first use. Confirm your ChatGPT account in the browser or enter the device code only on the [OpenAI verification page](https://auth.openai.com/codex/device). Keep the code private. Codex uses a separate directory and Keychain entry for each additional login, leaving the local account in place. For Antigravity, [switch accounts in agy](https://antigravity.google/docs/install/?tab=cli) and refresh its card.

**Organizing accounts** · Skylight numbers new accounts automatically. Open **…** next to an account to rename it, assign a group or add comma-separated tags. Click **All accounts** in Quota to filter by group or tag. Filtering only changes the display. Use the switch to pause checks. Labels for the local login stay in place when you switch accounts in Codex. Names appear in the notch and alerts. For additional accounts, **…** also lets you sign in again or confirm sign-out and removal.

**Refresh intervals** · Click the clock or interval on each card. Version 4.0 removes the shared default. Existing accounts, including paused profiles, keep their effective intervals on upgrade. New accounts start with **While open**.

| Choice | Behavior |
| --- | --- |
| While open (default) | Checks when needed while viewing Quota or the AI notch, approximately every 3 minutes. Closing the last view stops the checks. |
| Adaptive | Only the local Codex login speeds up when task detection is on and tasks are active. Following the [Codex terminal’s timing](https://github.com/openai/codex/blob/966b4b198f0ab6743ef3b98460abec5cd198d910/codex-rs/tui/src/chatwidget/rate_limits.rs), it checks about every 60s, then every 30s, 15s or 5s at 25%, 10% or 1% left. Skylight uses ordinary quota windows because it cannot see the selected desktop model. |
| Idle and other adaptive accounts | Each starts at 5 minutes, progressing to 1, 2, 5, 12 and 24 hours when usage is unchanged. A change restarts that account’s schedule at 5 minutes. |
| Fixed | Choose 1–1440 minutes for Codex or 5–1440 minutes for other providers. Activity does not change fixed intervals. |

Known resets and credit expirations can bring a check forward. Missing tools and sign-in errors pause background retries. System sleep or switching users suspends work. Opted-in background checks continue when the display is off and the Mac is awake.

**Notifications.** Click the bell to enable low quota or rapid-use alerts independently. The initial thresholds are 10% remaining and a drop of 10 percentage points within 10 minutes. Choose 5, 10, 15, 20 or 25 for each. Alerts include remaining quota, a countdown, local reset time and any reported Codex reset count. Rapid-use checks require actual readings within 10 minutes, so long intervals can miss bursts. Card warnings still appear without system notification permission.

**Menu bar quota** · Choose **Settings → Appearance → Menu Bar → Menu Bar Display → AI Quota Left**. Auto prefers local Codex. You can also pin an enabled account. The menu shows up to two periods from the first model group. A ~ marks data older than ten minutes, — means pending, and ! means restricted or unavailable. The account interval is shared with Quota. When set to **While open**, open Quota or the AI notch to update the reading.

[Menu Bar settings](docs/screenshots/v383-en-status.png) · [Notch settings](docs/screenshots/v389-en-notch.png)

**Displays without a notch** · Enable the top handle in **Settings → Appearance → Notch**. This separate switch is off by default. Hold at the top center of a flat display for about half a second to show the panel. Only the topmost point across a 108-point strip triggers it. The handle ignores clicks. Move away to hide the panel.

**Crystal Orb** · Enable separately in **Settings → Appearance → Notch**. Click the 36-point orb to open the floating panel. Click again or click outside to close. Drag directly between displays or hold and move slightly. Skylight remembers the relative position, falls back to the primary display on disconnect and offers a position reset. The rounded dark panel shares the Air and AI pages, horizontal swipes, task scrolling and conversation links. [Air](docs/screenshots/v389-en-orb-air.png) · [AI](docs/screenshots/v389-en-orb-ai.png)

**Orb motion** · Enable **Rotate Logo During AI Tasks** to rotate the Night logo while local Codex tasks run. It stops when only sleeping or completed tasks remain, monitoring is off, the orb is hidden or Reduce Motion is on. This option defaults to off and works independently of Live Activities and quota accounts. [Motion preview](docs/screenshots/v389-orb-motion.gif)

**Orb shortcut menu** · Right-click, Control-click or use the trackpad’s two-finger secondary click. Open Skylight, hide the orb for today, disable the orb or jump to its settings. Hiding survives restarts and expires when the local date changes. Choose **Show Now** under **Appearance → Notch** to restore it sooner. Disabling the orb leaves other features on.

**Dynamic Island · Live Activities** · This independent option also defaults to off. On [macOS 27.3 or later](https://developer.apple.com/documentation/widgetkit/developing-a-widgetkit-strategy), macOS chooses the Dynamic Island or menu bar. Active or sleeping tasks, air alerts and timed Awake sessions can start an activity. Open Skylight if the event began in the background. [ActivityKit](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) allows subsequent updates in the background. Activities end when no event remains or you disable the feature. The local ad-hoc build requires macOS to register and allow the widget extension.

The extension receives task counts, wake time, fresh local Codex 5h and weekly quota when available, air alerts and timer information. It receives no account names, device names or conversation text. Local activity monitoring reuses file change events. Live Activities trigger no additional quota queries. Click to open the corresponding visible tab.

**Air alerts** · Readings that need attention turn soft butter yellow with a gentle 3.3-second glow cycle around the text. Reduce Motion keeps the glow still. The same thresholds apply as on the Air dashboard. Missing, stale or disabled readings stay quiet. [Preview](docs/screenshots/v386-en-warning.png)

**Default page** · Choose **AI**, **Air** or **Auto** in **Settings → Appearance → Notch**. AI opens first by default. Swipe left for Air and right to return. Choosing Air reverses the order. Auto preserves the previous task priority option and opens Air when idle. Hiding the AI page leaves Air available. Live Activities prioritize the corresponding summary. With haptics enabled, the notch and top handle give feedback on opening and manual page changes. The orb only gives feedback on manual page changes.

**AI page** · With no subscriptions enabled, a single line shows **AI quota is off** with a **Set up** shortcut. When connected, click the provider to cycle through accounts or model groups. The arrow opens Quota. See up to three tasks at once. Longer lists scroll vertically below the fixed header with a soft blur at the bottom. The AI page draws a dark background without screen capture.

| Task indicator | Meaning |
| --- | --- |
| Rotating ring / purple ∞ | Regular / Persistent mode. Elapsed time appears on the right. |
| Moon | Sleeping, with a countdown and local wake time. |
| Checkmark | Completed and unread. Shows minutes, hours or days since completion. Hover for the full date. Codex read receipts control removal. |

Local activity works independently of online quota checks. Clicking a task uses an [official deep link](https://learn.chatgpt.com/docs/app/commands#deep-links) to open the local conversation in the signed desktop app. Skylight never writes read receipts. Sleeping and completed tasks do not speed up quota checks.

Local activity shows status and elapsed time by default. In **Quota**, you can disable activity checks or opt into titles and the latest progress text. Screen shares can expose these details. The read-only local index depends on client version and update timing. Quiet tasks can disappear after ten minutes unless an unexpired sleep is recorded. Unread results require a matching completed turn and read receipt.

<p align="center">
  <img src="docs/screenshots/v381-en-accounts.png" alt="Sign in first, then edit names, groups and tags" width="800" /><br />
  <img src="docs/screenshots/v382-en-quotas.png" alt="Filter by group or tag and set per-account intervals" width="800" /><br />
  <img src="docs/screenshots/v383-en-air.png" alt="Connection and timestamp" width="416" /><br />
  <img src="docs/screenshots/v383-en-tasks.png" alt="One-line setup hint and scrollable task list" width="530" /><br />
  <img src="docs/screenshots/v383-en-sleep.png" alt="Sleep countdown and unread completion" width="530" />
</p>
<p align="center"><em>Sample data with task titles and progress enabled.</em></p>

### 5. Optical Liquid Glass Dynamic Notch & Native macOS Polish

<p align="center"><img src="docs/screenshots/v3814-en-guide.png" alt="Welcome to Skylight" width="360" /> <img src="docs/screenshots/v3814-en-notch.png" alt="Notch demo" width="360" /></p>

- **Menu bar navigation** · Click or drag the native slider in the upper left of the menu bar window. Its appearance follows your macOS version and accessibility settings.
- **Dynamic Notch**: Hover your MacBook notch to smoothly reveal live air readings, an Awake toggle, and live speed. Choose **Pure Black**, **Gradient**, or **Optical Liquid Glass** (Metal live screen-edge refraction with darkening, Gaussian blur, and top halo sliders + adaptive idle throttling).
- **Customization**: Independent window/popover themes, **drag-to-reorder & show/hide module tabs** (`Air / Awake / Traffic / Quota`), 4 selectable app icons, Menu Bar & Dock icon toggles, native **Launch at Login** (`SMAppService`), and **instant Chinese / English switching**.

---

## Interface Gallery

### 1. Menu Bar & Hover Trend Popup

<p align="center">
  <img src="docs/screenshots/menubar-popover-trend.jpg" alt="Menu Bar Popover and Side Hover Trend Window" width="88%" />
</p>
<p align="center"><em>Live menu bar readout + compact popover: hover over any metric card to reveal a side trend popup (24h / 7D / 30D / 6M / All) with min, average, and max stats.</em></p>

### 2. Dynamic Notch Air Panel

Hover over your MacBook's notch to reveal live air quality readings and quick controls in **Pure Black**, **Gradient**, or **Optical Liquid Glass** styles.

| Style 1 · Pure Black | Style 2 · Gradient | Style 3 · Optical Liquid Glass |
| :---: | :---: | :---: |
| <img src="docs/screenshots/notch-pure-black.jpg" alt="Notch Air Panel - Pure Black Style" width="100%" /> | <img src="docs/screenshots/notch-gradient.jpg" alt="Notch Air Panel - Gradient Style" width="100%" /> | <img src="docs/screenshots/notch-liquid-glass.jpg" alt="Notch Air Panel - Optical Liquid Glass Style" width="100%" /> |

### 3. Standalone Dashboard & Settings

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/dashboard-window.png" alt="Skylight Standalone Dashboard Window (Light Mode)" width="100%" /><br />
      <sub><b>Air Quality Overview</b> — Real-time PM2.5, PM10, CO₂, Temp, Humidity, and TVOC with comfort bands & trends</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/dashboard-window-detail.png" alt="Skylight Standalone Dashboard Detail Modal (Dark Mode)" width="100%" /><br />
      <sub><b>Interactive Metric Detail (Dark Mode)</b> — Full-size history curves with Min / Avg / Max & sample count</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/settings-appearance-dark.png" alt="Appearance Settings in Dark Mode" width="100%" /><br />
      <sub><b>Appearance Settings (Dark Mode)</b> — Theme, popover style, Dock/Menu Bar icons, App icons & Notch glass sliders</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/settings-connection.png" alt="Connection Settings in Standalone Window" width="100%" /><br />
      <sub><b>Multi-Source Connection Settings</b> — Live status badge, Auto source selector, multi-LAN & multi-IoTCloud MQTT</sub>
    </td>
  </tr>
</table>

---

## v2 Major Expansion (v2.1 – v2.10)

Starting with **v2**, Skylight expanded into a unified three-module native utility (**Air · Awake · Traffic**), each with an independent hero toggle card:

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/v2-popover-air.jpg" alt="Menu Bar Popover Air Tab" width="88%" /><br />
      <sub><b>Menu Bar Popover · Air</b> — Multi-tab header, independent Air master switch, and 6 live metrics</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/v2-popover-awake.jpg" alt="Menu Bar Popover Awake Tab" width="88%" /><br />
      <sub><b>Menu Bar Popover · Awake</b> — Timers, closed-lid awake, idle dimming, and collapsible advanced controls</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/v2-window-traffic.jpg" alt="Standalone Window Traffic Overview" width="92%" />
</p>
<p align="center"><em>Standalone Window · Traffic Overview — Centered navigation, Traffic hero switch, monthly quota & projection, 7-day curve, Top Apps, and proxy deduplication.</em></p>

---

## Earlier releases (v3.0 – v3.5)

From **v3.0** through **v3.5**, Skylight received major upgrades focused on **closed-lid safety**, **chart readability**, and **long-term storage management**:

### 1. Next-Gen Awake: Dual Power Profiles, Ad-Hoc Closed-Lid Guard & Video Idle Pause (v3.0 – v3.4.4)
- **Separate AC & Battery Profiles**: Independent presets for timers, closed-lid protection, lock mode, video pause, and idle dimming that switch automatically when plugging or unplugging power.
- **Closed-Lid Awake on Unsigned Builds + Independent Guard**: Works out of the box without a paid Developer ID; `SkylightLid --guard` (or `SMAppService` on signed builds) monitors heartbeats and thermal pressure to automatically restore sleep on crash, 120s hang, or overheating.
- **Stop Awake on Next Lid Close**: One-time cross-power preselection that restores your normal profiles afterward.
- **Accurate Lid-Open Lock & Browser Video Detection**: Turning off *Lock on Lid Open* keeps the internal display dark while closed without triggering display-off lock; expanded video detection recognizes Safari/WebKit, Firefox, Chromium, and native players so watching web videos won't dim or lock your screen.

<p align="center">
  <img src="docs/screenshots/v35-awake-expanded.jpg" alt="Skylight v3.5 Awake & Closed-Lid Guard Window" width="90%" />
</p>
<p align="center"><em>Standalone Window · Awake & Closed-Lid Guard (v3.5) — Power Adapter / Battery profiles, Stop-on-Lid-Close preselection, closed-lid & lid-open lock controls, video playback pause, and built-in display dimming.</em></p>

### 2. Frosted Glass Chart Windows & Point-Tracking Hover Details (v3.5)
- **Uniform Frosted Glass**: Replaced Liquid Glass and top/bottom white fade edges on both the hover side panel and metric detail window with clean frosted glass for crisp legibility over any wallpaper.
- **Point-Tracking Hover Callout**: Replaced the tiny top-anchored capsule with a larger, readable floating card right beside the hovered data point (auto-clamped so it never covers the dot or overlaps the range switcher), displaying value, timestamp, and aggregated min/max/sample count.

<p align="center">
  <img src="docs/screenshots/v35-frosted-chart.jpg" alt="Skylight v3.5 Frosted Glass Metric Detail & Point-Tracking Hover Callout" width="84%" />
</p>
<p align="center"><em>Frosted Glass Metric Detail (v3.5) — Even frosted backdrop paired with a point-tracking hover card showing value, timestamp, and bucket min/max/samples.</em></p>

### 3. New History Storage Manager (v3.5)
- **Visual Category Breakdown**: Open **Settings → Other → History Storage** for a Telegram-inspired donut chart, disk share bar, and per-category sizes & record counts (*Air Quality History*, *Traffic App Usage*, *Traffic Sites & Hosts*, *Traffic Alerts*) with individual checkboxes.
- **Time-Range Cleanup**: Select `7D+ / 30D+ / 90D+ / 1Y+ / All` to permanently clean selected categories with immediate `VACUUM` and WAL truncation.
- **Lossless-Aggregate Compression**: Select `1W+ / 1M+ / 3M+ / 6M+ / 1Y+` to roll up air 5-minute buckets into 1-hour buckets (preserving exact weighted avg/min/max/count), traffic 1-minute app buckets into 1-hour buckets, and fragmented CDN hosts into local-day canonical domain totals (preserving exact totals), followed by `VACUUM` — with an inline explanation right inside the UI.
- **Stepped Maximum Storage Limit**: Choose `100 MB / 256 MB / 512 MB / 1 GB / No Limit`; when exceeded, Skylight automatically prunes starting from the oldest records down to 85% of the limit, prompting for confirmation if lowering below current usage.

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/v35-history-storage.jpg" alt="Skylight v3.5 History Storage Donut Chart and Breakdown" width="100%" /><br />
      <sub><b>History Storage · Breakdown & Donut Chart (v3.5)</b> — Per-category usage, percentages, and record counts with selectable checkboxes</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/v35-history-storage-compress.jpg" alt="Skylight v3.5 History Storage Clean, Compress and Max Limit Slider" width="100%" /><br />
      <sub><b>Clean, Compress & Storage Cap (v3.5)</b> — Time-range cleanup, lossless-aggregate compression with method caption, and stepped max limit slider</sub>
    </td>
  </tr>
</table>

### 4. Additional v3 Polish & Security Hardening
- **Customizable Tab Order**: Drag to reorder or hide **Air / Awake / Traffic / Quota** tabs in Settings → Other (at least 1 tab always stays visible).
- **Security & Performance Hardening**: App icon switching never mutates the signed `.app` bundle; SQLite opens with `SQLITE_OPEN_NOFOLLOW` and `0700/0600` permissions; CSV export neutralizes formula injection; Metal notch refraction throttles automatically on static frames; hidden windows release views to minimize RAM usage.

---

## Requirements

- **macOS 13.0 (Ventura)** or later
- **Universal Binary** — native support for **Apple Silicon** and **Intel** Macs
- **macOS 26+**: Automatically enables official system Liquid Glass components
- *(Optional)* **Screen Recording permission**: Only required for live screen-edge refraction in the *Liquid Glass* notch style
- *(Optional)* **Accessibility permission**: Only required for advanced Caps Lock / global shortcut uppercase protection

## Installation & Quick Start

### Option 1: Download Prebuilt App
Public builds and their SHA-256 checksums are available on [GitHub Releases](https://github.com/W-H-Chen/Skylight/releases/latest). Skylight v4.0 is ad-hoc signed and has not been notarized by Apple. Quit any running copy, unzip the archive and move the Skylight app to `/Applications`.

### Option 2: Build from Source

```bash
git clone https://github.com/W-H-Chen/Skylight.git
cd Skylight
chmod +x build.sh test.sh verify-build.sh

# Run full regression test suite (isolated, zero host mutation)
./test.sh

# Building the widget requires macOS SDK 27.3 or later. The app runs on macOS 13 or later.
# Build Universal binary (default Ad-hoc build supports full Closed-Lid Awake + pipe guard)
SKYLIGHT_REGISTER=0 ./build.sh

# Verify architectures, code signatures, and helper SHA-256 digests
./verify-build.sh

open "build/Skylight-v4.0.app"
```

> **Signing & Closed-Lid Helper**:
> - **Default Ad-hoc build**: No paid Apple Developer account required. Authorizing Closed-Lid Awake installs the hardened restricted helper `/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset` + single-user `sudoers` rule, backed by `SkylightLid --guard` for automatic crash/hang/thermal sleep recovery, and can be revoked anytime in one click.
> - **Apple-signed builds**: Signing with `Apple Development` (`SKYLIGHT_LOCAL_DEVELOPMENT=1`) or `Developer ID Application` automatically switches to macOS native `SMAppService` background daemon management.

## Privacy, Security & Local Data

- **AI privacy**. Subscription queries, background checks and alerts are opt-in. Skylight stores aliases, groups, tags, random profile IDs and preferences. For additional accounts it also records the sign-in date and a short masked hint such as ab•••e@… after successful sign-in. These are visible only in Manage. It does not save full email addresses or device codes. The official Codex tool manages separate logins in dedicated directories and Keychain. Skylight does not read credentials directly, send task text to providers or store quota or task history. Background detection only reads task status. System notifications may retain aliases and quota details. Hiding a tab leaves enabled subscriptions active. Use the account switch to stop queries.
- **Local history**. Air history is stored at `~/Library/Application Support/Skylight/history.sqlite` and traffic history at `~/Library/Application Support/Skylight/traffic.sqlite` (`0700` dir, `0600` files, `SQLITE_OPEN_NOFOLLOW`).
- **Credential Hygiene**: IoTCloud MQTT passwords stay strictly in session memory and are **never written to disk**; password drafts clear automatically when leaving Connection settings.
- **Least-Privilege Helper**: The restricted lid helper accepts only 4 fixed actions (`status` / `disable` / `enable` / `displaysleepnow`), invokes `/usr/bin/pmset` directly via `execve` (zero shell), and verifies root ownership, no symlinks, and exact SHA-256 before every invocation.

## Repository Structure

```text
Skylight/
├── Sources/
│   ├── DaikinAir/          # App source (Air, Awake, Traffic, Quota, Dynamic Notch, History Storage UI & engines)
│   └── Helper/             # SkylightLid daemon/pipe guard & skylight-pmset restricted helper (C)
├── Resources/              # App icons, Info.plist, and LaunchDaemon plist template
├── Tests/                  # Swift regression tests, guard state-machine tests & cleanup tests
├── docs/screenshots/       # Showcase screenshots for README
├── build.sh                # Universal (arm64 + x86_64) build & packaging script
├── test.sh                 # Strict-concurrency full test runner
├── verify-build.sh         # Artifact architecture, signature & digest verification script
└── CHANGELOG.md            # Complete bilingual release history
```

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for the complete version history.

<p align="center">
  <img src="docs/screenshots/about-changelog.jpg" alt="About Page and Local Changelog Modal" width="84%" />
</p>
<p align="center"><em>About page with update checker and built-in local Changelog modal.</em></p>

## Related Links & Acknowledgements

Skylight's Daikin air sensor integration builds on the open firmware, community MQTT protocol, and IoTCloud platform provided by:

- **Phicomm-IO / Community Firmware & Docs**: [https://phicomm-io.github.io](https://phicomm-io.github.io)
- **IoTCloud Community MQTT**: [https://github.com/phicomm-io/iotcloud-community-mqtt](https://github.com/phicomm-io/iotcloud-community-mqtt)
- **IoTCloud Web Console**: [https://mqtt.fjrcn.cn/#/login](https://mqtt.fjrcn.cn/#/login)
