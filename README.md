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
  📥 <a href="https://github.com/c12n/applist-export/releases/latest"><b>Download v1.0.0</b></a> | 🧭 <a href="#-how-it-works"><b>How it works</b></a> | ❓ <a href="#-faq"><b>FAQ</b></a> | 🐛 <a href="https://github.com/c12n/applist-export/issues"><b>Report an issue</b></a>
</p>

`v1.0.0` | First release | searchable installed app list with bundle IDs, sorting, one tap export to a text file, and copy to clipboard. Liquid Glass styling on iOS 26 and later, material fallback before that.

---

## 🌟 Features

| **Installed app list**<br>Every user app on the device, with its name and bundle ID on each row. System apps are filtered out. | **Search and sort**<br>Search by app name or bundle ID. Sort by name A to Z, name Z to A, or bundle ID. |
| :--- | :--- |
| **Export to text file**<br>One tap writes a `.txt` file, one line per app in the form `App Name \| com.example.bundleid`, with a header showing the count and date. The share sheet opens right away. | **Copy to clipboard**<br>The same list, copied as plain text for pasting into notes, messages, or a spreadsheet. |
| **Files app visible**<br>Exports land in Documents and show up in the Files app under On My iPhone, so past exports stay easy to find. | **Count at a glance**<br>The list header shows how many apps match your search out of the total installed. |

---

## 🧭 How It Works

iOS has no public API for listing installed apps, so AppList Export loads the private `LSApplicationWorkspace` class dynamically at runtime and asks it for all installed applications, keeping only the ones marked as user apps. No private headers are linked into the binary.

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

**Why is the list empty?**
The installed app list comes from a private system API. It works in sideloaded builds on a real device, but not in the Simulator, and a future iOS update could block it. Tap Refresh first, then check that you installed the sideloaded build.

**What does the exported file look like?**
A header line with the app count and date, then one line per app: `App Name | com.example.bundleid`, sorted by name.

**Does it include system apps?**
No. Only user apps are listed, so built in Apple apps do not appear.

**Can this go on the App Store?**
No. It uses a private API, which Apple does not allow. Sideloading only.

---

## ⚖️ License

MIT, see [LICENSE](LICENSE). Copyright (c) 2026 c12n Apps.
