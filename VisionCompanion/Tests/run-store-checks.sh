#!/bin/bash
set -euo pipefail

task_root="$(cd -- "$(dirname -- "$0")/../.." && pwd)"
task_build_dir="$(mktemp -d "${TMPDIR:-/tmp}/study-spatial-store.XXXXXX")"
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
  "$task_root/VisionCompanion/App/StudySpaceModel.swift" \
  "$task_root/VisionCompanion/Tests/SpatialLibraryStoreChecks.swift" \
  -o "$task_build_dir/SpatialLibraryStoreChecks"

"$task_build_dir/SpatialLibraryStoreChecks"
