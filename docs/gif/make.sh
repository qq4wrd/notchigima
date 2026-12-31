#!/bin/bash
# README의 그림을 다시 만들어 docs/images에 둔다.
# 앱의 실제 코드로 화면 밖에서 그린다. 화면을 녹화하지 않고, 쓰고 있는 앱과 기록도 건드리지 않는다.
#
#   bash docs/gif/make.sh             모두
#   bash docs/gif/make.sh ad write    고른 것만 (ad notch write window days stills)
#
# 확인용 그림(장면을 모아 놓은 것)은 build/gif에 남는다.
set -euo pipefail
cd "$(dirname "$0")/../.."
[ $# -gt 0 ] || set -- ad notch write window days stills

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/app" docs/images build/gif

echo "그림 도구를 빌드하는 중..."
# 앱 코드의 사본에서 private을 뗀다. 그래야 도구가 창 안의 버튼을 누르고 글을 적을 수 있다. App.swift(시작하는 곳)는 뺀다.
cp Sources/MemoCore/*.swift Sources/TodayMemo/*.swift "$tmp/app/"
rm "$tmp/app/App.swift"
sed -i '' -E -e '/^import MemoCore$/d' -e 's/(file)?private(\(set\))? //g' "$tmp"/app/*.swift
swiftc -swift-version 5 -O -enable-testing -parse-as-library -static -emit-library -o "$tmp/libMemoApp.a" \
    -emit-module -emit-module-path "$tmp/MemoApp.swiftmodule" -module-name MemoApp "$tmp"/app/*.swift
swiftc -swift-version 5 -O -I "$tmp" -L "$tmp" -lMemoApp docs/gif/*.swift -o "$tmp/maker"

echo "그리는 중..."
# 장면마다 따로 실행한다. 설정이 섞이지 않게 이름을 다르게 둔다.
pids=()
for scene in "$@"; do
    cp "$tmp/maker" "$tmp/memo-gif-$scene"
    "$tmp/memo-gif-$scene" "$scene" docs/images build/gif &
    pids+=($!)
done
bad=0
for pid in "${pids[@]}"; do wait "$pid" || bad=1; done
for scene in "$@"; do rm -f "$HOME/Library/Preferences/memo-gif-$scene.plist"; done          # 도구가 남긴 빈 설정 파일
[ $bad -eq 0 ] || { echo "만들지 못한 그림이 있습니다."; exit 1; }
echo "완료: docs/images"
