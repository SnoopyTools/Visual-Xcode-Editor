# Visual Xcode Editor — v0.1 development prototype

Native SwiftUI editor for iOS/iPadOS 17+. No third-party packages.

## Installation

GitHub Actions builds an unsigned physical-device IPA on pushes to main and publishes successful builds in Releases. Sign the IPA before sideloading. No simulator is required to use the editor on your phone.

## Features

- Import a Swift file or an extracted project folder from Files. Originals are preserved.
- Design: inspect, rename, duplicate, remove, reorder and insert recognized SwiftUI views.
- Source: edit the original Swift source in the working copy; undo and redo.
- Run: simulate supported state changes, button actions, text fields and toggles. No imported executable code is run.
- Export a ZIP containing the modified project and assets.

Open the built-in sample, select a button, disable its action, then switch to Run to test the change. Export the working copy before closing or changing projects.

## Limitations

This prototype is a lightweight tokenizer and preview interpreter, not an Xcode compiler or a full Swift AST. Complex/custom SwiftUI views, UIKit, storyboards, navigation, arbitrary code execution and full application compilation are not supported. Visual edits can produce invalid Swift; validate exported projects in Xcode. Workspace import excludes symlinks, .git, .build and DerivedData. Export is capped at approximately 250 MB. The iOS target must be verified on GitHub Actions and on a physical device.

## Build and test

Open VisualXcodeEditor.xcodeproj in Xcode or use the GitHub Actions workflow. Foundation-only tests:

    swiftc App/SourceEngine.swift App/Workspace.swift Tests/main.swift -o /tmp/visual-editor-tests
    /tmp/visual-editor-tests /tmp/visual-editor-test.zip
    unzip -t /tmp/visual-editor-test.zip
