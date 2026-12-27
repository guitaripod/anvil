# Anvil — iOS qBittorrent Client

## Stack
- Swift 6, UIKit, programmatic UI only
- iOS 17+
- Built with xtool + SwiftPM; needs an iOS Swift SDK (on the Mac)
- No Xcode, no Interface Builder, no storyboards, no xibs

## Architecture
- UIKit app with UIApplicationDelegate + UIWindowSceneDelegate
- Scene-based lifecycle (UISceneConfiguration)
- All UI is programmatic — no IB, no storyboards

## UIKit Rules — Modern APIs Only
- UIButton.Configuration for all buttons, never setTitle/setImage
- UIAction closures for all control events, never #selector/@objc target-action
- UICollectionView with compositional layout + diffable data source for all lists/grids
- UIContentConfiguration for cell content, never manual subview layout in cells (except TorrentRowContentView, which lays out by frame for scroll speed)
- No UITableView — use UICollectionView with list layout instead
- No #selector, no @objc unless strictly required by a system API with no alternative
- Prefer UIStackView for all multi-view layouts. Only use raw constraints when stack views can't express the layout (e.g., aspect ratio constraints, overlay positioning)

## Build & Deploy
- `xtool dev build` compiles; `xcodebuild test -scheme Anvil` runs the tests on a simulator
- At the end of each task, use the `/deploy` skill to install on the iPhone
- Bundle ID: com.guitaripod.anvil

## Backend
- qBittorrent Web API v2 (https://github.com/qbittorrent/qBittorrent/wiki/WebUI-API-(qBittorrent-5.0))
- Target server: qbittorrent-nox 5.x
- Auth: cookie session via POST /api/v2/auth/login (form: username, password). Cookie `QBT_SID_<port>` is held by the APIClient's ephemeral URLSession; sign in only after a 403
- The `Referer` header MUST match the WebUI base URL on login
- Login answers 204, a wrong password 401, a banned client 403
- v5+ uses `/torrents/stop` and `/torrents/start` (the legacy `pause`/`resume` endpoints return 404)
- Periodic refresh: GET /sync/maindata every 2s when foregrounded, from TorrentStore only
- Password stored in Keychain; base URL + username in UserDefaults

## Code Style
- No code comments
- No file headers
- No storyboards, no xibs, no Interface Builder
- Programmatic Auto Layout via NSLayoutConstraint or layout anchors
- async/await and structured concurrency for networking
- Observation framework over KVO/NotificationCenter where applicable

## Logging
- Never use `print()`
- Log through `AppLogger`, which writes OSLog and `Library/Logs/anvil.log`
