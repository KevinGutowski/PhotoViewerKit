# Changelog

## 0.1.2 — 2026-12-04

- Fixed a stack overflow caused by reentrant scroll callbacks during gallery paging.

## 0.1.1 — 2026-12-04

- Added edge-swipe dismissal that works while loading and after failures.
- Added optional per-photo header subtitles; the count appears only by the filmstrip.
- Aligned a lone Share toolbar button to the trailing edge.
- Added native app-provided toolbar groups and overflow menus without duplicate sharing actions.
- Kept the filmstrip, count, and caption stationary when toolbar safe-area insets change.
- Keep the viewer closable while the opening image is loading or has failed.
- Show an error and Retry action when a page fails to load.
- Support local file URLs, base64 data URLs, and percent-encoded data URLs.
- Reuse primed images for filmstrip thumbnails and replace older primes.
- Add an async custom image loader with isolated caches.
- Add full-size image failure callbacks and an async, throwing prime overload.
- Add per-photo titles, captions, and accessibility labels through PhotoViewerItem.
- Add loaded-image sharing and custom activity items.
- Add PhotoViewerController for UIKit presentation.
- Use a transparent full-screen cover background and document modal animation setup.
- Document default loading, caching, and 0.x compatibility.

## 0.1.0

- SwiftUI image viewer with paging, zoom, and interactive dismissal.
- Synchronized filmstrip, source-image transitions, and customizable controls.
- VoiceOver, Dynamic Type, and Reduce Motion support.
