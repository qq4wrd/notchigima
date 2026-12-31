#!/bin/bash
# Xcode 없이 아이폰 앱을 확인한다. 아이폰 코드를 이 맥에서 돌아가는 모양(Mac Catalyst)으로 빌드해서 편집기와 화면을 실제로 움직여 본다.
# 창은 숨긴 채로 띄우고 임시 폴더만 쓴다. 쓰고 있는 앱과 기록은 건드리지 않는다.
#
#   bash iPhone/Checks/run.sh              모두 확인 (40초 정도)
#   bash iPhone/Checks/run.sh editor       고른 것만 (editor undo desk launch)
#   bash iPhone/Checks/run.sh pictures     README의 아이폰 그림을 다시 만들어 docs/images에 둔다
#
# 여기서 확인할 수 없는 것: 서명과 설치, 실제 아이폰 자판, iCloud가 실제로 맞추는 것
set -euo pipefail
cd "$(dirname "$0")/../.."
[ $# -gt 0 ] || set -- editor undo desk launch

for f in iPhone/*.swift Sources/MemoCore/*.swift Sources/TodayMemo/{Look,Leaf}.swift; do
    grep -q "path = $(basename "$f");" iPhone/TodayMemo.xcodeproj/project.pbxproj || { echo "Xcode 프로젝트에 넣지 않은 파일: $f"; exit 1; }
done

tmp=$(mktemp -d)
id=app.todaymemo.checks.$$          # 한꺼번에 여러 번 돌려도 설정이 섞이지 않게
clean() { rm -rf "$tmp"; defaults delete $id 2>/dev/null || true; rm -rf "$HOME/Library/Preferences/$id.plist" "$HOME/Library/Saved Application State/$id~iosmac.savedState"; }
trap clean EXIT
app="$tmp/Checks.app"
mkdir -p "$tmp/src" "$tmp/out" "$app/Contents/MacOS"

echo "빌드하는 중..."
# 앱 코드의 사본에서 private을 떼고, 시작하는 곳은 이 도구의 것(main.swift)을 쓴다
cp iPhone/*.swift Sources/MemoCore/*.swift Sources/TodayMemo/{Look,Leaf}.swift "$tmp/src/"
sed -i '' -E -e '/^@main$/d' -e 's/(file)?private(\(set\))? //g' "$tmp"/src/*.swift
sdk=$(xcrun --sdk macosx --show-sdk-path)
ios="$sdk/System/iOSSupport"
swiftc -swift-version 5 -target "$(uname -m)-apple-ios17.0-macabi" -sdk "$sdk" \
    -Fsystem "$ios/System/Library/Frameworks" -I "$ios/usr/lib/swift" -L "$ios/usr/lib/swift" \
    -module-name Checks "$tmp"/src/*.swift iPhone/Checks/*.swift -o "$app/Contents/MacOS/Checks"
sed -e 's/\$(PRODUCT_NAME)/Checks/; s/\$(EXECUTABLE_NAME)/Checks/; s/\$(PRODUCT_MODULE_NAME)/Checks/; s/\$(PRODUCT_BUNDLE_PACKAGE_TYPE)/APPL/' \
    -e "s/\\\$(PRODUCT_BUNDLE_IDENTIFIER)/$id/; s/\\\$(MARKETING_VERSION)/1/; s/\\\$(CURRENT_PROJECT_VERSION)/1/" iPhone/Info.plist > "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :LSUIElement bool true' -c 'Add :UIDeviceFamily array' -c 'Add :UIDeviceFamily:0 integer 2' "$app/Contents/Info.plist"
codesign --force --sign - "$app" 2>/dev/null

echo "움직여 보는 중..."
for mode in "$@"; do
    mkdir -p "$tmp/$mode/home"
    open -g -j -n -W --env MODE="$mode" --env OUT="$tmp/out" --env TOP="$tmp/$mode" --env IMAGES="$PWD/docs/images" --env CFFIXED_USER_HOME="$tmp/$mode/home" "$app" &
done
wait
bad=0
for mode in "$@"; do
    cat "$tmp/out/$mode.log" 2>/dev/null || true
    grep -q ", 0개 실패$" "$tmp/out/$mode.log" 2>/dev/null || { echo "$mode: 끝까지 하지 못했거나 실패한 것이 있습니다."; bad=1; }
done
exit $bad
