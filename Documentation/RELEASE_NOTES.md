# Delta 0.5.1

Delta 0.5.1 fixes scheduled background backups not running automatically under macOS Service Management:

- **Fixes scheduled backup agent execution:** Resolves the running executable via macOS's kernel-authoritative `_NSGetExecutablePath` instead of `argv[0]`, fixing `DeltaAgent` silently exiting with code `1` when spawned by `launchd` with a relative `BundleProgram` path from `/`.
- **Hardens executable resolution across Delta:** Applies the same `_NSGetExecutablePath` resolution to the secret bridge, bundled tool locator, and Keychain trusted-application path helpers, and adds explicit `OSLog`/`stderr` error reporting if the main binary cannot be located.

Requires macOS 26 or later. Install from the notarized DMG for drag-to-Applications setup; the signed/notarized ZIP is provided for Sparkle updates and manual installation.
