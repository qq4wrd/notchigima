# AGENTS.md

- AI 에이전트가 읽는 문서: 설치(맥, 아이폰), 업데이트, 빌드, 코드 수정
- 앱 사용법은 [README.md](README.md)

## 설치

- 조건
    - macOS 13 이상
    - Apple 명령줄 도구 (`xcode-select -p`로 확인)
        - 없으면 `build.sh`가 설치 창을 띄우고 종료 코드 1로 끝남
        - 사용자가 설치를 마친 뒤 `build.sh`를 다시 실행

```bash
git clone https://github.com/qq4wrd/todo-memo.git
cd todo-memo
bash build.sh
```

- `build.sh`가 하는 일
    1. `swift build -c release`
    2. `build/오늘 할 일.app` 생성, 이 맥에서 쓰는 용도로 서명
    3. 실행 중인 `TodayMemo` 종료
    4. `/Applications`에 덮어쓰기 (쓰기 권한이 없으면 `~/Applications`)
    5. 앱 실행
- 확인: `pgrep -x TodayMemo`가 프로세스 번호를 출력하면 성공
- 설치 후 사용자에게 알릴 것
    - 메모 창은 처음 실행할 때만 저절로 열림, 그다음부터는 메뉴바 체크 아이콘만 나타남
    - 여는 법: 아이콘 또는 `⌥⇧T`
    - 로그인할 때 자동 실행됨: 처음 실행할 때 등록, 이때 macOS가 로그인 항목 알림을 띄울 수 있음
    - 자동 실행 끄기: 아이콘 오른쪽 클릭 → **로그인할 때 열기** 체크 해제 (끈 것은 앱이 다시 켜지 않음)

## 업데이트

```bash
git pull
bash build.sh
```

- 받아 둔 폴더가 없으면 설치 순서를 그대로 다시 실행 (기존 앱을 덮어씀, 기록은 남음)
- 코드만 받아서는 앱이 바뀌지 않음, `build.sh`까지 실행해야 함
- 여러 맥에서 쓰면 모든 맥에서 실행해야 함
- 아이폰 앱은 아래의 `xcodebuild`와 `devicectl` 명령을 다시 실행

## 아이폰에 설치

- 이 절은 문서만 보고 적음, Xcode와 실제 아이폰으로는 아직 확인하지 못함: 다르면 이 파일을 고칠 것
- 조건
    - Xcode (명령줄 도구만으로는 안 됨)
        - 없으면 사용자가 App Store에서 설치, 한 번 열어서 약관 동의와 iOS 구성 요소 설치까지 마쳐야 함
    - iOS 17 이상
- 처음 한 번, 사용자가 직접 할 것
    1. Xcode → **Settings…** → **Accounts**에 Apple 계정 추가 (무료 계정도 됨)
    2. 같은 화면의 **Manage Certificates…** → **+** → **Apple Development**
    3. 아이폰을 케이블로 연결하고 **신뢰** 누르기
    4. 아이폰: **설정** → **개인정보 보호 및 보안** → **개발자 모드** 켜기 → 재시동 → 켜기
        - 이 항목은 아이폰을 맥에 연결한 뒤에야 나타남

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer                         # xcode-select가 명령줄 도구를 가리켜도 되게
security find-certificate -a -c "Apple Development" -p | openssl x509 -noout -subject   # OU의 열 글자가 팀 ID
xcrun devicectl list devices                                                            # 아이폰 이름

cd iPhone
xcodebuild -project TodayMemo.xcodeproj -scheme TodayMemo -configuration Release \
    -destination 'platform=iOS,name=아이폰_이름' -derivedDataPath build \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration DEVELOPMENT_TEAM=팀_ID build
xcrun devicectl device install app --device '아이폰_이름' build/Build/Products/Release-iphoneos/TodayMemo.app
```

- 아이폰은 잠금을 풀어 두기
- 이름으로 못 찾으면 `xcodebuild -project TodayMemo.xcodeproj -scheme TodayMemo -showdestinations`에 나오는 `id`를 `-destination 'id=…'`로 쓰기
- 명령으로 안 되면 Xcode에서: `iPhone/TodayMemo.xcodeproj` 열기 → 타깃 **TodayMemo** → **Signing & Capabilities** → **Team** 고르기 → 위쪽에서 아이폰 고르기 → ▶
- 팀 ID는 커밋하지 않음 (Xcode에서 Team을 고르면 `project.pbxproj`에 적힘)
- 처음 열 때 신뢰하지 않는 개발자라고 나오면: 아이폰의 **설정** → **일반** → **VPN 및 기기 관리**에서 그 계정을 신뢰
- 무료 계정은 7일, 유료 계정은 1년이 지나면 앱이 열리지 않음: `xcodebuild`와 `devicectl` 명령을 다시 실행
- 이미 설치된 앱은 지우지 말고 덮어쓰기: 폴더를 고르기 전에 적은 메모는 앱 안에만 있음
- 설치 후 사용자에게 알릴 것
    - 맥: 아이콘 오른쪽 클릭 → **아이폰과 연동** (맥의 저장 위치가 iCloud Drive면 메뉴가 없고 켤 필요도 없음)
    - 아이폰: 앱을 처음 열면 나오는 **폴더 고르기** → iCloud Drive의 **TodayMemo**

## 지우면 안 되는 것

- 사용자의 메모 기록
    - `~/Library/Mobile Documents/com~apple~CloudDocs/TodayMemo` (기본 위치, 다른 곳에 저장해도 **아이폰과 연동**을 켜면 여기에도 저장)
    - `~/Library/Application Support/TodayMemo` (iCloud Drive가 꺼져 있거나, 아직 저장 폴더에 쓰지 못한 기록)
    - 사용자가 따로 고른 폴더: `defaults read app.todaymemo folder`
    - 위 폴더마다 들어 있는 숨김 폴더 `.todaymemo`: 메모의 원본, md는 여기서 만든 사본
- 재설치나 업데이트 때 건드릴 필요 없음
- 저장소에 커밋하지 않음

## 문제 해결

| 증상 | 원인과 해결 |
| --- | --- |
| `⌥⇧T`가 안 들음 | 앱이 꺼져 있는지 먼저 확인 (`pgrep -x TodayMemo`). 켜져 있으면 다른 앱과 단축키가 겹치는지 확인 |
| 앱을 실행해도 창이 안 뜸 | 정상. 메뉴바 아이콘이나 `⌥⇧T`로 열기 |
| 고친 코드가 앱에 반영되지 않음 | `bash build.sh` 다시 실행 |
| `no such module 'XCTest'` | Xcode 없이 명령줄 도구만 있는 맥. 코드 오류가 아님 |
| 다른 맥의 메모가 안 보임 | 두 맥의 Apple 계정, iCloud Drive, 앱 버전, 저장 위치가 같은지 확인 |
| 맥의 메모가 아이폰에 안 보임 | 맥 메뉴의 **아이폰과 연동**이 켜져 있는지, 맥 앱이 켜져 있는지, 아이폰에서 고른 폴더가 iCloud Drive의 `TodayMemo`인지 확인 (아이폰 앱의 **⋯**에 저장 위치가 나옴) |
| 아이폰에서 Google Drive 폴더를 고를 수 없음 | 정상. 아이폰의 Google Drive 앱은 폴더를 다른 앱에 열어 주지 않음. iCloud Drive를 고르고 맥에서 **아이폰과 연동**을 켜기 |
| 아이폰 앱이 열리지 않음 | 설치한 지 7일(유료 계정은 1년)이 지났으면 다시 설치 |

## 코드

- `Sources/MemoCore`: 화면이 없는 부분
    - `Day.swift`: 날짜
    - `Row.swift`: 한 줄의 종류, 접은 토글 보관, 편집기 글과의 변환
    - `Editing.swift`: 키 입력 규칙, 마크다운 변환
    - `Page.swift`: 하루치 기록, 줄 단위 합치기
    - `Shelf.swift`: 저장 폴더의 구조, md와 기록 파일 읽기와 쓰기
    - `Book.swift`: 모든 장, 저장과 합치기의 순서, 남은 일
    - `Bridge.swift`: 저장 폴더 두 곳을 서로 맞추기 (Google Drive 등 ↔ iCloud Drive)
- `Sources/TodayMemo`: 메뉴바 앱
    - `App.swift`: 메뉴바 아이콘과 메뉴, 어디서나 듣는 단축키
    - `Desk.swift`: 창, 최소화, 투명도, 메모에서만 듣는 단축키(`key`)
    - `NoteView.swift`: 편집기
    - `Views.swift`: 위아래 막대, 남은 일 상자
    - `Leaf.swift`: 책장 넘김 효과 (아이폰과 함께 씀)
    - `Look.swift`: 색, 글꼴, 치수, 그림 (아이폰과 함께 씀)
    - `Press.swift`: 버튼
    - `Files.swift`: 저장 위치, 맥 구분 이름
    - `Pointer.swift`: 손 모양 커서. 비공개 macOS 기능을 쓰는 유일한 곳, App Store에 올리려면 빼야 함
- `iPhone`: 아이폰 앱. `MemoCore` 전부와 `Look.swift`, `Leaf.swift`를 함께 컴파일
    - `App.swift`: 시작, 앞으로 나오고 뒤로 갈 때
    - `Desk.swift`: 화면, 저장과 합치기, 폴더 고르기 (맥의 `Desk.swift`와 하는 일이 같음)
    - `NoteView.swift`: 편집기, 되돌리기, 누르기
    - `Views.swift`: 위아래 막대, 남은 일 상자, 자판 위의 버튼
    - `Files.swift`: 고른 폴더 기억하기, iCloud 파일 읽기와 쓰기
    - `Names.swift`: 함께 쓰는 코드의 맥 이름을 아이폰 이름에 잇기
    - `TodayMemo.xcodeproj`: 파일을 더하면 여기에도 넣어야 함
    - `Checks`: Xcode 없이 맥에서 확인하는 도구, 앱에는 들어가지 않음
- `docs/gif`: README의 그림을 만드는 도구, 앱에는 들어가지 않음
    - `make.sh`: 앱 코드의 사본과 함께 빌드하고, 실제 앱의 창을 화면 밖에서 그려 `docs/images`에 저장
    - `Ad.swift`: 맨 위 광고
    - `Screen.swift`: 노치 옆에서 열기
    - `main.swift`: 적기, 단축키, 날짜
    - `Stills.swift`, `Doc.swift`: 움직이지 않는 그림
    - `Film.swift`, `Stage.swift`, `Gif.swift`: 장면 그리기, 앱 창 움직이기, GIF로 저장

## 저장 형식

- 사람이 읽는 글: `TodayMemo/2026-12/2026-12-31.md` (날짜마다 하나)
    - 모두 합친 결과를 적은 사본, 앱은 이 파일에서 내용을 가져오지 않음
    - 적는 규칙: `Editing.swift`의 `Markdown.file`
- 합치는 데 쓰는 기록: `TodayMemo/.todaymemo/2026-12/2026-12-31.<기기>.json` (날짜와 기기마다 하나)
- 기기는 자기 기록에만 쓰고, 읽을 때 같은 날의 기록을 줄 단위로 합침
- **아이폰과 연동** (설정 이름 `phone`)
    - 저장 폴더가 iCloud Drive 밖에 있을 때만 필요, 맥 앱이 켜져 있는 동안 `Bridge.swift`가 두 폴더를 맞춤
    - 다른 폴더에서 온 내용은 합쳐서 `2026-12-31.<맥>b.json`에 적음
- 1.1까지는 json을 md 자리에 두었음: 켤 때 자기 것만 새 자리로 옮김, 다른 맥의 것은 읽기만 함
- 지운 줄도 `gone`으로 남김: 다른 맥의 옛 파일 때문에 되살아나지 않게 하기 위함
- 줄 종류(`Kind`)를 추가하면 이전 버전은 그 줄이 든 파일을 읽지 못함
    - 추가했다면 README의 "여러 맥에서 쓰기"에 호환되지 않는 버전을 적을 것

## 수정할 때

- 키 입력 규칙은 `MemoCore`에 두고 테스트도 함께 고치기
- 테스트: `swift test` (Xcode 필요)
- 아이폰 코드나 함께 쓰는 코드를 고쳤으면: `bash iPhone/Checks/run.sh` (Xcode 없어도 됨, 40초 정도)
    - 실제 아이폰 자판, iCloud 동기화, 설치는 확인하지 못함
- 버전은 두 곳에: `Resources/Info.plist`, `iPhone/TodayMemo.xcodeproj/project.pbxproj`
- 단축키나 화면이 바뀌면 `README.md`, 빌드나 코드 구조가 바뀌면 이 파일을 고치기
- 화면이 바뀌면 그림도 다시 만들기: `bash docs/gif/make.sh` (30초 정도, 하나만 만들려면 `bash docs/gif/make.sh notch`)
    - 아이폰 그림(`phone.png`, `phone-keys.png`)은 `bash iPhone/Checks/run.sh pictures`, `today.png`를 먼저 만들 것
    - 보기로 적은 메모만 씀, 사용자의 기록은 읽지 않음
    - 오늘 날짜로 그려짐
    - `private`을 떼고 빌드하므로 파일끼리 같은 이름이 있으면 실패함: 한쪽 이름을 바꿀 것
    - GIF는 끝에서 화면이 사라져야 함 (`close()`): 되풀이될 때 처음이 어디인지 보이게 하기 위함
- 커밋은 작업 단위로 나누고, 커밋마다 빌드되게 유지
