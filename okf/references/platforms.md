---
type: reference
title: Platforms
resource: https://github.com/SecondMouseAU/OCCTSwiftIO/blob/main/Package.swift
tags: [platforms, ios, macos, visionos, tvos, build, directory-watcher]
description: The platforms OCCTSwiftIO declares, the ones it builds for, why visionOS and tvOS are not among them, and what DirectoryWatcher has been compiled and run on.
timestamp: 2026-12-24
---

# Platforms

## Declared

`Package.swift` declares `.iOS(.v18)` and `.macOS(.v15)`. The versions match OCCTSwiftTools', so a
consumer of both has no floors to reconcile. They could in principle relax to OCCTSwift's (iOS 15.0,
macOS 12.0), since this package has no Viewport dependency, but the practical consumer set lives at
the Tools floor.

## What builds

`OCCTSwiftIO` and `MeshIO` build for macOS and iOS, and `OCCTSwiftIO` for the iOS Simulator (arm64).
The tests run on macOS only.

Built on 2026-12-24 (Xcode 27.3, a fresh resolve: OCCTSwift 4.1.0, OCCTSwiftPDF 0.5.0) with
`xcodebuild build -scheme <product> -destination 'generic/platform=iOS'`, after the visionOS
declaration was removed: both products succeed, and `swift build` does on macOS.
The same build of `OCCTSwiftIO` succeeded earlier that day on OCCTSwiftPDF 0.4.0
([#138](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/138)), so the PDF reader of 0.4.0 and of
0.5.0 is in the iOS build. CI builds and tests on macOS only; the iOS build is not a CI job.

## visionOS is not supported

It was declared, as `.visionOS(.v1)`, until 2026-12-24
([#139](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/139)). Neither product built for it as
declared, so no caller could have built this package for visionOS, and dropping the declaration
takes away nothing that worked.

Measured on 2026-12-24 (Xcode 27.3, a fresh resolve: OCCTSwift 4.1.0, OCCTSwiftPDF 0.5.0, SwiftGLTF
1.0.7) with `xcodebuild build -scheme <product> -destination 'generic/platform=visionOS'`, before
the declaration was removed:

| Product | Result |
| --- | --- |
| `OCCTSwiftIO` | BUILD FAILED, four errors, all "While building for visionOS, no library for this platform was found" in `OCCT.xcframework` (targets `OCCTSwiftIO-product`, `OCCTBridge`, `OCCTSwift-product`, `OCCTSwift`) |
| `MeshIO` | BUILD FAILED, one error: "The package product 'SwiftGLTF-product' requires minimum platform version 2.0 for the visionOS platform, but this target supports 1.0" |

`OCCT.xcframework`, as OCCTSwift 4.1.0 ships it (kernel `8.0.2-c2`), holds `ios-arm64`,
`ios-arm64-simulator` and `macos-arm64` and no other library, as 4.0.2's did. The build of
`OCCTSwiftIO` stops there, so it says nothing about whether OCCTSwiftPDF or the other readers compile
for visionOS as part of this package.

`MeshIO` does not link OCCT, and its failure was the declaration's own: SwiftGLTF 1.0.7 declares
visionOS 2.0, and `.visionOS(.v1)` put `MeshIO` below it. In a scratch copy that declared
`.visionOS(.v2)` and changed nothing else, `MeshIO` built for visionOS (BUILD SUCCEEDED, same day,
same versions). A package declares its platforms once for all its products, so that floor would
still have declared a visionOS that `OCCTSwiftIO` cannot build for, and it was not taken.

SwiftPM has no way to rule a platform out, so dropping visionOS means no longer declaring it, as for
tvOS below. Built again with the declaration gone (same day, same commands and versions):

| Product | Result |
| --- | --- |
| `OCCTSwiftIO` | BUILD FAILED, the same four errors: no visionOS library in `OCCT.xcframework` |
| `MeshIO` | BUILD SUCCEEDED: Xcode compiles `MeshIO` for visionOS 2.0 (`-target arm64-apple-xros2.0`) where the declaration held it at 1.0 |

So `MeshIO` now builds for visionOS with Xcode, as a side effect and not as a promise: nothing was
run there, no test target was built for it, CI does not build it, and a later SwiftGLTF or Xcode may
change it. The package does not support visionOS.

**What brings it back:** an `OCCT.xcframework` with a visionOS library, from OCCTSwift.
[OCCTSwift#978](https://github.com/SecondMouseAU/OCCTSwift/issues/978) is where the kernel
declaring visionOS with no library for it was reported. It was closed on 2026-08-20, and OCCTSwift
4.1.0 still declares visionOS and ships no library for it, so that issue does not track a
library, and no open issue that does was looked for. When one ships, declare `.visionOS(.v2)` or
later, not `.v1` (SwiftGLTF 1.0.7 needs 2.0), build both products with the command above, and
record the result here. Do not add `.visionOS` back to `platforms:` before then.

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
visionOS too, which says nothing about a build: the package stops before it, at OCCT. The gate stays
as it is: it follows where kqueue is, not which platforms the package declares.
