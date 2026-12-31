#!/bin/bash
# 앱을 빌드해서 응용 프로그램 폴더에 넣고 실행한다.   사용법: bash build.sh
set -euo pipefail
cd "$(dirname "$0")"

if ! xcrun --find swift >/dev/null 2>&1; then
  echo "Apple 명령줄 도구가 필요합니다. 설치 창이 뜨면 설치를 마친 뒤 다시 실행하세요."
  xcode-select --install || true
  exit 1
fi

echo "빌드하는 중입니다."
swift build -c release --product TodayMemo
bin="$(swift build -c release --product TodayMemo --show-bin-path)/TodayMemo"

name="오늘 할 일.app"
app="build/$name"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/TodayMemo"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
xattr -cr "$app"
codesign --force --sign - "$app"          # 이 맥에서 쓰는 용도의 서명

dest="/Applications"
if [ ! -w "$dest" ]; then dest="$HOME/Applications"; mkdir -p "$dest"; fi
if pgrep -x TodayMemo >/dev/null; then pkill -x TodayMemo; sleep 1; fi
rm -rf "${dest:?}/$name"
cp -R "$app" "$dest/"
open "$dest/$name"
echo "설치했습니다: $dest/$name"
echo "메뉴바의 체크 아이콘이나 ⌥⇧T로 열고 닫습니다."
