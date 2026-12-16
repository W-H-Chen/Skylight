<div align="center">

<img src="Resources/AppIcon-night.png" alt="Skylight App Icon" width="96" height="96" />

# Skylight

**Safe Closed-Lid Keep-Awake · Daikin Air Sensor (LAN / IoTCloud) · Zero-Privilege Traffic Monitor · Optical Liquid Glass Dynamic Notch**

[简体中文](README.md) | **English**

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![Architecture](https://img.shields.io/badge/Arch-Apple%20Silicon%20%26%20Intel-blue)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![Release](https://img.shields.io/github/v/release/W-H-Chen/daikin-air-notch?color=orange)](https://github.com/W-H-Chen/daikin-air-notch/releases)
[![Changelog](https://img.shields.io/badge/Changelog-v3.5-green)](CHANGELOG.md)

</div>

---

**Skylight** is a native Swift macOS menu bar and Dynamic Notch utility built around three everyday Mac workflows — **keeping your Mac safely awake (even with the lid closed)**, **monitoring indoor air quality from Daikin Air Sensors**, and **tracking local network traffic with zero privileges**. Each module has its own independent master switch: turning a module off halts its polling or collector completely for zero overhead.

| Core Module | Highlights & Why It Matters |
| :--- | :--- |
| **Safe Keep-Awake & Closed-Lid Awake** | Keep builds, downloads, and local servers running with the lid closed — **works out of the box even on unsigned/Ad-hoc builds** (no paid Apple Developer account required) with a hardened restricted helper and independent guard daemon that **automatically restores sleep on crash, 120s hang, or overheating**. Includes separate AC/Battery profiles, **video-playback idle pause**, lid-open lock control, and smooth preview dimming. |
| **Daikin Air Sensor (LAN + IoTCloud)** | Designed for Daikin Air Sensors (e.g., `BRY88AB151K` / BRY88 series). Supports **multiple LAN endpoints + multiple IoTCloud MQTT accounts** (China & US nodes) with automatic online source selection, live PM2.5 / PM10 / CO₂ / Temp / Humidity / TVOC cards, and lifetime local SQLite trend charts. |
| **Zero-Privilege Network Traffic Monitor** | No SIP changes or kernel extensions required. Real-time per-app, per-network, and per-domain traffic accounting with automatic proxy/VPN deduplication, live speed graphs, 7×24 hourly heatmaps, monthly quotas, abnormal upload alerts, and **CSV / JSON export**. |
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

### 1. Safe Keep-Awake & Closed-Lid Awake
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
  - Supports **Caps Lock / Custom Global Hotkeys** (with Secure Input password-field protection and CJK input-source guard), zero-subprocess Personal Hotspot keep-alive, and a non-activating Notch Awake toggle.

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

### 4. Optical Liquid Glass Dynamic Notch & Native macOS Polish
- **Dynamic Notch**: Hover your MacBook notch to smoothly reveal live air readings, an Awake toggle, and live speed. Choose **Pure Black**, **Gradient**, or **Optical Liquid Glass** (Metal live screen-edge refraction with darkening, Gaussian blur, and top halo sliders + adaptive idle throttling).
- **Customization**: Independent window/popover themes, **drag-to-reorder & show/hide module tabs** (`Air / Awake / Traffic`), 4 selectable app icons, Menu Bar & Dock icon toggles, native **Launch at Login** (`SMAppService`), and **instant Chinese / English switching**.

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

## What's New in v3 (v3.0 – v3.5)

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
- **Customizable Tab Order**: Drag to reorder or hide **Air / Awake / Traffic** tabs in Settings → Other (at least 1 tab always stays visible).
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
Download the latest Universal release from [GitHub Releases](https://github.com/W-H-Chen/daikin-air-notch/releases), unzip, and move `Skylight.app` to `/Applications`.

### Option 2: Build from Source

```bash
git clone https://github.com/W-H-Chen/daikin-air-notch.git
cd daikin-air-notch
chmod +x build.sh test.sh verify-build.sh

# Run full regression test suite (isolated, zero host mutation)
./test.sh

# Build Universal binary (default Ad-hoc build supports full Closed-Lid Awake + pipe guard)
SKYLIGHT_REGISTER=0 ./build.sh

# Verify architectures, code signatures, and helper SHA-256 digests
./verify-build.sh

open "build/Skylight-v3.5.app"
```

> **Signing & Closed-Lid Helper**:
> - **Default Ad-hoc build**: No paid Apple Developer account required. Authorizing Closed-Lid Awake installs the hardened restricted helper `/Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset` + single-user `sudoers` rule, backed by `SkylightLid --guard` for automatic crash/hang/thermal sleep recovery, and can be revoked anytime in one click.
> - **Apple-signed builds**: Signing with `Apple Development` (`SKYLIGHT_LOCAL_DEVELOPMENT=1`) or `Developer ID Application` automatically switches to macOS native `SMAppService` background daemon management.

## Privacy, Security & Local Data

- **100% Local, Zero Telemetry**: Air history is stored at `~/Library/Application Support/Skylight/history.sqlite` and traffic history at `~/Library/Application Support/Skylight/traffic.sqlite` (`0700` dir, `0600` files, `SQLITE_OPEN_NOFOLLOW`).
- **Credential Hygiene**: IoTCloud MQTT passwords stay strictly in session memory and are **never written to disk**; password drafts clear automatically when leaving Connection settings.
- **Least-Privilege Helper**: The restricted lid helper accepts only 4 fixed actions (`status` / `disable` / `enable` / `displaysleepnow`), invokes `/usr/bin/pmset` directly via `execve` (zero shell), and verifies root ownership, no symlinks, and exact SHA-256 before every invocation.

## Repository Structure

```text
daikin-air-notch/
├── Sources/
│   ├── DaikinAir/          # App source (Air, Awake, Traffic, Dynamic Notch, History Storage UI & engines)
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
