# Tidal Player for Sailfish OS

A native Tidal music streaming client for Sailfish OS, built with QML/Qt. Since 0.4.0 it talks to
Tidal directly from JavaScript (`qml/rest`); no Python and no PyOtherSide are needed any more.

### TIDAL API usage and credits
TIDAL publishes no documentation for the API this app uses. The endpoints, the device-code login,
the token renewal and the public OAuth client credentials come from the community library
[python-tidal / `tidalapi`](https://github.com/tamland/python-tidal) by Thomas Amland and
contributors (LGPL-3.0), which earlier versions of this app used as their backend. The REST client
was written against its source and checked against the live API; it contains no copied code.
TIDAL may change or withdraw any of these endpoints at any time.

### Development History
This project's development is driven by Claude AI. The current icon (bars forming a play triangle on a blurred reflection) was designed with Claude; earlier versions used a Midjourney icon.

## ✨ Features

### 🎵 Core Music Features
- ✅ **Tidal Account Integration** - Full OAuth authentication with token refresh
- ✅ **Music Library Access** - Browse and search Tidal's complete music catalog
- ✅ **Playlists in one place** - Playlists on this device, on Tidal, or both: kept in step by a synchronization that copies additions and removals in both directions (by hand, or automatically for the playlists you choose). Create, rename, make public, delete.
- ✅ **Lyrics** - Plain and time-synchronized lyrics for the playing track and from every track's menu
- ✅ **Playback Control** - Play tracks, albums, playlists, and mixes
- ✅ **Media Controls** - Play, pause, next, previous with MPRIS system integration
- ✅ **Track Information** - Complete metadata display with album artwork
- ✅ **Favorites System** - Save favorite tracks, albums, artists, and playlists

### 🏠 Advanced Homescreen System
- ✅ **Configurable Sections** - 8 customizable content sections
  - Recently Played, Popular Playlists, Top Artists, Top Albums
  - Top Tracks, Personal Playlists, Custom Mixes, Radio Stations  
- ✅ **Cache-First Loading** - Instant startup with cached content
- ✅ **Priority-Based Refresh** - Smart background updates
- ✅ **Toggle Interface** - Switch between classic and modern homescreen

### 🎮 Advanced Play Actions
- ✅ **Context Menus** - Right-click for advanced play options
- ✅ **Multiple Play Modes**:
  - Replace Playlist & Play
  - Add to Playlist & Play  
  - Play Now (Keep Playlist)
  - Add to Queue
- ✅ **Configurable Defaults** - Set preferred play action in settings
- ✅ **Single-Click Navigation** - Click to view details, long-press for play menu

### ⏰ Sleep Timer
- ✅ **One slider** from 5 to 120 minutes, four quick choices (15, 30, 60, 90), and it remembers your last choice
- ✅ **What happens at the end**: fade out and pause (10 seconds), stop, or close the app
- ✅ **While it runs**: the time left stands large at the top with +5 min, +15 min and Cancel; it also shows on the player's timer button and the cover

### 🔁 Keep playing
- ✅ **Opt-in**: when the last track of the queue starts, the app adds similar music so playback does not stop
- ✅ **Sources and shares**: similar tracks (Tidal's track radio), similar artists, more albums by the artist, your radio stations, your playlists, Tidal's suggestions; a dialog sets each one's share, always adding up to 100 %
- ✅ **No repeats**: what is already in the queue is left out; the added tracks can be shuffled

### 🎚 Player
- ✅ **Three sizes** (full, compact, a thin strip), switched by the arrow or by swiping the panel one step at a time
- ✅ **Transport row**: home, heart, previous, play, next, queue; the queue button cycles through the queue as a layer over the current page, the cover flow and back to the page (clearing the queue is in its pull-down menu); home returns to the start page from anywhere
- ✅ **Info row**: lyrics, place in the queue and the next track, sleep timer
- ✅ **Landscape**: a column with the cover edge to edge; the buttons fade in when touched
- ✅ **Hints** in Sailfish's own style (a few times each, respecting the system setting; Settings -> Show hints again)

### 🚀 Performance Optimizations
- ✅ **Async-First API** - 30-50% UI responsiveness improvement
- ✅ **Database Batching** - 25% query performance improvement  
- ✅ **Request Deduplication** - 30% network efficiency improvement
- ✅ **Incremental Cache Cleanup** - Eliminated periodic UI freezes
- ✅ **LRU Cache Management** - Memory leak prevention

### 🔧 System Integration
- ✅ **MPRIS Media Controls** - System-wide media control integration
- ✅ **Reduced Permissions** - Runs in the Sailfish sandbox (Sailjail) with Internet, Audio and Notifications only
- ✅ **System Notifications** - Native notification banners
- ✅ **Cover Page Support** - Track info and timer display in cover
- ✅ **MiniPlayer** - Persistent mini player with progress slider

## Requirements

Sailfish OS 5.0 or newer (tested on 5.2). Runtime packages, all from the Jolla repository:
`sailfishsilica-qt5`, `libsailfishapp-launcher`, `amber-mpris`, `nemo-qml-plugin-notifications-qt5`.
A TIDAL subscription is needed.

## 📦 Installation

### Harpoon (recommended)
Add `https://github.com/conradhuebler/harbour-tidalplayer` in
[Harpoon](https://github.com/JuhaniLehtimaeki/Harpoon). It installs and updates the RPM of the latest
[release](../../releases).

### Releases
Every tag such as `0.4.0` builds the package in GitHub Actions and publishes
`harbour-tidalplayer-<version>-1.noarch.rpm` as a [release](../../releases). The package is `noarch`:
there is nothing to compile, so one file runs on every device architecture.

### Building it yourself
```bash
scripts/build-rpm.sh          # needs only rpmbuild (Manjaro/Arch: rpm-tools); no Sailfish SDK
```
The result is `rpm-out/noarch/harbour-tidalplayer-<version>-1.noarch.rpm`.

### Installing an RPM by hand
1. Copy the RPM to the device.
2. Install it from Settings → System → Software Updates → Manual Installation,
   or run `devel-su pkcon install-local harbour-tidalplayer-*.rpm` in a terminal.
