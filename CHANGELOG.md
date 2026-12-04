# Changelog

## 0.1.4 — 2026-12-04

- Fix photo cropping when a paging swipe changes direction downward while fully zoomed out.
- Fade the caption and photo count together with the filmstrip during interactive dismissal.

## 0.1.3 — 2026-12-04

- Fix a SwiftUI full-screen cover freeze caused by repeatedly replacing unchanged header and toolbar configuration.
- Add editable Photos, navigation-bar, and minimal layout presets.
- Allow built-in and custom actions in either navigation group or any bottom-toolbar position, without automatic Share insertion in explicit layouts.
- Add title/subtitle font and color controls, with Dynamic Type scaling.
- Add custom title views and full overlay controllers, with reusable viewer actions and accessory spacing.
- Add demo examples for top-right Share, typography, custom bar order, and custom overlays.
- Place Share at the top right in demos except the Photos-style toolbar examples.
- Move the footer down when there are no bottom controls and update the Minimal controls screenshot.
- Collapse missing footer accessories: omit the filmstrip and count for single images, and remove spacing for hidden or empty captions.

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
