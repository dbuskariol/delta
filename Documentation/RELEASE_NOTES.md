# Delta 0.4.3

Delta 0.4.3 resolves long-running backup stalls, upgrades bundled backup tools, and hardens Time Machine FSKit reliability:

- **Eliminates iCloud / FileProvider hydration stalls during Delta backups:** Passes restic's native macOS `--exclude-cloud-files` flag (APFS `SF_DATALESS`) so online-only iCloud Drive, Desktop & Documents, OneDrive, Google Drive, and Dropbox placeholders are skipped without triggering slow one-file-at-a-time cloud downloads.
- **Improves Delta backup throughput and defaults:** Enables `--exclude-caches` (`CACHEDIR.TAG`), raises `--read-concurrency` to `4`, and expands macOS default exclusions for Time Machine local snapshots, Spotlight/Biome/CloudDocs/FileProvider caches, and CoreSimulator caches.
- **Upgrades bundled tools:** Updates bundled `restic` to **0.20.0** and `rclone` to **1.76.0**.
- **Reduces SQLite and CPU overhead on long backups:** Throttles transient status persistence in SQLite while keeping live UI progress smooth and error/warning/summary audit trails immediate; hardens pipe EOF handling, descriptor cleanup, and tail-buffer memory compaction in `ResticRunner`.
- **Hardens Time Machine (FSKit) integration:** Prevents transient network blips during proactive lease renewal from permanently poisoning unexpired Time Machine mounts, eliminates redundant dirty-band disk reads on write, and ensures close-on-exec IPC sockets and descriptor cleanup in `DeltaTimeMachineFS`.

Requires macOS 26 or later. Install from the notarized DMG for drag-to-Applications setup; the signed/notarized ZIP is provided for Sparkle updates and manual installation.
