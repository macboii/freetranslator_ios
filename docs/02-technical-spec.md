# 02. 기술 스펙

작성일 2026-12-15 · 상태: 초안. **[검증]** 표시는 Phase 0 스파이크로 확정한다.

## 1. 개발 환경 (2026-12-15 이 Mac에서 확인)

| 항목 | 값 |
| --- | --- |
| macOS | 27.2.1 |
| Xcode | 27.1 (27A9275) |
| 설치된 시뮬레이터 런타임 | iOS 26.4, 26.5 (iOS 18·27 런타임은 없음) |
| XcodeGen | 2.45.3 (설치됨) |
| CocoaPods | 1.16.2 (설치됨) |
| 미설치 | SwiftLint, SwiftFormat, xcbeautify, Tuist |

- 언어: Swift 6(엄격한 동시성), UI: SwiftUI. UIKit은 `DataScannerViewController`·키보드 확장처럼 필요한 곳만.
- 배포 타깃 iOS 18.0, iPhone 전용(`TARGETED_DEVICE_FAMILY = 1`).
- 개발 팀 `C99FYNBPWW`, 번들 ID `com.appscape.translator`, 키보드 `com.appscape.translator.keyboard`, App Group `group.com.appscape.translator` (잠정, `01` §7).
- Android는 현재 범위 밖이다. 다만 FTCore(라우팅 규칙, 언어 카탈로그, 복습 알고리즘)는 플랫폼 API에 의존하지 않게 유지해 나중에 규칙을 그대로 옮길 수 있게 한다.
- iOS 18 동작 확인을 하려면 iOS 18 시뮬레이터 런타임을 추가로 받거나 iOS 18 실기기가 필요하다.

## 2. 프로젝트 구성

- **XcodeGen**(`project.yml`)으로 `.xcodeproj` 생성 → 프로젝트 파일을 손으로 고치지 않아 Claude Code가 다루기 쉽고 충돌이 없다.
- **CocoaPods**는 ML Kit 때문에 필요. Google 문서 기준 ML Kit iOS는 CocoaPods로만 배포된다(`GoogleMLKit/Translate`, 문서상 8.0.0, iOS 15.5+). SPM 지원 여부는 S2에서 최신 릴리스 노트로 재확인 **[검증]**.
- 순수 로직은 로컬 Swift 패키지 **FTCore**로 분리 → `swift test`로 시뮬레이터 없이 몇 초 만에 테스트.

### 타깃

| 타깃 | 종류 | 의존 | 비고 |
| --- | --- | --- | --- |
| `FreeTranslator` | iOS 앱 | FTCore, ML Kit(Pods) | 본 앱 |
| `FTKeyboard` | 키보드 확장 | FTCore | **ML Kit 링크 금지**(메모리). Phase 4 |
| `FTCore` | 로컬 Swift 패키지 | 없음(Foundation만) | 언어 카탈로그, 엔진 라우팅, 모델, 복습 알고리즘 |
| `FreeTranslatorTests` | 단위 테스트 | 앱 | 엔진 어댑터·뷰모델(가짜 엔진 주입) |
| `FreeTranslatorUITests` | UI 테스트 | 앱 | 핵심 흐름 스모크 |

### 폴더 구조

```
FreeTranslator_ios/
├── CLAUDE.md
├── project.yml                 # XcodeGen 정의 (Phase 0에서 생성)
├── Podfile                     # ML Kit (Phase 0 S2에서 생성)
├── .claude/                    # rules, skills, settings
├── docs/                       # 명세·계획·스파이크 결과
│   └── spikes/                 # S1~S6 결과 기록
├── Packages/
│   └── FTCore/
│       ├── Sources/FTCore/
│       │   ├── Language/       # Language, LanguageCatalog, LanguagePair
│       │   ├── Routing/        # EngineRouter, EngineKind, Capability
│       │   ├── Models/         # 값 타입(TranslationResult 등)
│       │   └── Review/         # 라이트너 복습 스케줄러
│       └── Tests/FTCoreTests/
├── App/
│   ├── FreeTranslatorApp.swift
│   ├── Features/
│   │   ├── Translate/          # 텍스트 번역 홈
│   │   ├── Voice/              # 음성 입력, 읽어주기
│   │   ├── Conversation/       # 대화 모드
│   │   ├── Camera/             # 실시간 카메라
│   │   ├── History/            # 기록·즐겨찾기
│   │   ├── Vocabulary/         # 단어장·복습 카드
│   │   ├── Languages/          # 언어 선택·관리
│   │   ├── Refine/             # 다듬기(Foundation Models)
│   │   ├── Onboarding/
│   │   └── Settings/
│   ├── Engines/
│   │   ├── TranslationEngine.swift     # 프로토콜
│   │   ├── AppleTranslationEngine.swift
│   │   ├── MLKitTranslationEngine.swift
│   │   ├── FoundationModelsService.swift
│   │   ├── SpeechRecognizer/           # SpeechAnalyzer / 기존 인식기 두 구현
│   │   └── SpeechSynthesizer.swift
│   ├── Storage/                # SwiftData 모델·저장소
│   ├── DesignSystem/           # 색·간격·공용 컴포넌트
│   └── Resources/              # Assets, Localizable.xcstrings, PrivacyInfo.xcprivacy
├── Keyboard/                   # FTKeyboard (Phase 4)
├── Tests/
│   ├── FreeTranslatorTests/
│   └── FreeTranslatorUITests/
└── Spikes/                     # Phase 0 실험용 임시 앱(출시 코드와 분리)
```

## 3. 아키텍처

- **기능 단위 폴더 + MVVM-ish**: 뷰(SwiftUI) ↔ `@Observable` 모델 ↔ 엔진/저장소 프로토콜. 외부 아키텍처 프레임워크(TCA 등)는 쓰지 않는다.
- 엔진은 전부 프로토콜 뒤에 둔다. 뷰모델은 프로토콜만 알고, 테스트에서는 가짜 엔진을 주입한다.
- 의존성 주입: SwiftUI `Environment` + 이니셜라이저 주입. DI 프레임워크 없음.
- 동시성: async/await. 엔진은 `actor` 또는 `@MainActor` 격리를 명시. 콜백 기반 API(ML Kit)는 continuation으로 감싼다.
- 서드파티 의존성은 ML Kit 번역, 그리고 추가 AI 모델(F12)을 넣게 되면 **기기 내 추론 런타임 1개**(llama.cpp 계열 또는 MLX 중 S7에서 선정)까지다. 그 밖의 의존성은 넣지 않는다.
- 추가 AI 모델은 `LocalModelTranslationEngine`으로 같은 `TranslationEngine` 프로토콜 뒤에 둔다. 모델 목록은 번들의 `ModelCatalog.json`(이름, 주소, 크기, 해시, 최소 RAM, 라이선스)으로 관리하고, 기기 RAM은 `ProcessInfo.physicalMemory`로 확인한다. 키보드 확장에는 링크하지 않는다.
- 내 API 키 기능(F13, 후순위)은 `RemoteAPITranslationEngine`으로 같은 프로토콜 뒤에 둔다. 착수 전에는 코드에 네트워크 호출을 넣지 않는다.

### 핵심 프로토콜 (초안)

```swift
// FTCore
public struct Language: Hashable, Sendable, Codable { public let code: String }   // BCP-47
public struct LanguagePair: Hashable, Sendable { public let source: Language; public let target: Language }
public enum EngineKind: String, Sendable, Codable { case appleStandard, appleHighFidelity, mlKit, foundationModels }

public struct EngineRouter: Sendable {
    /// 가용성 스냅샷을 받아 이 언어 쌍에 쓸 엔진 순서를 돌려준다. 순수 함수 → swift test로 검증.
    public func route(_ pair: LanguagePair, availability: EngineAvailability) -> [EngineKind]
}

// App
protocol TranslationEngine: Sendable {
    var kind: EngineKind { get }
    func availability(for pair: LanguagePair) async -> PairAvailability   // .ready / .needsDownload / .unsupported
    func translate(_ text: String, pair: LanguagePair) async throws -> String
    func translateBatch(_ texts: [String], pair: LanguagePair) async throws -> [String]   // 카메라용
}
```

## 4. 번역 엔진

### 4.1 라우팅 규칙

1. 두 언어가 모두 Apple 번역에 있고 그 **조합**이 지원되면 Apple 번역.
   - Apple Intelligence 모델이 가용하면(iOS 26.4+) `preferredStrategy: .highFidelity`. 시스템이 모델을 못 쓰면 자동으로 `lowLatency`로 내려간다(Apple 문서).
2. 아니면 ML Kit(영어를 거쳐 번역). 양쪽 언어 모델이 필요(영어 제외).
3. 둘 다 안 되면 "지원하지 않는 조합" 안내.
4. Apple Intelligence 기기에서 Foundation Models를 1순위로 둘지는 **S3 비교 결과**로 결정. 라우터는 순서 배열을 돌려주므로 결과에 따라 표 하나만 바꾸면 된다.

### 4.1.1 Apple 번역 모드 선택 (highFidelity / lowLatency)

`TranslationSession.Strategy`는 iOS 26.4+에서만 존재한다. Apple 문서 기준:

- `highFidelity`: Apple Intelligence로 더 자연스럽게 번역. 모델을 못 쓰면 시스템이 `lowLatency`로 자동 전환.
- `lowLatency`: 더 빠르고 전력을 덜 쓰지만 덜 자연스럽다. 언어를 미리 받아야 한다. Apple Intelligence가 없는 기기와 26.4 이전 SDK로 빌드한 앱의 기본값.
- Apple 포럼 답변: 번역에는 Foundation Models보다 Translation API를 권장.

기능별 적용 **[제안, S1·S3·S6에서 측정 후 확정]**:

| 기능 | 모드 | 이유 |
| --- | --- | --- |
| 텍스트 번역, 음성 번역, 대화 모드 | `highFidelity` | 품질 우선. 문장 단위라 지연을 감당할 수 있음 |
| 실시간 카메라 | `lowLatency` | 짧은 글자 여러 개를 계속 번역. 속도·발열·배터리 우선 |
| 번역 키보드 | `lowLatency` | 메모리·반응 속도 우선 |

구현 규칙:

- 모드는 `EngineRouter`가 `EngineKind.appleHighFidelity` / `.appleStandard`로 정하고, `AppleTranslationEngine`이 `preferredStrategy`로 옮긴다. 뷰에서 직접 지정하지 않는다.
- iOS 18~26.3에서는 `Strategy` 타입 자체가 없으므로 `if #available(iOS 26.4, *)`로 감싸고, 그 아래는 기존 API를 그대로 호출한다(결과적으로 일반 모드).
- 기종 목록으로 판단하지 않는다. 항상 `highFidelity`를 요청하고 전환은 시스템에 맡긴다.
- **언어팩은 모드와 무관하게 받아 둔다.** 고품질 모드가 꺼지면 일반 모드로 내려가는데 그때 언어팩이 없으면 오프라인 번역이 실패한다. "고품질 모드는 언어팩이 필요 없다"는 주장은 Apple 문서에서 확인하지 못했다 **[검증: S1에서 언어팩 없이 highFidelity가 되는지 시험]**.
- 실제로 어느 모드로 번역됐는지 앱이 알 수 있는지 확인한다 **[검증]**. 알 수 있으면 결과 아래에 "고품질"로 표시, 알 수 없으면 표시하지 않는다.

### 4.1.2 향후 검토 (1차 범위 밖)

별도 다운로드형 번역 모델은 Phase 0의 **S7**에서 비교한 뒤 도입 여부를 정한다. 그 전까지 출시 코드에 넣지 않는다.

| 후보 | 라이선스 (2026-12-15 검색 기준, 원본 미확인) | 크기·비고 |
| --- | --- | --- |
| Hy-MT3 1.8B (Tencent, 2026-11-24 공개) | Apache 2.0으로 보도됨 | 102개 언어 보도. 원본 라이선스 파일 확인 필요 |
| Hy-MT2 1.8B (Tencent) | 출처마다 다름(Apache 2.0 / Tencent 커뮤니티 라이선스) | 원본 확인 전에는 쓸 수 없는 것으로 취급 |
| Index-Translate 2B (bilibili) | Apache-2.0 (Hugging Face 카드·GitHub) | MLX·GGUF 변환본 있음 |
| TranslateGemma 4B (Google) | Gemma Terms of Use | int8 약 3.6GB, 커뮤니티 빌드는 RAM 8GB 권장 → 기기 탑재는 어려울 가능성이 높음. 품질 기준점으로만 |
| (제외 유지) HY-MT1.5 | 한국·EU·영국을 사용 지역에서 제외 | 사용 불가 |

도입하려면 모두 충족해야 한다: (1) 원본 라이선스가 한국 내 상업 배포를 허용 (2) 한국어 품질이 Apple 고품질보다 뚜렷이 좋음 (3) 다운로드 용량과 RAM이 대상 기기에서 감당 가능 (4) 추론 런타임(llama.cpp, MLX 등)이라는 **새 의존성**을 받아들일 가치가 있음. 1.8B~2B 모델은 4비트 양자화로도 1GB 이상이고 RAM을 1.5GB 넘게 쓸 것으로 예상되어(추정, 미측정), RAM 3~4GB인 구형 iPhone에서는 돌리기 어려울 수 있다. 도입하더라도 "원하는 사람만 받는 선택 기능"이 될 가능성이 높다.

Apple 번역은 "언어가 목록에 있다"와 "그 조합이 번역된다"가 다르다. 반드시 `LanguageAvailability.status(from:to:)`로 조합 단위 확인.

### 4.2 Apple 번역 (Translation 프레임워크)

- 세션 얻는 방법 두 가지:
  - SwiftUI `.translationTask(_:action:)` — 언어 미설치 시 **시스템 다운로드 시트**를 띄울 수 있는 유일한 경로. 뷰에 붙어야 한다.
  - `TranslationSession(installedSource:target:)` — UI 없는 곳용 직접 생성(iOS 26+). 이미 설치된 언어만. `preferredStrategy` 인자가 붙은 변형은 26.4+.
- 설계: 본 앱은 루트 뷰에 `translationTask` 호스트를 두고 `AppleTranslationEngine`이 요청을 그쪽으로 넘긴다. iOS 26+에서 설치 확인된 조합은 직접 생성 경로 사용.
- 다운로드: `session.prepareTranslation()`으로 미리 받기(온보딩·언어 관리).
- 앱이 할 수 없는 것: Apple 언어 삭제, 용량 조회, 다운로드 진행률 제어.
- 알려진 위험: 상태가 `.installed`인데 번역이 "Offline models not available"(Code 16)로 실패한다는 개발자 포럼 보고가 있다 → S1에서 재현 여부 확인, 실패 시 재다운로드 안내 흐름 필요 **[검증]**.
- **시뮬레이터에서 동작하지 않는다 → 실기기 테스트 필수.**

### 4.3 ML Kit 번역

- `GoogleMLKit/Translate`(CocoaPods). 모델 관리 `ModelManager`, 모델 `TranslateRemoteModel`.
- 다운로드 조건: 기본 Wi-Fi 전용, 설정에서 셀룰러 허용 **[제안]**.
- 용량 표시: 모델 파일 크기를 직접 합산하거나 고정 추정치(약 30MB) 표기 — S2에서 실제 크기 측정 **[검증]**.
- 메모리: Google 문서 기준 로드된 번역기 하나가 약 30~150MB. 번역기 인스턴스는 언어 쌍당 하나만 캐시하고 쌍이 바뀌면 해제.
- 확인할 것 **[검증]**: Apple Silicon 시뮬레이터(arm64) 지원 여부, 앱 용량 증가분, 수집 데이터(개인정보 라벨), Swift 6 동시성 경고, 표기 요건.

### 4.4 Foundation Models

- iOS 26+. `SystemLanguageModel.default.availability`로 가용성 확인(기기 미지원 / Apple Intelligence 꺼짐 / 모델 준비 중 구분).
- 용도: 다듬기(존댓말·반말·자연스럽게·문법 설명). 번역 1순위 후보(S3).
- 사용자의 시스템 언어가 지원 언어가 아니면 모델이 비가용 → UI 숨김. 우회 없음.
- 프롬프트는 `App/Features/Refine/Prompts.swift` 한 곳에 모으고, 출력은 구조화 생성(`@Generable`)으로 받는다.
- 모든 `FoundationModels`·`SpeechAnalyzer` 사용처는 `if #available(iOS 26, *)`로 감싼다.

## 5. 음성

| | iOS 26+ | iOS 18~25 |
| --- | --- | --- |
| 인식 | `SpeechAnalyzer` + `SpeechTranscriber`(모델은 `AssetInventory`로 다운로드) | `SFSpeechRecognizer`, `requiresOnDeviceRecognition = true` |
| 지원 확인 | `SpeechTranscriber.supportedLocales` / `installedLocales`, `supportedLocale(equivalentTo:)`로 로캘 매핑 | `supportsOnDeviceRecognition` |

- `SpeechRecognizing` 프로토콜 하나에 구현 둘. 팩토리가 OS 버전으로 고른다.
- 절대 규칙: 기기 내 인식이 안 되면 서버 인식으로 넘기지 않고 기능을 숨긴다.
- 주의(포럼 보고): 지원 목록에 있어도 실제 다운로드가 실패하는 로캘이 있었다 → 다운로드 성공까지 확인한 뒤 "지원"으로 표시.
- 읽어주기: `AVSpeechSynthesizer`. `AVSpeechSynthesisVoice.speechVoices()`에서 언어별 음성 존재 확인.
- 오디오 세션: 대화 모드는 `.playAndRecord`, 인식 중에는 TTS를 멈춘다(자기 목소리 재인식 방지).

## 6. 카메라

- VisionKit `DataScannerViewController`, `recognizedDataTypes: [.text(languages:)]`, 연속 인식. `UIViewControllerRepresentable`로 감싼다.
- 파이프라인: 인식 항목 스트림 → 안정화(같은 텍스트 0.5초 유지) → 중복 제거 → `translateBatch` → 아래 목록 갱신. 이미 번역한 문자열은 메모리 캐시.
- 프레임마다 번역하지 않는다(발열·배터리). 화면에 보이는 항목 최대 N개로 제한(N은 S6에서 결정).
- `isSupported`(A12 이상)와 `isAvailable`(권한·제한)을 구분해 처리.

## 7. 저장소

- **SwiftData**(iOS 17+). 스키마는 `VersionedSchema`로 시작해 마이그레이션에 대비.
- CloudKit 동기화 끔. 저장 위치는 앱 컨테이너(키보드가 기록을 읽을 필요가 없으므로 App Group에 두지 않음).

```swift
@Model final class TranslationRecord {
    var id: UUID; var sourceText: String; var translatedText: String
    var sourceLanguage: String; var targetLanguage: String
    var engine: String; var inputMode: String        // text / voice / camera / conversation
    var isFavorite: Bool; var createdAt: Date
}
@Model final class VocabItem {
    var id: UUID; var term: String; var meaning: String
    var sourceLanguage: String; var targetLanguage: String
    var note: String; var folder: VocabFolder?
    var box: Int; var nextReviewAt: Date; var createdAt: Date     // 라이트너 1~5
}
@Model final class VocabFolder { var id: UUID; var name: String; var createdAt: Date }
```

- 설정값(기본 언어 쌍, 읽기 속도 등)은 `UserDefaults`. 키보드와 공유할 값(언어 쌍)만 App Group `UserDefaults` **[검증: 전체 접근 없이 읽기 가능한지]**.

## 8. 표기·개인정보·심사

- **Google 표기**(문서 조사 완료, `docs/spikes/S2-mlkit-compliance.md`): ML Kit 결과 옆에 공식 "powered by Google Translate" 배지(이미지 그대로), 설정 > 정보에 면책 문구 전문, App Store 설명에 Google 번역 사용 명시, 앱 이름에 Google 금지, **Google 배지가 있는 화면에 다른 회사 로고 금지**. 배지 이미지는 앱 번들에 포함한다.
- **ML Kit 지연 초기화**: ML Kit는 사용 통계를 Google에 보낸다. 앱 시작 시 초기화하지 않고, 사용자가 ML Kit 언어를 처음 받을 때 초기화한다. `MLKitTranslationEngine` 밖에서 ML Kit 심볼을 참조하지 않는다.
- **자사 앱 홍보**: `App/Features/HouseAds/`. 번들 안의 `HouseAds.json`과 아이콘 에셋만 읽는다. 탭하면 `SKStoreProductViewController`로 제품 페이지를 연다. 네트워크·추적·노출 집계 코드 없음.
- **Info.plist 권한 문구**: `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`, `NSCameraUsageDescription`. 문구에 "기기 안에서만 처리"를 명시.
- **PrivacyInfo.xcprivacy**: 앱의 required-reason API(`UserDefaults` 등) 선언 + ML Kit SDK의 프라이버시 매니페스트 포함 여부 확인.
- **App Store 개인정보 라벨**: "데이터 수집 없음"으로 낼 수 없다(ML Kit 지표). 진단·사용 데이터·설치 식별자를 "사용자와 연결되지 않음, 추적 안 함"으로 신고하는 방향이며, 제출 전에 Apple 항목과 대조한다.
- **수출 규정**: 자체 암호화 없음 → `ITSAppUsesNonExemptEncryption = NO`.
- **키보드 심사**: 전체 접근 없이 기본 기능이 동작해야 하고, 지구본(다음 키보드) 키 필수.

## 9. 현지화·접근성

- UI 언어 한국어·영어(둘 다 1차 범위). 개발 언어 한국어. String Catalog(`Localizable.xcstrings`)에 두 언어를 함께 채운다. 코드에 문자열을 직접 쓰지 않고 키로 관리.
- 권한 문구(`InfoPlist.xcstrings`)와 App Store 메타데이터도 두 언어.
- 언어 이름은 `Locale.current.localizedString(forIdentifier:)`로 표시(직접 번역하지 않음).
- Dynamic Type 전 구간, VoiceOver 레이블, 다크 모드, RTL 언어(아랍어·히브리어·페르시아어·우르두어) 번역 결과의 글 방향 처리.

## 10. 빌드·테스트

Phase 0에서 `project.yml`이 생긴 뒤부터 유효하다.

```bash
# 프로젝트 생성 (project.yml 또는 Podfile을 바꾼 뒤)
xcodegen generate && pod install

# 빠른 단위 테스트 (시뮬레이터 불필요, 수 초)
swift test --package-path Packages/FTCore

# 시뮬레이터 빌드
xcodebuild -workspace FreeTranslator.xcworkspace -scheme FreeTranslator \
  -destination 'platform=iOS Simulator,name=iPhone 15 Pro' -quiet build

# 앱 단위 테스트
xcodebuild -workspace FreeTranslator.xcworkspace -scheme FreeTranslator \
  -destination 'platform=iOS Simulator,name=iPhone 15 Pro' -quiet test

# 실기기 빌드·설치 (기기 연결 + 서명 팀 설정 필요)
xcrun devicectl list devices
xcodebuild -workspace FreeTranslator.xcworkspace -scheme FreeTranslator \
  -destination 'platform=iOS,id=<기기 UDID>' -allowProvisioningUpdates build
```

### 무엇을 어디서 검증하나

| 대상 | swift test | 시뮬레이터 | 실기기 |
| --- | --- | --- | --- |
| 라우팅·언어 카탈로그·복습 알고리즘 | O | | |
| 뷰모델(가짜 엔진), SwiftData | | O | |
| 화면 배치·다크 모드·Dynamic Type | | O | |
| ML Kit 번역 | | [검증] | O |
| Apple 번역, 고품질 모드 | | **X** | O |
| Foundation Models | | [검증] | O (Apple Intelligence 기기) |
| 음성 인식, 카메라 | | X | O |
| 키보드 확장 메모리 | | X(한도가 다름) | O |
| 오프라인(비행기 모드) | | | O |

실기기 검증이 필요한 항목은 Claude Code가 혼자 끝낼 수 없다. 빌드·설치까지는 명령으로 하고, 화면 확인과 비행기 모드 시험은 사용자가 한 뒤 결과를 알려준다. 검증하지 못한 것은 "실기기 미검증"이라고 명시한다.

### 테스트 기기 (필요)

| 기기 | 용도 |
| --- | --- |
| iPhone 15 Pro 이상, iOS 26.4+ | 고품질 번역, Foundation Models, SpeechAnalyzer |
| Apple Intelligence 미지원 기기(예: iPhone 11~15), iOS 18 또는 26 | 기능 숨김, 일반 경로, 구형 음성 인식 |
| (가능하면) iPhone XS/XR급 | 최저 사양 성능·메모리 |

## 11. 주요 위험

| 위험 | 영향 | 대응 |
| --- | --- | --- |
| 키보드에서 Apple 번역이 안 되거나 메모리 초과 | F6 방식 변경 | S4를 가장 먼저. B/C안 준비 |
| ML Kit가 CocoaPods 전용 + Swift 6·Xcode 27 호환 문제 | 빌드 구성 복잡 | S2에서 빌드 확인. 안 되면 ML Kit를 별도 프레임워크 타깃으로 격리 |
| Apple 번역 Code 16(설치됨인데 실패) | 오프라인 약속 훼손 | S1 재현 시험, 재다운로드 안내 |
| 음성 인식 기기 내 지원 언어가 적음 | 음성·대화 모드 범위 축소 | S5 결과표대로 언어별 노출 |
| iOS 18~25와 26+ 분기 코드 증가 | 유지보수 | 프로토콜 뒤에 격리, 분기는 팩토리 한 곳 |
| 한글 키보드 오토마타 | Phase 4 일정 | 범위를 두벌식 기본으로 한정 |
| ML Kit 한국어 품질(영어 경유) | 40개 언어 품질 | S3에 포함, 결과를 언어 목록에 "기본 품질"로 정직하게 표시 |

## 12. 참고 자료

- Apple Translation: https://developer.apple.com/documentation/translation
- `TranslationSession`: https://developer.apple.com/documentation/translation/translationsession
- 앱 안에서 번역하기: https://developer.apple.com/documentation/translation/translating-text-within-your-app
- SpeechAnalyzer: https://developer.apple.com/documentation/speech/speechanalyzer
- ML Kit 번역(iOS): https://developers.google.com/ml-kit/language/translation/ios
- ML Kit 지원 언어: https://developers.google.com/ml-kit/language/translation/translation-language-support
- Code 16 포럼 글: https://developer.apple.com/forums/thread/813109
