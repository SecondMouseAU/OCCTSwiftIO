---
title: DirectoryWatcher
parent: API Reference
---

# DirectoryWatcher

`DirectoryWatcher` is a kqueue-backed watcher for a file or directory: it invokes a
caller-supplied closure when a create/modify event is observed. It is gated
`#if canImport(Darwin)` ([#98](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/98)) because
kqueue and `DispatchSource` file-system objects are Darwin's, so iOS has it as well as macOS. It was
macOS-only before that.

**What was checked on iOS.** The library and the test target compile for the iOS Simulator SDK
(arm64), and the library's object file holds the type. Nothing ran on iOS: no simulator runtime was
installed, and an app's sandboxed container is the only place a watcher there would see anything.
The tests compile there too, but the descriptor-leak test (it lists `/dev/fd`) is macOS-only, since
whether an app can list `/dev/fd` was not checked.
visionOS was not compiled, and the package no longer declares it
([#139](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/139)): the build stops at OCCT's
xcframework, which has no slice for it.

Ported from `OCCTSwiftViewport`'s `Examples/MetalDemo/Sources/OCCTSwiftMetalDemo/ScriptWatcher.swift`
demo-app code into a standalone public type with no Viewport dependency, so headless consumers
(OCCTMCP, OCCTSwiftInteraction) can react to a changed sidecar file without polling on a fixed
timer. Closes [#42](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/42).

## Topics

- [`DirectoryWatcher.init(url:queue:onChange:)`](#directorywatcheriniturlqueueonchange) · [`start()`](#start) · [`stop()`](#stop)

---

## `DirectoryWatcher.init(url:queue:onChange:)`

Creates a watcher for a file or directory. `url` may not exist yet.

```swift
public init(
    url: URL,
    queue: DispatchQueue = DispatchQueue(label: "com.secondmouseau.occtswiftio.directory-watcher"),
    onChange: @escaping ChangeHandler
)
```

- **Parameters:**
  - `url`: the file or directory to watch.
  - `queue`: the queue event handling runs on. Defaults to a private serial queue.
  - `onChange`: `() -> Void`, called when a relevant change is observed.

---

## `start()`

Begins watching.

```swift
public func start()
```

Safe to call on a path that does not exist yet: the watcher falls back to watching the nearest
existing ancestor directory, then switches to watching the target directly once it is created.
A second call while already started is a no-op.

When the watched path is a directory, dotfile entries (names starting with `.`) are ignored, so
a write-to-hidden-temp-name-then-rename-into-place sequence (`.incoming-x.json` renamed to
`x.json`) produces exactly one notification, for the final name.

---

## `stop()`

Stops watching and releases the kqueue file descriptor(s).

```swift
public func stop()
```

Safe to call more than once, and safe to call from `deinit` (which calls it automatically).

## Example

```swift
import OCCTSwiftIO

let watcher = DirectoryWatcher(url: outputDir) {
    reloadSceneFromDisk()
}
watcher.start()
// ...
watcher.stop()
```

`onChange` takes no arguments and fires on `queue`; a caller that needs to know what changed
re-inspects the watched path itself, rather than being told.
