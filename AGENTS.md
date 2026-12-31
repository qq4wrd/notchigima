# AGENTS.md

- AI 에이전트가 읽는 문서: 설치, 업데이트, 빌드, 코드 수정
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

## 지우면 안 되는 것

- 사용자의 메모 기록
    - `~/Library/Mobile Documents/com~apple~CloudDocs/TodayMemo` (기본 위치)
    - `~/Library/Application Support/TodayMemo` (iCloud Drive가 꺼져 있거나, 아직 저장 폴더에 쓰지 못한 기록)
    - 사용자가 따로 고른 폴더: `defaults read app.todaymemo folder`
    - 위 폴더마다 들어 있는 숨김 폴더 `.todaymemo`: 메모의 원본, md는 여기서 만든 사본
- 재설치나 업데이트 때 건드릴 필요 없음
- 저장소에 커밋하지 않음

## 문제 해결

| 증상 | 원인과 해결 |
| --- | --- |
| `⌥⇧T`가 안 들음 | 앱이 꺼져 있는지 먼저 확인 (`pgrep -x TodayMemo`). 켜져 있으면 다른 키로 바꿔 둔 것인지(`defaults read app.todaymemo keys`), 다른 앱과 겹치는지 확인. 바꾸기: 아이콘 오른쪽 클릭 → **단축키 바꾸기…** |
| 단축키를 누르면 다른 앱도 반응함 | 두 앱이 같은 키를 씀. macOS가 알려 주지 않아서 앱이 미리 알 수 없음, 한쪽을 다른 키로 바꾸기 |
| 켜자마자 **단축키** 창이 열림 | macOS나 다른 앱이 이미 쓰는 키가 있다는 뜻. 그 창에서 다른 키로 바꾸기. 같은 키는 한 번만 알림 |
| 앱을 실행해도 창이 안 뜸 | 정상. 메뉴바 아이콘이나 `⌥⇧T`로 열기 |
| 고친 코드가 앱에 반영되지 않음 | `bash build.sh` 다시 실행 |
| `no such module 'XCTest'` | Xcode 없이 명령줄 도구만 있는 맥. 코드 오류가 아님 |
| 다른 맥의 메모가 안 보임 | 두 맥의 Apple 계정, iCloud Drive, 앱 버전, 저장 위치가 같은지 확인 |

## 코드

- `Sources/MemoCore`: 화면이 없는 부분
    - `Day.swift`: 날짜
    - `Row.swift`: 한 줄의 종류, 접은 토글 보관, 편집기 글과의 변환
    - `Editing.swift`: 키 입력 규칙, 마크다운 변환
    - `Page.swift`: 하루치 기록, 줄 단위 합치기
    - `Shelf.swift`: 저장 폴더의 구조, md와 기록 파일 읽기와 쓰기
    - `Book.swift`: 모든 장, 저장과 합치기의 순서, 남은 일
    - `Keys.swift`: 단축키로 하는 일(`Act`)과 기본값, 쓸 수 없는 키, 서로 바꾸기
- `Sources/TodayMemo`: 메뉴바 앱
    - `App.swift`: 메뉴바 아이콘과 메뉴
    - `Keyboard.swift`: 단축키 저장(설정 이름 `keys`), 어디서나 듣는 단축키 등록, 키 이름
    - `KeysWindow.swift`: 단축키를 바꾸는 창
    - `Desk.swift`: 창, 최소화, 투명도, 메모에서만 듣는 단축키(`key`)
    - `NoteView.swift`: 편집기
    - `Views.swift`: 위아래 막대, 남은 일 상자
    - `Leaf.swift`: 책장 넘김 효과
    - `Look.swift`: 색, 글꼴, 치수, 그림
    - `Press.swift`: 버튼
    - `Files.swift`: 저장 위치, 맥 구분 이름
    - `Pointer.swift`: 손 모양 커서. 비공개 macOS 기능을 쓰는 유일한 곳, App Store에 올리려면 빼야 함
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
- 합치는 데 쓰는 기록: `TodayMemo/.todaymemo/2026-12/2026-12-31.<맥>.json` (날짜와 맥마다 하나)
- 맥은 자기 기록에만 쓰고, 읽을 때 같은 날의 기록을 줄 단위로 합침
- 1.1까지는 json을 md 자리에 두었음: 켤 때 자기 것만 새 자리로 옮김, 다른 맥의 것은 읽기만 함
- 지운 줄도 `gone`으로 남김: 다른 맥의 옛 파일 때문에 되살아나지 않게 하기 위함
- 줄 종류(`Kind`)를 추가하면 이전 버전은 그 줄이 든 파일을 읽지 못함
    - 추가했다면 README의 "여러 맥에서 쓰기"에 호환되지 않는 버전을 적을 것

## 수정할 때

- 키 입력 규칙은 `MemoCore`에 두고 테스트도 함께 고치기
- 단축키를 더하려면 `Act`에 넣고, 할 일은 `App.swift`(어디서나)나 `Desk.key`(메모에서만)에 적기
    - 있던 `Act`의 이름은 바꾸지 않기: 사용자가 바꿔 둔 키가 그 이름으로 저장되어 있음
- 테스트: `swift test` (Xcode 필요)
- 버전: `Resources/Info.plist`의 두 줄 (`CFBundleShortVersionString`, `CFBundleVersion`)
- 단축키나 화면이 바뀌면 `README.md`, 빌드나 코드 구조가 바뀌면 이 파일을 고치기
- 화면이 바뀌면 그림도 다시 만들기: `bash docs/gif/make.sh` (30초 정도, 하나만 만들려면 `bash docs/gif/make.sh notch`)
    - 보기로 적은 메모만 씀, 사용자의 기록은 읽지 않음
    - 오늘 날짜로 그려짐
    - `private`을 떼고 빌드하므로 파일끼리 같은 이름이 있으면 실패함: 한쪽 이름을 바꿀 것
    - GIF는 끝에서 화면이 사라져야 함 (`close()`): 되풀이될 때 처음이 어디인지 보이게 하기 위함
- 커밋은 작업 단위로 나누고, 커밋마다 빌드되게 유지
