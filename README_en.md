<div align="center">

# <img src="docs/demos/skylight.png" width="44" height="44" align="absmiddle" alt="Skylight app icon" /> Skylight

**Four tools in your Mac menu bar. Turn on just the ones you need.**

**AI tasks and quotas** · **Keep your Mac awake** · **Network traffic** · **Daikin air monitoring**

[**Download the full Mac app (Universal ZIP)**](https://github.com/W-H-Chen/Skylight/releases/download/air-2026.12.31/Skylight-v4.0-macOS-Universal.zip) · macOS 13+ · Apple silicon and Intel

[简体中文](README.md) · **English**　｜　[Release notes & checksums](https://github.com/W-H-Chen/Skylight/releases/latest) · [Mac changelog](CHANGELOG.md)

</div>

> **Skylight Air · Dedicated app for Android and HarmonyOS**
>
> This standalone app for phones and tablets focuses exclusively on **Daikin air sensor monitoring**. View six live readings, explore trends and add home screen widgets without a Mac.
>
> [**Download Android APK**](https://github.com/W-H-Chen/Skylight/releases/download/air-2026.12.31/Skylight-Air-v1.0.1-Android.apk) · [**Download HarmonyOS HAP**](https://github.com/W-H-Chen/Skylight/releases/download/air-2026.12.31/Skylight-Air-v1.2.4-HarmonyOS-unsigned.hap) ([signing required](https://github.com/W-H-Chen/Skylight/blob/mobile/Skylight-HarmonyOS/docs/DEVICE.md)) · [Mobile source and previews](https://github.com/W-H-Chen/Skylight/tree/mobile)

## Skylight for Mac

[Stable release v4.0](https://github.com/W-H-Chen/Skylight/releases/tag/v4.0) · Source v4.1.1

Skylight is a native macOS app built with Swift. Open the panel from the menu bar, the notch or the Crystal Orb to switch between tools.

| Feature | What you can do |
| --- | --- |
| **Live AI progress** | Check tasks in the notch or Crystal Orb, click to return to a chat and compare quota across accounts. Macs with a Dynamic Island can also show a Live Activity summary. |
| **Awake** | Set a timer for a build or download, or keep your MacBook running with the lid closed. |
| **Daikin air monitoring** | Track six readings over your local network or IoTCloud, spot outliers and explore historical trends. |
| **Network traffic** | Check live upload and download speeds and see which apps are using your bandwidth. |

## Live AI progress

<div align="center">

<img src="docs/demos/en-tasks.gif" width="720" alt="The MacBook notch opens to a list of Codex tasks. Clicking the first task opens its conversation." />

<sub>From the Skylight tour, using sample data. Task titles and progress text are hidden by default.</sub>

</div>

### What's still running? What's ready to review?

Keep working while Codex checks a build in another window. Hover over the notch to see which conversations have updates. **Click a task to open that exact chat in Codex**, even if you have several going at once.

- **Running** — Check elapsed time and the latest progress update. An ∞ marks a continuous task. Sleeping tasks show how long until they resume.
- **Completed and unread** — See how long ago each task finished. It leaves the list once Codex marks it as read.
- **More than three tasks** — Scroll down to see the rest. Swipe sideways with two fingers to switch to air quality.

Under **Quota → AI activity**, turn on **Show task status**. You can follow tasks without adding a quota account. To see the text shown in the demo, enable **Show task titles and progress**. Remember that anyone watching a screen share can see it too.

### Keep tasks close with the Crystal Orb

Turn on **Crystal Orb** in **Settings → Activity → Dynamic Display**. Drag the orb to a convenient spot on any display. Skylight remembers where you put it. **Click once to check your tasks and again to close the panel.** Swipe sideways with two fingers to check the air.

<p align="center"><img src="docs/demos/en-orb.gif" width="580" alt="Dragging the Crystal Orb, opening the panel and switching from Air to the AI task list." /></p>

With **Rotate Logo During AI Tasks** enabled, the logo spins while Codex works on your Mac. It stops when all tasks are asleep or finished. Right-click or use a two-finger click to hide the orb until tomorrow.

### Dynamic Island and displays without a notch

| MacBook Pro with Dynamic Island | Top Handle on an external display or Mac mini |
| :---: | :---: |
| <img src="docs/demos/en-island.gif" width="410" alt="The Dynamic Island expands to show task counts, quota and an air alert." /> | <img src="docs/demos/en-handle.gif" width="410" alt="Resting the pointer at the top center opens a scrollable task list." /> |
| Live Activities show task counts, quota and alerts on models with a Dynamic Island. Requires macOS 27.3 or later. | On a display without a notch, hold the pointer against the top center edge for half a second to open the panel. Move away to hide it. |

Enable each option separately in **Settings → Activity → Dynamic Display**. The notch, orb and handle open to AI by default. You can also choose **Air** or **Auto**.

### Check your remaining quota

**AI activity** comes first in Quota. Click **Manage** to drag sections into a different order. Use the minus button to hide a section and add it back later.

Use **Accounts** to add Codex logins or check the current Antigravity CLI account. Scroll to compare five-hour and weekly balances, reset times and available reset cards.

<p align="center"><img src="docs/demos/en-quota.gif" width="640" alt="Switch from Traffic to Quota and scroll through the balances and reset times of two sample accounts." /></p>

**Choose separate layouts for the menu bar and Dynamic Display.** For example, choose **By icon** in **Quota → Manage** to view one service at a time. In **Settings → Activity → Dynamic Display**, enable the AI quota page, choose **Show all** and turn on compact mode to fit two accounts per row in the notch, top handle or crystal orb.

<details>
<summary>Compact layout and refresh settings</summary>

<p align="center"><img src="docs/demos/en-notch-compact.png" width="514" alt="Compact quota rings and percentages for Codex and Antigravity side by side." /></p>

- Sign in through a browser or with a device code. Give accounts names, groups or tags later. The official Codex tool manages additional logins separately, leaving your current login in place.
- Each account has its own refresh interval and last update time. New accounts refresh only when viewed. With adaptive refresh, the local account updates more often while Codex runs a task. Other accounts follow their own usage patterns.
- Pin one account’s balance to the menu bar or enable alerts for low quota and unusually fast usage. Skylight displays reset cards without redeeming them.

</details>

## Keep your Mac awake, even with the lid closed

Twenty minutes left on a build? Set **Awake** to half an hour and click **Turn On**. Your usual sleep settings return when the timer ends. You can keep separate preferences for battery and power adapter use.

<p align="center"><img src="docs/demos/en-awake.gif" width="580" alt="The glass selector slides from Air to Awake. Clicking Turn On starts a 30-minute timer." /></p>

Regular Awake prevents idle sleep. To keep a MacBook working with the lid shut, enable **Closed-Lid Awake** separately. Installing its restricted helper requires administrator approval. You can revoke access in Awake. Keep the MacBook ventilated and end the session before putting it in a bag.

Open **Awake → Advanced Settings** for external display mode, keyboard lighting and video playback. Recognized video playback pauses the idle timer by default. Hover over ⓘ to learn what each option does and why other apps may be keeping your Mac awake.

## See how your air changes throughout the day

Connect a Daikin air sensor running compatible Phicomm-IO firmware over your local network or IoTCloud in **Settings → Activity → Connection**.

If no sensor is connected, the Air tab links directly to connection settings.

**Check the air from the notch.** Hover over the notch and swipe sideways with two fingers to open **Air**. See PM2.5, PM10, CO₂, temperature, humidity and TVOC together. Readings outside your chosen range pulse pale yellow.

<p align="center"><img src="docs/demos/en-co2.gif" width="640" alt="The view zooms from all six readings to CO₂. Once centered, the 1280 ppm reading pulses pale yellow before the view pulls back." /></p>

**Explore trends from the menu bar.** Click a reading and move along the chart to inspect a particular moment. Switch between 24 hours, 7 days, 30 days, 6 months and all recorded history. To compare all six charts, click the grid button at the top right of the menu bar panel to open a standalone window.

<p align="center"><img src="docs/demos/en-air.gif" width="640" alt="Clicking PM2.5 opens a 24-hour chart on the left. Moving along the curve reveals a reading and its time." /></p>

## Network traffic

Check live upload and download speeds in **Traffic**. If your connection slows down, scroll to **Active Apps** to see what's using it.

<p align="center"><img src="docs/demos/en-traffic.png" width="580" alt="The menu bar Traffic panel shows current Wi-Fi download and upload speeds and a live graph." /></p>

## Keep just the tabs you use

If you mainly follow AI tasks and keep your Mac awake, you can show just **Quota** and **Awake**, with **Quota** first.

<p align="center"><img src="docs/demos/en-tabs.png" width="520" alt="Top Tabs with Quota first and Awake second. Air and Traffic are hidden. Each tab has a drag handle and a visibility switch." /></p>

All four tabs are visible by default in this order — Quota, Awake, Air and Traffic. The first time you open the menu bar panel, Skylight highlights the tab controls. In **Settings → Other → Top Tabs**, use the switches to hide or show tabs and drag the handles to reorder them. Keep at least one tab visible.

Hiding a tab leaves monitoring and background refresh running as configured. To turn a feature off, use the controls on its tab.

## Backup and restore

Moving to another Mac? Choose settings or history in **Settings → Other → Backup & Restore**. The footer shows the size of the selected history. Choose again on import. Only selected settings are replaced, and existing history takes precedence.

<details>
<summary>Preview the backup categories</summary>

<p align="center"><img src="docs/demos/en-backup.png" width="476" alt="Three settings groups and two history categories selected, totaling 6.0 MB of history." /></p>

History is opt-in. Select air readings, app traffic, sites and domains, or traffic alerts separately. Keep backups private. Files are unencrypted and can include device IDs, app names and visited domains. Credentials, chats, sensor connections, permissions, lid and lock policies stay on the original Mac.

</details>

<details>
<summary>Photos and window screenshots, including earlier versions with Chinese labels</summary>

<p align="center">
  <img src="docs/screenshots/photo-notch-liquid-glass.jpg" width="68%" alt="Air readings in the notch on a MacBook" />
  <img src="docs/screenshots/photo-menubar-popover.jpg" width="27%" alt="A menu bar panel and sensor chart on a Mac" />
</p>
<p align="center">
  <img src="docs/screenshots/v35-awake-expanded.jpg" width="48%" alt="Timer and lid settings in the standalone Awake window" />
  <img src="docs/screenshots/v35-frosted-chart.jpg" width="48%" alt="Hovering over a historical air quality reading" />
</p>

</details>

## Get started on Mac

Requires **macOS 13 or later**. The universal build runs on Apple silicon and Intel Macs.

1. Get the Universal ZIP from [GitHub Releases](https://github.com/W-H-Chen/Skylight/releases/latest). You can verify it against the SHA-256 checksum on the release page. Version 4.0 is ad hoc signed and has not been notarized by Apple.
2. Quit any previous version, unzip the archive and drag Skylight into Applications. Open the app.
3. Try the interactive tour on first launch or skip it. Replay it anytime in **Settings → About → Getting Started**.

<details>
<summary>Data and permissions</summary>

- Task progress and read status depend on when Codex updates its local records. Skylight doesn't keep a copy of conversations or send task text to quota tools.
- Online quota checks, background refresh and notifications are off by default. To stop checks for an account, turn off its switch. Hiding a tab preserves its refresh settings.
- Air and traffic history stay on your Mac. The IoTCloud MQTT password is kept in memory only.
- Live edge refraction in the Liquid Glass notch style requires Screen Recording access. Advanced safeguards against accidental Caps Lock and global shortcut presses require Accessibility access.

</details>

<details>
<summary>Build from source</summary>

The full build includes the Live Activities extension and requires the macOS 27.3 SDK or later.

```bash
git clone https://github.com/W-H-Chen/Skylight.git
cd Skylight
bash test.sh
SKYLIGHT_REGISTER=0 bash build.sh
bash verify-build.sh
```

</details>

Thanks to [Phicomm-IO](https://phicomm-io.github.io), [IoTCloud Community MQTT](https://github.com/phicomm-io/iotcloud-community-mqtt) and [IoTCloud](https://mqtt.fjrcn.cn/#/login) for the sensor integration.

## License

Skylight is a free, source-available macOS app. You are welcome to use it, study its code, share ideas and contribute improvements.

**You may**

- Use Skylight free of charge for personal use or internally within a business.
- View, study and modify the source code and create derivative works.
- Share and redistribute original or modified versions free of charge, provided you retain the original author credits and identify the source project.

**Without written permission from the original author, you may not**

- Sell Skylight or charge for downloads or distribution.
- Sell or charge for modified, repackaged or renamed versions.
- Turn Skylight or any derivative into paid or members-only software, or charge for access indirectly.
- Impersonate the original author or an official distribution channel to publish the software or profit from it.

**Official versions of Skylight are always free. If you paid for a copy, check its source carefully.** Download Skylight from the [official GitHub repository](https://github.com/W-H-Chen/Skylight).

## Disclaimer

The software is provided as is. The author and contributors make no express or implied warranties regarding security, stability, accuracy, compatibility or fitness for any purpose.

Please assess the risks before use. To the fullest extent permitted by applicable law, the author and contributors are not liable for any direct or indirect losses arising from using, modifying or being unable to use the software, including data loss, device damage, system malfunctions, account issues and financial losses.

Skylight is an independently developed third-party app. It is not affiliated with, authorized by or endorsed by the brands, manufacturers or service providers mentioned. All trademarks and other intellectual property belong to their respective owners.

[Read the full license and disclaimer](LICENSE)
