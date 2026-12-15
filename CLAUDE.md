# FreeTranslator (코드명)

iPhone 전용 무료 오프라인 번역기. 앱 이름은 **Zero Translator**이고 `FreeTranslator`는 코드명(폴더·타깃 이름)이다(`docs/01` §7).
대상은 전 연령(관광객·학생·성인). 처음 쓰는 사람도 설명 없이 쓸 수 있어야 한다.
팀 `C99FYNBPWW` · 번들 ID `com.appscape.translator` · UI 언어 한국어·영어.

## 문서 (작업 전 해당 문서를 읽는다)

- `docs/01-functional-spec.md` — 기능 명세, 수용 기준, 미정 사항
- `docs/02-technical-spec.md` — 구조, 엔진, 빌드·테스트, 위험
- `docs/03-ui-spec.md` — 디자인 토큰, 화면 정의, 문구 원칙
- `docs/04-dev-plan.md` — Phase별 할 일과 완료 조건(체크박스가 진행 상태)
- `docs/05-device-test-checklist.md` — 실기기 시험 순서
- `docs/06-language-matrix.md` — 언어·기능 지원표
- `docs/spikes/` — Phase 0 검증 결과. 결정의 근거

명세와 구현이 어긋나면 임의로 맞추지 말고 사용자에게 알린다. 결정이 바뀌면 문서를 먼저 고친다.

## 절대 원칙

- 서버 없음, 로그인·결제·분석 SDK·제3자 광고 없음. 기본 동작은 외부 AI API를 쓰지 않는다. 네트워크는 언어·모델 다운로드에만 쓴다.
- 예외는 문서에 정의된 두 가지뿐이다: 추가 AI 번역 모델 받기(F12, S7 통과 후), 내 API 키로 번역(F13, 후순위·출시 후). 둘 다 착수 지시가 있기 전에는 구현하지 않는다.
- 광고는 자사 앱 홍보뿐이다. 번들에 든 데이터만 쓰고, 번역 홈·카메라·대화·키보드에는 두지 않는다(`docs/01` F11).
- 번역 엔진 구성은 Phase 0 검증 전까지 기본안이다. 엔진을 프로토콜 뒤에 두고 어느 하나에 묶이는 코드를 쓰지 않는다.
- ML Kit는 사용자가 ML Kit 언어를 처음 받을 때 초기화한다(Google로 사용 통계가 가기 때문).
- 번역·음성·카메라는 전부 기기 안에서 처리한다. 기기 내 처리가 안 되면 서버 방식으로 넘기지 말고 그 기능을 숨긴다.
- 사용자 데이터(기록·즐겨찾기·단어장)는 기기 안에만 저장한다. iCloud 동기화 없음.
- 서드파티 의존성은 ML Kit 번역, 그리고 F12를 구현할 때의 추론 런타임 1개까지다. 새 의존성을 넣기 전에 사용자에게 묻는다.
- 기능 노출은 기종 이름이 아니라 런타임 가용성 API로 판단한다.
- Translate Now의 코드·디자인·아이콘·이름·문구를 따라 하지 않는다.
- 넣지 않는 것: Apple Watch, AR 카메라 덮어쓰기, 계정, 자유 대화형 AI 챗(연령 등급 4+ 목표).

## 스택

Swift 6 · SwiftUI · iOS 18.0+ · iPhone 전용 · XcodeGen(`project.yml`) · CocoaPods(ML Kit만) · SwiftData · Swift Testing

- `Packages/FTCore` — 순수 로직(언어 카탈로그, 엔진 라우팅, 복습). 프레임워크 의존 없음
- `App/` — 본 앱. `Features/<기능>/`, `Engines/`, `Storage/`, `DesignSystem/`
- `Keyboard/` — 키보드 확장. ML Kit를 링크하지 않는다
- `Spikes/` — Phase 0 실험 코드. 출시 코드에서 참조하지 않는다

`.xcodeproj`·`.xcworkspace`는 생성물이다. 직접 고치지 말고 `project.yml`을 고친 뒤 다시 생성한다.

## 명령

```bash
xcodegen generate && pod install                 # project.yml / Podfile 변경 후
swift test --package-path Packages/FTCore        # 빠른 테스트(먼저 이것부터)
xcodebuild -workspace FreeTranslator.xcworkspace -scheme FreeTranslator \
  -destination 'platform=iOS Simulator,name=iPhone 15 Pro' -quiet build
xcodebuild -workspace FreeTranslator.xcworkspace -scheme FreeTranslator \
  -destination 'platform=iOS Simulator,name=iPhone 15 Pro' -quiet test
```

`/build`, `/test`, `/spike`, `/phase`, `/new-feature`, `/privacy-audit` 스킬이 있다.
`project.yml`은 Phase 0에서 만든다. 그 전에는 위 명령이 동작하지 않는다.

## 검증 규칙

- Apple 번역·음성 인식·카메라·키보드 메모리·오프라인 동작은 **시뮬레이터로 검증할 수 없다**. 실기기 확인은 사용자가 한다.
- 실기기에서 확인하지 못한 것은 "실기기 미검증"이라고 명시한다. 빌드 성공을 동작 확인처럼 말하지 않는다.
- 코드를 바꾸면 최소한 `swift test`(FTCore)와 시뮬레이터 빌드를 돌린다.
- 이 Mac의 시뮬레이터 런타임은 iOS 26.4·26.5뿐이다. iOS 18 동작은 별도 확인이 필요하다.

## 작업 방식

- 한국어로 답한다. 코드 식별자와 주석은 영어, 사용자에게 보이는 문자열은 String Catalog에 한국어·영어를 함께 넣는다.
- 한 번에 한 Phase. 현재 Phase의 완료 조건 밖의 일을 미리 하지 않는다.
- 커밋·푸시는 사용자가 요청할 때만 한다.
- 세부 규칙은 `.claude/rules/`에 있다(경로별로 자동 적용).
