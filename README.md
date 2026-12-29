# MDE

MDE is a local Markdown editor for macOS 13 or later, built with SwiftUI and AppKit.

## Features

- Edit (WYSIWYG), Code, and Split (code and rendered preview) modes
- Quick Open (⌘P), workspace content search (⌘⇧F), and document find and replace (⌘F / ⌘⌥F)
- Heading outline, PDF and HTML export, and Focus Mode (⌘⇧M)
- Multiple workspace folders and document tabs, themes, and text zoom
- Encoding-preserving saves, recovery backups, and save error alerts
- Opens Markdown extensions and `.txt` files directly

External change detection and Review are **in development**.

## Download

Builds are available from [GitHub Releases](https://github.com/ahnsick3k/mde/releases). Signing and notarization depend on the release; check the release notes. Unsigned or unnotarized builds may be blocked by macOS.

## Build and test

Requires macOS, Xcode, and XcodeGen. From the repository root:

```sh
./scripts/build.sh
./scripts/test.sh
swift scripts/qa_performance.swift
```

The build and test scripts generate the Xcode project first. See [INDEX.md](INDEX.md) for the code map and [docs/USAGE_LOG.md](docs/USAGE_LOG.md) for the seven-day usage template.

## Signing and notarization

On macOS, build `MDE.app`, install a Developer ID Application certificate with its private key in an unlocked keychain, and set `DEVELOPER_ID_APPLICATION` to its signing identity, `APPLE_ID` to the Apple account, `APPLE_TEAM_ID` to the team ID, and `APPLE_APP_SPECIFIC_PASSWORD` to an app-specific password. Then run:

```sh
./scripts/notarize.sh /path/to/MDE.app
```

The script signs the app with the hardened runtime, submits a temporary ZIP to Apple, waits for acceptance, and staples and validates the ticket on the app. It modifies the supplied app in place. Tag pushes run the release workflow; configure all six repository secrets `DEVELOPER_ID_CERTIFICATE_BASE64` (base64-encoded .p12), `DEVELOPER_ID_CERTIFICATE_PASSWORD`, `DEVELOPER_ID_APPLICATION`, `APPLE_ID`, `APPLE_TEAM_ID`, and `APPLE_APP_SPECIFIC_PASSWORD` to enable signing and notarization. With none configured, the workflow uploads an unsigned build; partial configuration fails the job. The workflow uploads an Actions artifact and does not publish a GitHub Release.
