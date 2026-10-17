#!/bin/bash
set -euo pipefail

task_root="$(cd -- "$(dirname -- "$0")/../.." && pwd)"
task_build_dir="$(mktemp -d "${TMPDIR:-/tmp}/anatomy-state-checks.XXXXXX")"
trap 'rm -rf -- "$task_build_dir"' EXIT
task_arch="$(uname -m)"

xcrun swiftc -parse-as-library -swift-version 5 -target "${task_arch}-apple-macosx14.0" \
  -module-name StudySpatialCore -emit-library -emit-module \
  -emit-module-path "$task_build_dir/StudySpatialCore.swiftmodule" \
  "$task_root"/Packages/StudySpatialCore/Sources/StudySpatialCore/*.swift \
  -o "$task_build_dir/libStudySpatialCore.dylib"

xcrun swiftc -parse-as-library -swift-version 5 -target "${task_arch}-apple-macosx14.0" \
  -I "$task_build_dir" -L "$task_build_dir" -lStudySpatialCore \
  -Xlinker -rpath -Xlinker "$task_build_dir" \
  "$task_root/VisionCompanion/App/AnatomyState.swift" \
  "$task_root/VisionCompanion/Tests/AnatomyStateChecks.swift" \
  -o "$task_build_dir/AnatomyStateChecks"

"$task_build_dir/AnatomyStateChecks"
