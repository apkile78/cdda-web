# CDDA WebAssembly Build

This repository builds Cataclysm: Dark Days Ahead (CDDA) as a WebAssembly application and publishes it to GitHub Pages.

## Overview

- Graphical tiles interface and audio support
- English-only production build
- Emscripten WebAssembly output
- GitHub Actions build and GitHub Pages deployment
- Installable Progressive Web App (PWA) with offline support

## Quick start

1. Enable GitHub Pages in **Settings → Pages**, using the **gh-pages** branch and **/(root)**.
2. Push a supported CDDA release tag (the workflow listens for `0.*` and `0.*-build*`) or run **Actions → CDDA WebAssembly Build → Run workflow**.
3. Open `https://<username>.github.io/<repository-name>/`.

## Install and play offline

1. Open the deployed GitHub Pages URL in Chrome while online.
2. Wait for the game files to download and the service worker to finish installing.
3. Choose Chrome's **Install app** option from the address bar or browser menu.
4. Launch the installed app. After a successful first online load and complete precache, the application shell and required game files are available offline.

The service worker combines offline caching with the COOP/COEP response headers required for cross-origin isolation and SharedArrayBuffer/pthreads. It atomically precaches the core game files. If a required file cannot be cached, worker installation fails instead of leaving a partially offline app. New deployments use a new cache version and remove older CDDA caches on activation.

**Offline caveat:** the first visit and complete asset download must happen online. The game data file can be large, and browser storage quotas or cleared site data can affect offline availability. Saves continue to use browser storage (IndexedDB) on the GitHub Pages origin; installing the PWA does not migrate them elsewhere.

## Project structure

```
cdda-web/
├── .github/workflows/cdda-web.yml  # Build and deployment workflow
├── scripts/
│   ├── fetch_release.sh            # Downloads CDDA release
│   ├── build_web.sh                # Build and post-process web bundle
│   └── package_web.sh              # Validate and package Pages output
├── sw.js                           # Offline cache + cross-origin isolation worker
├── manifest.webmanifest             # PWA metadata
├── icon.png                        # 512×512 PWA icon
├── icon-192.png                    # 192×192 PWA icon
├── error-overlay.js                 # In-browser error overlay
├── coi-serviceworker.min.js         # Legacy file; no longer registered
└── README.md
```

CDDA's `prepare-web.sh` generates the deployed `index.html`; this repository does not maintain a root-level launcher.

## Local build

Install the Emscripten SDK version specified in `.github/workflows/cdda-web.yml`, then run:

```bash
./scripts/fetch_release.sh "0.I"
./scripts/build_web.sh
./scripts/package_web.sh
```

The PWA integration is additive; it does not change CDDA's compilation or WebAssembly build configuration.

## Troubleshooting

- Check the in-page error overlay and GitHub Actions logs if the game does not load.
- For offline launch, first visit online and allow service-worker installation and precaching to complete.
- If pthreads or SharedArrayBuffer are unavailable, verify that the page is controlled by the service worker and `crossOriginIsolated` is true.
- If Chrome does not offer installation, verify the deployed manifest, icon, service worker, and secure GitHub Pages origin.

## License

This build configuration is provided as-is. Cataclysm: Dark Days Ahead is licensed under CC BY-SA 3.0; see the official CDDA repository for details.
