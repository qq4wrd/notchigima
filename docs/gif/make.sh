#!/bin/bash
# README의 그림을 다시 만들어 docs/images에 둔다. DMG 창의 바탕(dmg)은 Resources/dmg에 둔다.
# 앱의 실제 코드로 화면 밖에서 그린다. 화면을 녹화하지 않고, 쓰고 있는 앱과 기록도 건드리지 않는다.
#
#   bash docs/gif/make.sh             모두
#   bash docs/gif/make.sh ad write    고른 것만 (ad notch write window days stills dmg)
#
# 확인용 그림(장면을 모아 놓은 것)은 build/gif에 남는다.
set -euo pipefail
cd "$(dirname "$0")/../.."
[ $# -gt 0 ] || set -- ad notch write window days stills dmg

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/app" docs/images build/gif

echo "그림 도구를 빌드하는 중..."
# 앱 코드의 사본을 쓴다. App.swift(시작하는 곳)는 빼고, 도구가 창 안의 버튼을 누르고 글을 적을 수 있게 private을 뗀다.
# 설정은 임시 폴더에 둔다. 이 맥의 설정은 읽지도 쓰지도 않는다.
cp Sources/MemoCore/*.swift Sources/TodayMemo/*.swift "$tmp/app/"
rm "$tmp/app/App.swift"
sed -i '' -E -e '/^import MemoCore$/d' -e 's/(file)?private(\(set\))? //g' -e 's/UserDefaults\.standard/UserDefaults.scratch/g' "$tmp"/app/*.swift
echo 'import Foundation; extension UserDefaults { static var scratch = standard }' > "$tmp/app/Scratch.swift"
swiftc -swift-version 5 -O -enable-testing -parse-as-library -static -emit-library -o "$tmp/libMemoApp.a" \
    -emit-module -emit-module-path "$tmp/MemoApp.swiftmodule" -module-name MemoApp "$tmp"/app/*.swift
swiftc -swift-version 5 -O -I "$tmp" -L "$tmp" -lMemoApp docs/gif/*.swift -o "$tmp/maker"

echo "그리는 중..."
pids=()
for scene in "$@"; do "$tmp/maker" "$scene" docs/images build/gif & pids+=($!); done
bad=0
for pid in "${pids[@]}"; do wait "$pid" || bad=1; done
[ $bad -eq 0 ] || { echo "만들지 못한 그림이 있습니다."; exit 1; }
echo "완료: docs/images"
