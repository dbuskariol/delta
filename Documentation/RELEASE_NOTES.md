# Delta 0.5.0

Delta 0.5.0 ensures unreachable, failed, or broken destinations can always be safely removed from Delta:

- **Unblocks removing failed or disconnected Time Machine destinations:** Removes the Catch-22 that disabled **Remove Destination** when an unreachable Time Machine disk still had a saved macOS destination entry, while preserving the full verified disconnect flow for healthy mounted disks and keeping remote backup data untouched.
- **Adds a native "Remove from Delta Anyway" fallback:** When automatic disconnect, permissions/helper preflight, or recovery-key retention cannot complete on a broken Time Machine destination, Delta presents the exact reason alongside **Remove from Delta Anyway** and **Open Time Machine Settings** actions so you are never trapped with a bad volume.
- **Hardens local cleanup ordering:** Deletes Delta's database configuration and reloads the storage service before reclaiming local cache files, surfacing any busy-file cleanup warning without leaving the bad destination stuck in Delta.

Requires macOS 26 or later. Install from the notarized DMG for drag-to-Applications setup; the signed/notarized ZIP is provided for Sparkle updates and manual installation.
