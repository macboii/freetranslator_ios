# ZeroTranslator (코드명)

iPhone 전용 무료 오프라인 번역기. 앱 이름은 **Zero Translator**이고 `ZeroTranslator`는 코드명(폴더·타깃 이름)이다(`docs/01` §7).
대상은 전 연령(관광객·학생·성인). 처음 쓰는 사람도 설명 없이 쓸 수 있어야 한다.
판매 포인트: 완전 무료 · 로그인 없음 · 기기 안 AI로 오프라인 동작 · 여러 엔진 결과 비교.
팀 `C99FYNBPWW` · 번들 ID `com.appscape.translator` · UI 언어 12개(`docs/01` §1).

## 문서 (작업 전 해당 문서를 읽는다)

- `docs/01-functional-spec.md` — 기능 명세, 수용 기준, 미정 사항
- `docs/02-technical-spec.md` — 구조, 엔진, 빌드·테스트, 위험
- `docs/03-ui-spec.md` — 디자인 토큰, 화면 정의, 문구 원칙
- `docs/04-dev-plan.md` — Phase별 할 일과 완료 조건(체크박스가 진행 상태)
- `docs/05-device-test-checklist.md` — 실기기 시험 순서
- `docs/10-device-tier-testing.md` — 기기별 시험 방법(iPhone 12 Pro 미지원 / iPhone 17 Apple Intelligence 지원)
- `docs/06-language-matrix.md` — 언어·기능 지원표
- `docs/07-feature-backlog.md` — 경쟁 앱 10개 기능 조사, 후보 분류(채택·보류·제외)
- `docs/09-app-store-aso.md` — App Store 이름·부제·키워드·설명·스크린샷 문구
- `docs/spikes/` — Phase 0 검증 결과. 결정의 근거

명세와 구현이 어긋나면 임의로 맞추지 말고 사용자에게 알린다. 결정이 바뀌면 문서를 먼저 고친다.

## 절대 원칙

- **백엔드 없는 앱(Backend-free)이다.** 자체 서버·외부 DB·인증·결제가 없고, Supabase·Firebase·AWS 같은 백엔드 서비스를 넣지 않는다. 사용자 데이터는 SwiftData·SQLite·UserDefaults로 기기 안에만 둔다(`docs/02` §3.0).
- 로그인·결제·분석 SDK·제3자 광고 없음. 모든 기능 무료(2026-12-15 Pro 유료 모델을 검토했다가 사용자 결정으로 완전 무료로 되돌림). 기본 동작은 외부 AI API를 쓰지 않는다. 통계는 App Store Connect 기본 제공분만 본다.
- 네트워크 원칙: **리소스를 내려받는 것은 허용, 사용자 데이터를 보내는 것은 금지.** 허용되는 것은 번역 언어팩·음성 모델(OS 수행), ML Kit 모델, Apple 호스팅 에셋 팩(사전팩·추가 AI 모델·표현집 등)의 받기와 업데이트, 자사 앱 App Store 페이지 열기뿐이다. 번역 원문·결과·음성·이미지·기록·단어장·용어집은 밖으로 보내지 않는다(`docs/01` §5).
- 사용자 데이터가 나가는 유일한 예외는 내 API 키로 번역(F13, 후순위·출시 후, 사용자가 직접 켬)이다. F12(추가 AI 모델)와 F13은 착수 지시가 있기 전에는 구현하지 않는다.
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
xcodegen generate && pod install                 # project.yml / Podfile 변경 후 (항상 둘 다)
python3 scripts/strings.py --strict              # UI 문자열 수정 후. 원본 ko·en은 이 스크립트, 나머지 9개 언어는 scripts/i18n/<code>.json. 빠진 번역이 있으면 실패
swift test --package-path Packages/FTCore        # 빠른 테스트(먼저 이것부터)
SIM=F8BF072A-EF7D-4E88-8329-A41CEC54B1D9         # iPhone 17 Pro, iOS 26.5
xcodebuild -workspace ZeroTranslator.xcworkspace -scheme ZeroTranslator -destination "id=$SIM" \
  -derivedDataPath build/dd -quiet build
xcodebuild -workspace ZeroTranslator.xcworkspace -scheme ZeroTranslator -destination "id=$SIM" \
  -derivedDataPath build/dd -only-testing:ZeroTranslatorTests test      # 앱 단위 테스트(~30초)
xcodebuild ... -only-testing:ZeroTranslatorUITests test                # UI 흐름(수 분, 가짜 엔진)
```

`/build`, `/test`, `/spike`, `/phase`, `/new-feature`, `/privacy-audit` 스킬이 있다.
- ML Kit은 시뮬레이터 빌드에서 빠진다(arm64 시뮬레이터 바이너리 없음). ML Kit 코드는 `#if canImport(MLKitTranslate) && !targetEnvironment(simulator)` 안에만 둔다. 실기기 빌드에만 들어간다.
- UI 테스트는 `-ui-testing` 실행 인자로 가짜 엔진·메모리 저장소를 쓴다(`AppEnvironment`).
- 통합 테스트 목록은 `docs/08-integration-tests.md`. 기능을 추가하면 항목부터 적는다.
- UI 문자열은 `Localizable.xcstrings`를 직접 고치지 말고 `scripts/strings.py`를 고친다.

## 검증 규칙

- Apple 번역·음성 인식·카메라·키보드 메모리·오프라인 동작은 **시뮬레이터로 검증할 수 없다**. 실기기 확인은 사용자가 한다.
- 실기기에서 확인하지 못한 것은 "실기기 미검증"이라고 명시한다. 빌드 성공을 동작 확인처럼 말하지 않는다.
- 코드를 바꾸면 최소한 `swift test`(FTCore)와 시뮬레이터 빌드를 돌린다.
- 시뮬레이터 런타임: iOS 18.6(최저 지원 버전 확인용), 26.5. 실기기: iPhone 17.

## 작업 방식

- 한국어로 답한다. 코드 식별자와 주석은 영어, 사용자에게 보이는 문자열은 String Catalog에 UI 언어 12개를 모두 넣는다(원본은 한국어·영어, 나머지는 번역 후 검토).
- 한 번에 한 Phase. 현재 Phase의 완료 조건 밖의 일을 미리 하지 않는다.
- 커밋·푸시는 사용자가 요청할 때만 한다.
- 세부 규칙은 `.claude/rules/`에 있다(경로별로 자동 적용).
