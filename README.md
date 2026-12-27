# Anvil

A native iOS client for qBittorrent. UIKit only, no dependencies.

![Screenshots](screenshots.png)

## What it does

- Finds your server over Tailscale and connects by itself when it needs no password
- Live list with filters, categories, sorting and search, plus start, stop, force start, recheck, rename, move and delete
- File priorities, trackers, alternative speed limits
- Adds magnet links and `.torrent` files, including ones opened from other apps
- Polls only what changed (`sync/maindata`): on a 469-torrent server about 10 KB every 2 seconds instead of 970 KB

## Finding the server

Turn Tailscale on and open the app. It asks the machine names `qbittorrent`, `qbit`, `seedbox`, `nas`, `server`, `homeserver` and `arch` on ports 8080, 8090 and 8118. Anything else can be typed in.

To skip the password on your tailnet, add `100.64.0.0/10` under qBittorrent's Web UI option "Bypass authentication for clients in whitelisted IP subnets".

## Build

```bash
xtool dev build
xcodebuild test -scheme Anvil -destination 'platform=iOS Simulator,name=<a simulator>'
```

Server tests run when `TEST_RUNNER_ANVIL_TEST_SERVER` points at a throwaway qBittorrent with user `admin` and password `anvil-test`.

Screen costs on a 2000-torrent library are printed as `PERF` lines:

```bash
xcodebuild test -scheme Anvil -configuration Release ENABLE_TESTABILITY=YES -only-testing:AnvilTests/PerformanceTests -destination 'platform=iOS Simulator,name=<a simulator>'
```

`scripts/install-phone.sh` builds, signs and installs on a phone from a Mac; run it without variables to see what it needs.

## Layout

```
Sources/Anvil/
├── App/         Launch, scene, saved server
├── Networking/  APIClient, requests, maindata sync, server finder, keychain
├── Store/       The one polling loop every screen reads
├── Torrents/    List, filters, actions
├── Detail/      Torrent, files, trackers
├── Add/         Add torrent
├── Incoming/    Magnet links and .torrent files
├── Settings/    Setup and settings
├── Logging/     Size-capped diagnostics log
└── Shared/      Theme, formatting, small views
```
