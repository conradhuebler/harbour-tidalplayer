# CLAUDE.md

Guidance for Claude Code (claude.ai/code) when working in this repository.

## Project Overview

Native Tidal Music Player for Sailfish OS. QML/Qt UI; the Tidal client is plain JavaScript (`qml/rest`), no Python.

## Very General Instructions for AI Coding

- Avoid flattery, compliments, or positive language. Be clear and concise. Do not use agreeable language to deceive.
- Default to short responses; only expand when the operator asks for detail.
- Do comprehensive verification before claiming completion.
- Show proof of completion, do not just assert it.
- Prioritize thoroughness over speed.
- If the operator corrects you, adapt for the rest of the task.
- No completion claim until zero remaining instances can be demonstrated.
- **Never commit until the operator has explicitly confirmed.** Stage changes, summarize the diff, wait.
- Do not use `git add -A` / `git add .`; name files explicitly.
- Keep commit messages short and concise — a single subject line; add a body only when context is genuinely useful.

## Build

```bash
scripts/build-rpm.sh               # noarch RPM without the SDK (needs rpmbuild, Manjaro: rpm-tools)
rpmbuild --define "_topdir $(pwd)/rpm" -ba rpm/harbour-tidalplayer.spec   # SDK / CI route
```

Nothing is compiled and there are no submodules. Runtime dependencies are declared in `rpm/harbour-tidalplayer.yaml` and mirrored in the `.spec`.

## Architecture

- `qml/rest/TidalRest.js` — Tidal REST client (plain ES5: Qt 5.6 on Sailfish has no ES6), one injectable HTTP function; endpoints and login follow python-tidal (LGPL-3.0, https://github.com/tamland/python-tidal) — credit it in docs
- `qml/rest/TidalBackendRest.qml` — wraps the client as signals + slots; Hi-Res is handed out as a `data:` DASH URL (GStreamer playbin3)
- `qml/rest/RestPython.qml` — `call()` / `setHandler()` surface the call sites were written for (they predate the Python removal, hence `pythonTidal`)
- `qml/components/TidalApi.qml` — bridge to the backend, signal handlers, request queue
- `qml/components/MediaHandler.qml` + `DualAudioManager.qml` — playback, MPRIS, optional crossfade/preload
- `qml/components/PlaylistManager.qml` + `PlaylistStorage.qml` — queue and persistence
- `qml/components/TidalCache.qml` — track/album/artist metadata cache (LocalStorage)
- `qml/pages/Personal.qml` — home page shell; central LocalStorage cache, exposes `cacheItem` / `loadSectionItems`
- `qml/pages/sections/` — one Column component per homescreen section; order driven by `homescreenSectionOrder` setting
- `qml/pages/HomescreenLayout.qml` — drag-to-reorder layout config (uses `Opal.DragDrop`, same pattern as `TrackList.qml`)
- `qml/pages/widgets/CoverArt.qml` — artwork tile: rounded corners, hairline edge,
  optional drop shadow (`elevation`) and mirrored reflection (`reflection`)
- `qml/pages/widgets/BlurBackdrop.qml` — the artwork blurred and dimmed behind headers
  and the player bar (`FastBlur` on a 128px decode)
- `qml/pages/widgets/DetailHeader.qml` — hero header (blurred backdrop + cover on its
  reflection); `TrackList.qml` shows it instead of the `PageHeader` when `headerImage` is set
- `qml/pages/widgets/CoverFlow.qml` — `PathView` cover flow; used full-screen by
  `qml/pages/QueueCoverFlowPage.qml` (play queue) and inline by `HomeSection.qml`
- `qml/pages/widgets/QueueOverlay.qml` — the play queue as a layer in `playerLayer`
  above the current page (not in `pageStack`), so the browse position is kept; shown
  by the player's queue button, the swipe-up gesture and the cover action, hidden by
  the queue button, the player's home button or any page change. It hides the page
  stack while shown (Silica has no page background colour). `FirstPage` has only the
  Home and Search tabs.
- Appearance settings: `artworkEffects`, `blurBackdrops`, `homeCoverFlow`
  (Settings → Appearance; keys `/artworkEffects`, `/blurBackdrops`, `/homeCoverFlow`)

## Player states

`MiniPlayer.playerState`: 2 = Normal (transport row, title and artist, progress slider,
info row with lyrics / queue position and next track / sleep timer), 1 = Mini (transport row
and title, progress as a hairline on the panel's bottom edge), 0 = Peek (only the chevron
strip). The chevron at the top toggles Normal <-> Mini and unfolds Peek to Normal. Swiping
the panel moves one step: down folds (Normal -> Mini -> Peek), up unfolds (Peek -> Mini ->
Normal) and from Normal shows the queue. Transport row: home, heart, previous, play (centred),
next, queue. There is deliberately no tap-anywhere gesture. Nothing writes `DockedPanel.open`
any more — "hide the player" means `playerState = 0`, which always leaves the chevron
reachable. `DockedPanel` writes `open` itself when dragged past its threshold —
`onOpenChanged` folds the panel to Peek and re-opens it, and a `Connections` on
`tidalApi.loginTrue` keeps driving `open` after that write has dropped the binding.

## Orientation

- **Only a `Page` rotates itself in Silica.** `content` (the ApplicationWindow's default
  parent, aliased as `contentItem`) and the `pageStack` inside it keep the screen's
  physical, unrotated geometry. A window-global panel parented there does not turn with
  the UI. `qml/harbour-tidalplayer.qml` therefore wraps the player in `playerLayer`,
  which mirrors the rotation and dimension swap a `Page` applies; because it is a child
  of `content` and declared after the page stack, the player still draws above the pages.
  (Silica's own answer, reparenting a `DockedPanel` to `_rotatingItem`, turns correctly
  but lands *below* the page stack.)
- `MiniPlayer` docks to the bottom in portrait and to the right edge (full height,
  with cover art) in landscape. `miniPlayerPanel.landscape` is the switch; it compares
  the width and height of its parent, `playerLayer`.
- A page reserves the player's space with `reservedBottom` / `reservedRight` instead of
  hand-tuned multiples of its height — both are 0 on the edge the player is not on and
  follow the open/close animation. `DockedPanel` has no `margin` property; the older
  `<panel>.margin` bindings in this repo silently evaluated to 0.
- Anything whose height derives from the page *width* (detail headers, home shelves)
  is capped against `pageStack.height`, otherwise it eats a landscape screen. Keep a
  lower bound as well: `pageStack` may not be sized yet at startup.
- `qml/harbour-tidalplayer.qml` — application window, global state, Nemo.Notifications, settings glue

Communication: the backend emits QML signals → `registerHandlers()` in `TidalApi.qml` re-emits them as the signals the pages use. QML cannot declare signals starting with an upper-case letter, so e.g. Python's `AlbumofArtist` is `albumofArtist`; `RestPython.setHandler` accepts both spellings.

## QML Conventions

- Mark new components `// Claude Generated`.
- Gate every `console.log` behind a debug-level check:
  `if (settings.debugLevel >= 1) console.log("Component: …")`
  Levels 0 / 1 / 2 / 3 = None / Normal / Informative / Verbose.
- Sailfish 4.6 ships Qt 5.6 — do not use `Qt.callLater`, `Qt.labs.settings`, or `String.prototype.contains`. Use `Timer`, `QtQuick.LocalStorage`, and `indexOf` / `includes` instead.
- Effects come from `QtGraphicalEffects 1.0` (Qt 5.6), not `QtQuick.Effects`. An item
  handed to an effect as `source`/`maskSource` needs `layer.enabled: true`, and it
  contributes its pixels but never its own `transform` — put the transform on a wrapper.
- `Matrix4x4` (the perspective term in the cover flow) needs at least `import QtQuick 2.3`;
  the plain `import QtQuick 2.0` used elsewhere in this repo does not expose it.
- Do not give a component a `default property alias`: the file's own children land in
  the alias target as well.
- An imperative write drops the property's binding for good. `miniPlayerPanel.open = false`
  used to kill `open: tidalApi.loginTrue`, and `progressSlider.visible = false` killed
  `visible: mediaController.duration > 0` — both left the UI in a state nothing could
  restore. Change what the binding reads (here: `playerState`) instead of the bound
  property itself.
- Effects on many items: `layer.enabled` + a `QtGraphicalEffects` mask costs a
  framebuffer per item (two, if the mask item is layered as well), and
  `Label { truncationMode: TruncationMode.Fade }` costs one more per overflowing
  label. On a screen full of covers that is dozens of render targets — do the
  effect in a single `ShaderEffect` pass sampling the `Image` directly instead
  (see `CoverArt.qml`), and prefer `TruncationMode.Elide` in list delegates.
- Silica's `Slider` keeps `Screen.width/8` of dead margin on each side
  (`leftMargin`/`rightMargin`, sized for a full-width settings slider). In a narrow
  container that is most of the groove — set both explicitly there.
- Maintain backward compatibility with older Sailfish releases where reasonable.
- Replace deprecated QML properties/methods when encountered.

## Important Files

- `harbour-tidalplayer.pro` — qmake build config (`sailfishapp_qml`, nothing is compiled)
- `rpm/harbour-tidalplayer.{spec,yaml}` — package metadata; keep `Requires` in sync between both
- `qml/harbour-tidalplayer.qml` — main window and global state
