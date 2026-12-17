<p align="center">
  <img src="icon-1024.png" width="120" alt="AppList Export app icon">
</p>

<h1 align="center">AppList Export</h1>

<p align="center">List every installed app with its bundle ID | export the list to a text file | SwiftUI and Liquid Glass.</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-iOS%2017%2B-1E6FDB" alt="Platform: iOS 17+">
  <a href="https://github.com/c12n/applist-export/releases/latest"><img src="https://img.shields.io/github/v/release/c12n/applist-export?label=Latest%20release&color=1E6FDB" alt="Latest release"></a>
  <a href="https://github.com/c12n/applist-export/releases"><img src="https://img.shields.io/github/downloads/c12n/applist-export/total?label=Downloads&color=1E6FDB" alt="Downloads"></a>
  <img src="https://img.shields.io/github/license/c12n/applist-export?color=1E6FDB" alt="License: MIT">
</p>

<p align="center">
  📥 <a href="https://github.com/c12n/applist-export/releases/latest"><b>Download v1.0.1</b></a> | 🧭 <a href="#-how-it-works"><b>How it works</b></a> | ❓ <a href="#-faq"><b>FAQ</b></a> | 🐛 <a href="https://github.com/c12n/applist-export/issues"><b>Report an issue</b></a>
</p>

`v1.0.1` | Enumeration fix | private entitlements for the LaunchServices app list, a Diagnostics screen that shows exactly where enumeration stops, and a URL scheme fallback that detects well known apps when the full list is blocked. Liquid Glass styling on iOS 26 and later, material fallback before that.

---

## 🌟 Features

| **Installed app list**<br>Every user app on the device, with its name and bundle ID on each row. System apps are filtered out. | **Search and sort**<br>Search by app name or bundle ID. Sort by name A to Z, name Z to A, or bundle ID. |
| :--- | :--- |
| **Export to text file**<br>One tap writes a `.txt` file, one line per app in the form `App Name \| com.example.bundleid`, with a header showing the count and date. The share sheet opens right away. | **Copy to clipboard**<br>The same list, copied as plain text for pasting into notes, messages, or a spreadsheet. |
| **Files app visible**<br>Exports land in Documents and show up in the Files app under On My iPhone, so past exports stay easy to find. | **Count at a glance**<br>The list header shows how many apps match your search out of the total installed. |

---

## 🧭 How It Works

iOS has no public API for listing installed apps, so AppList Export loads the private `LSApplicationWorkspace` class dynamically at runtime and asks it for all installed applications, keeping only the ones marked as user apps. No private headers are linked into the binary.

Since iOS 11 that enumeration is entitlement gated: inside a plain sandbox it returns an empty list. The app therefore ships with private entitlements (`com.apple.private.coreservices.canuseprivateapplibrary` and `com.apple.lsapplicationworkspace.rebuildappdatabases`, plus `get-task-allow`) embedded in the IPA signature. **Your signer must preserve entitlements** for the full list to work. Feather can preserve them. AltStore, SideStore, and Sideloadly generally replace entitlements with the ones from your provisioning profile, which strips these and leaves the full list blocked.

When the full list is blocked, two things still work. The Diagnostics screen (stethoscope button) shows each enumeration step, the raw counts, and whether the entitlements survived signing, and it can be copied as text. And a URL scheme probe checks a bundled database of well known apps and lists the ones that answer, clearly labeled as a partial list.

That also means this app is **not App Store safe**. Apple rejects apps that use private APIs, so AppList Export is meant for sideloading only. If the private API cannot be reached, for example in the Simulator, the app shows an explanation instead of a list.

There are no accounts, no analytics, and no tracking. The list never leaves the device unless you export or copy it yourself.

---

## 📋 Requirements

- An iPhone or iPad on iOS 17 or later (Liquid Glass styling on iOS 26 and later)
- A sideloading tool (Feather, AltStore, SideStore, or Sideloadly) or a Mac with Xcode to install

---

## 🚀 Installation

1. Download the `.ipa` from the [latest release](https://github.com/c12n/applist-export/releases/latest). It is unsigned, so sign it with your own certificate in your sideloading tool.
2. Install it, open AppList Export, and tap Export.

### Building from source

Open `AppListExport.xcodeproj` in Xcode, pick your signing team, and build. The app target is `AppListExport` (bundle `com.c12n.applistexport`), iOS 17+, no dependencies.

---

## ❓ FAQ

**Why is the full list empty?**
The installed app list comes from a private system API that iOS gates behind private entitlements. If your signer stripped the entitlements embedded in the IPA, enumeration returns nothing. Open Diagnostics: if it says the CoreServices entitlement is absent, re-sign with a tool that preserves entitlements, such as Feather. The URL scheme section still lists detected well known apps either way.

**What does the exported file look like?**
A header line with the app count and date, then one line per app: `App Name | com.example.bundleid`, sorted by name.

**Does it include system apps?**
No. Only user apps are listed, so built in Apple apps do not appear.

**Can this go on the App Store?**
No. It uses a private API, which Apple does not allow. Sideloading only.

---

## ⚖️ License

MIT, see [LICENSE](LICENSE). Copyright (c) 2026 c12n Apps.
