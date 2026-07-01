# MDE

MDE is a fast macOS Markdown editor focused on opening local Markdown files directly and keeping large documents responsive.

## Download

Download the latest macOS build from GitHub Releases:

https://github.com/ahnsick3k/mde/releases/latest

Unzip `MDE-1.0-macOS.zip`, move `MDE.app` to `/Applications`, then open Markdown files with MDE.

This public build is not Apple-notarized yet. If macOS blocks the first launch, right-click `MDE.app` and choose **Open**.

## Features

- Opens `.md`, `.markdown`, `.mdown`, `.mkd`, `.mkdn`, `.mdwn`, `.mdtxt`, `.rmd`, `.qmd`, and `.txt` files
- Registers as the default Markdown editor when installed as `/Applications/MDE.app`
- WYSIWYG, code, and split preview editor modes
- Fast Quick Open and workspace search
- Resizable outline panel with context menu controls
- Encoding-preserving saves with recovery backups

## Build

Requires macOS and Xcode.

```sh
xcodebuild -project mde.xcodeproj -scheme mde -configuration Release -destination 'platform=macOS' build
```

## QA

The repository includes a lightweight performance fixture:

```sh
swift scripts/qa_performance.swift
```
