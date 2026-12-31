#!/bin/bash
# bash build.sh        빌드해서 응용 프로그램 폴더에 넣고 실행한다
# bash build.sh dmg    나눠 줄 build/Notchigima.dmg를 만든다 (이 맥에는 설치하지 않는다)
set -euo pipefail
cd "$(dirname "$0")"
mode="${1:-install}"

if ! xcrun --find swift >/dev/null 2>&1; then
  echo "Apple 명령줄 도구가 필요합니다. 설치 창이 뜨면 설치를 마친 뒤 다시 실행하세요."
  xcode-select --install || true
  exit 1
fi

name="$(plutil -extract CFBundleDisplayName raw Resources/Info.plist)"
app="build/$name.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
bin="$app/Contents/MacOS/TodayMemo"

echo "빌드하는 중입니다."
if [ "$mode" = dmg ]; then
  # Apple Silicon과 Intel 맥에서 모두 열리게 두 벌을 만들어 합친다
  jobs=()
  for a in arm64 x86_64; do swift build -c release --product TodayMemo --arch $a --scratch-path ".build/$a" & jobs+=($!); done
  for j in "${jobs[@]}"; do wait "$j"; done
  lipo -create .build/{arm64,x86_64}/release/TodayMemo -output "$bin"
  strip -x "$bin"
else
  swift build -c release --product TodayMemo
  cp "$(swift build -c release --product TodayMemo --show-bin-path)/TodayMemo" "$bin"
fi
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
xattr -cr "$app"
# Apple 개발자 계정이 없어도 되는 서명. 받은 맥에서는 처음 열 때 한 번 허락해야 한다.
# 같은 앱인지 확인하는 조건을 ID로 적는다. 적지 않으면 빌드마다 달라져서, 나중에 이름이나 위치가 바뀌었을 때 로그인할 때 열기를 등록하지 못한다.
codesign --force --sign - --requirements "=designated => identifier \"$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)\"" "$app"

if [ "$mode" = dmg ]; then
  [ -x build/venv/bin/dmgbuild ] || { python3 -m venv build/venv; build/venv/bin/pip install -q --disable-pip-version-check --require-hashes --only-binary :all: -r Resources/dmg/requirements.txt; }
  build/venv/bin/dmgbuild -s Resources/dmg/settings.py -D app="$app" "$name" build/Notchigima.dmg
  echo "만들었습니다: build/Notchigima.dmg"
  exit
fi

dest="/Applications"
if [ ! -w "$dest" ]; then dest="$HOME/Applications"; mkdir -p "$dest"; fi
if pgrep -x TodayMemo >/dev/null; then pkill -x TodayMemo; sleep 1; fi
rm -rf "${dest:?}/$name.app"
cp -R "$app" "$dest/"
open "$dest/$name.app"
echo "설치했습니다: $dest/$name.app"
echo "메뉴바의 체크 아이콘이나 ⌥⇧T(바꿔 두었으면 그 키)로 열고 닫습니다."
