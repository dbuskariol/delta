#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_STRING_FILES=(
  "Sources/Delta/MenuBarStatusView.swift"
  "Sources/Delta/SoftwareUpdateController.swift"
  "Sources/DeltaCore/BackgroundBackupServicePresentation.swift"
  "Sources/DeltaCore/BackgroundSecretAccessHealth.swift"
  "Sources/DeltaCore/DiagnosticReport.swift"
  "Sources/DeltaCore/KeychainSecretStore.swift"
  "Sources/DeltaCore/LaunchAgentController.swift"
  "Sources/DeltaCore/SettingsSurfaceContract.swift"
)
while IFS= read -r -d '' file; do
  APP_STRING_FILES+=("$file")
done < <(/usr/bin/find "Sources/Delta/Views" "Sources/Delta/AppModel" -type f -name '*.swift' -print0 2>/dev/null)
if [[ -f "Sources/Delta/DeltaAppModel.swift" ]]; then
  APP_STRING_FILES+=("Sources/Delta/DeltaAppModel.swift")
fi

UI_STRING_VIOLATIONS="$(
  for file in "${APP_STRING_FILES[@]}"; do
    /usr/bin/perl -ne '
      my $visible = $_;
      $visible =~ s/\\\([^)]*\)//g;
      if ($visible =~ /"(?:[^"\\]|\\.)*(?:\b(?:Repositories|Repository|LaunchAgent)\b|SMAppServiceStatus|repository passwords?|repository secrets?|repository-secrets|\bLaunch Agent\b|\bbackground backups\b|\brestic work\b|backup\.example\.com\/repo|\/repo\b)(?:[^"\\]|\\.)*"/i) {
        print "$ARGV:$.:$_";
      }
    ' "$file"
  done
)"

if [[ -n "$UI_STRING_VIOLATIONS" ]]; then
  printf "%s" "$UI_STRING_VIOLATIONS"
  printf "User-facing app strings must use Delta product language: Destinations, Restore Points, Scheduled Backups, and Password Access.\n" >&2
  exit 1
fi

PRODUCT_LANGUAGE_FILES=(
  README.md
  docs
  Sources
  Packaging
  "Scripts/build-app.sh"
  "Scripts/generate-appcast.sh"
  "Scripts/install-app.sh"
  "Scripts/package-update.sh"
  "Scripts/verify-release.sh"
  "Scripts/verify-restic-surface.sh"
  "Scripts/verify-tools.sh"
)

if /opt/homebrew/bin/rg -n "repository-secrets|Delta repository secrets|Repair Keychain Access|com\\.delta\\.backup\\.secrets|Scheduled Helper|scheduled helper|Scheduled Backups helper|background secret|Background secret|background password access|background password-access|helper smoke checks" \
  "${PRODUCT_LANGUAGE_FILES[@]}" 2>/dev/null ||
  /usr/bin/grep -REn "repository-secrets|Delta repository secrets|Repair Keychain Access|com\\.delta\\.backup\\.secrets|Scheduled Helper|scheduled helper|Scheduled Backups helper|background secret|Background secret|background password access|background password-access|helper smoke checks" \
  "${PRODUCT_LANGUAGE_FILES[@]}" 2>/dev/null; then
  printf "Old repository, helper, or background-password wording is not allowed in product-facing surfaces.\n" >&2
  exit 1
fi

printf "Product language verified.\n"
