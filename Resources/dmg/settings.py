# DMG를 열었을 때 보이는 창. build.sh dmg가 dmgbuild에 넘긴다.
import os.path
import unicodedata

app = defines["app"]  # noqa: F821 (dmgbuild가 넣어 준다)

files = [app]
symlinks = {"Applications": "/Applications"}

# 창의 왼쪽 위에서 잰 아이콘 자리. 바탕 그림(docs/gif/Dmg.swift)의 화살표와 맞춰 둔다.
# DMG 안에서는 한글 이름이 자모로 풀려 저장되므로, Finder가 자리를 찾도록 두 가지로 적는다.
icon_locations = {"Applications": (470, 164)}
for form in ("NFC", "NFD"):
    icon_locations[unicodedata.normalize(form, os.path.basename(app))] = (170, 164)

icon = "Resources/AppIcon.icns"
background = "Resources/dmg/background.png"  # 옆의 background@2x.png와 함께 쓰인다
window_rect = ((240, 180), (640, 430))
icon_size = 112
text_size = 13

format = "UDZO"
