#!/bin/zsh
# Uploads the verified AIcademy 3.2 (8) archive to App Store Connect.
# Needs Xcode signed in: Xcode > Settings > Accounts (team P2HHS9CUR6).
set -euo pipefail
R="$HOME/StudyAI/artifacts/release3.2-build8"
for attempt in 1 2 3; do
  if xcodebuild -exportArchive -archivePath "$R/AIcademy-3.2-8.xcarchive" \
      -exportOptionsPlist "$R/upload-options.plist" -exportPath "$R/export" \
      -allowProvisioningUpdates > "$R/upload.log" 2>&1; then
    echo "Uploaded AIcademy 3.2 (8). It appears in App Store Connect after processing (~15 min)."; exit 0
  fi
  grep -q "Failed to Use Accounts" "$R/upload.log" && { echo "Xcode isn't signed in: Xcode > Settings > Accounts, then rerun." >&2; exit 1; }
  echo "Upload attempt $attempt failed; retrying…"; sleep 20
done
echo "Upload failed; see $R/upload.log" >&2; exit 1
