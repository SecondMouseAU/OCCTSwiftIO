---
type: reference
title: Platforms
resource: https://github.com/SecondMouseAU/OCCTSwiftIO/blob/main/Package.swift
tags: [platforms, ios, macos, visionos, build, directory-watcher]
description: The platforms OCCTSwiftIO declares, the ones it builds for, and what DirectoryWatcher has been compiled and run on.
timestamp: 2026-12-24
---

# Platforms

## Declared

`Package.swift` declares `.iOS(.v18)`, `.macOS(.v15)` and `.visionOS(.v1)`. The versions match
OCCTSwiftTools', so a consumer of both has no floors to reconcile. They could in principle relax to
OCCTSwift's (iOS 15.0, macOS 12.0), since this package has no Viewport dependency, but the practical
consumer set lives at the Tools floor.

## What builds

`OCCTSwiftIO` builds for macOS, iOS and the iOS Simulator (arm64). The tests run on macOS only.

**visionOS is declared and `OCCTSwiftIO` does not build for it.** `OCCT.xcframework`, as OCCTSwift
4.0.2 ships it (4.0.1 too: the same kernel), holds `ios-arm64`, `ios-arm64-simulator` and `macos-arm64` and no other library.

Built again on 2026-12-24 (Xcode 27.3, a fresh resolve: OCCTSwift 4.1.0, OCCTSwiftPDF 0.4.0) for
[#138](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/138), with
`xcodebuild build -scheme OCCTSwiftIO -destination 'generic/platform=<platform>'`: iOS succeeds,
and visionOS fails as before, with "no library for this platform was found" in `OCCT.xcframework`
and no other error. So the PDF reader of 0.4.0 is in the iOS build, and this package says nothing
about it on visionOS: the build stops at OCCT. The iOS build was run again the same day when
the floor of OCCTSwiftPDF went to 0.5.0 (resolved: OCCTSwift 4.1.0, OCCTSwiftPDF 0.5.0) and
succeeds; visionOS was not built again. CI builds and tests on macOS only; neither of these
builds is a CI job.

## tvOS is not supported

It was declared until 2026-12-09 and dropped as not needed. Neither product built for it then (Xcode
27.2): `OCCTSwiftIO` stops at OCCT's xcframework, which has no tvOS library, and `MeshIO` in
SwiftGLTF 1.0.7, which uses RealityKit API that needs tvOS 26.0 or is not available on tvOS at all.

SwiftPM has no way to rule a platform out, so dropping tvOS means no longer declaring it. That does not
change how the package is built: with Xcode 27.2 its tvOS deployment target is still 18.0, following
the iOS one. Do not add `.tvOS` back to `platforms:`.

## DirectoryWatcher

The file is gated `#if canImport(Darwin)` ([#98](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/98)):
kqueue and `DispatchSource` file-system objects are Darwin's, not the Mac's. It was `#if os(macOS)`,
which left iOS without the type. Compiled for the iOS Simulator SDK, the library and the test target
(arm64), and never run on iOS: no simulator runtime was installed, and an app's sandboxed container is
the only place it would watch there. The tests are gated the same way, but for the `/dev/fd`
descriptor-leak test, which is `#if os(macOS)`, and run on macOS only, as CI does. The gate admits
visionOS too, which says nothing about a build: the package stops before it, at OCCT.
