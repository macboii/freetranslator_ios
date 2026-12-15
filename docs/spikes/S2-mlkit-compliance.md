# S2(문서 조사분). ML Kit 표기 요건과 수집 데이터

조사일 2026-12-15 · **문서 기준**(실기기 측정 아님). 빌드·용량·메모리 측정은 아직 하지 않았다.

## 1. 수집 데이터 — 앱의 "오프라인·무수집" 문구에 직접 영향

출처: [ML Kit Terms](https://developers.google.com/ml-kit/terms), [ML Kit iOS data disclosure](https://developers.google.com/ml-kit/ios-data-disclosure)

- 번역 원문과 결과는 Google로 가지 않는다: "processing of the input data (e.g. images, video, text) fully happens on-device, and ML Kit does not send that data and the resultant outputs to Google servers."
- **그러나 지표는 간다**: "The ML Kit APIs also send metrics about the performance and utilization of the APIs in your app to Google."
- 고지 의무는 우리에게 있다: "You are responsible for informing users of your app about Google's processing of ML Kit metrics data as required by applicable law."
- iOS SDK가 수집하는 것(진단·사용 분석 목적): 기기 정보(제조사, 모델, OS 버전), 앱 정보(번들 ID, 앱 버전), 설치 단위 식별자(사용자·기기를 고유하게 식별하려는 용도가 아니라고 명시), 성능 지표(지연 시간), API 설정, 이벤트 종류, 오류 코드.
- 번역 기능 고유: **설정된 출발·도착 언어**. 또한 "ML Kit uses Firebase remote config and Firebase installations for remote configuration diagnostics."
- 수집을 끄는 방법: 문서에서 찾지 못함.

### 설계에 반영할 결정 (제안)

1. **ML Kit는 사용자가 ML Kit 언어를 처음 받을 때 초기화한다.** Apple 번역 19개 언어만 쓰는 사용자(대부분)는 Google로 가는 통신이 전혀 없다. → S2 실측에서 "초기화 전에는 통신이 없는지"를 네트워크 로그로 확인.
2. ML Kit 언어를 받는 화면에 한 줄 고지: "이 언어는 Google 번역 기술을 써요. 번역 내용은 기기 밖으로 나가지 않지만, 사용 통계(기기 종류, 언어 쌍, 오류 등)는 Google에 전송돼요."
3. App Store 개인정보 라벨: "데이터 수집 없음"으로 낼 수 없다. 진단·사용 데이터·식별자(설치 ID)를 "사용자와 연결되지 않음 / 추적에 사용 안 함"으로 신고하는 방향. Apple 항목과의 정확한 대응은 제출 전에 [Apple 개인정보 세부 정보](https://developer.apple.com/app-store/app-privacy-details/)와 대조.
4. 마케팅 문구는 "번역 내용은 기기를 떠나지 않아요"까지만. "어떤 데이터도 전송하지 않음"은 쓰지 않는다.

## 2. 표기(attribution) 요건

출처: [ML Kit on-device translation guidelines](https://developers.google.com/ml-kit/language/translation/translation-terms), [Cloud Translation attribution requirements](https://docs.cloud.google.com/translate/attribution)

ML Kit 지침: "An app that uses the ML Kit on-device Translation API must comply with the Google Cloud Translation API attribution requirements, as far as they apply to applications."

Cloud Translation 요건 중 앱에 해당하는 것:

| 요건 | 원문 | 우리 앱 적용 |
| --- | --- | --- |
| 결과 옆 배지 | "The "powered by Google Translate" graphic must always be displayed adjacent any translation results." | ML Kit 결과가 보이는 모든 곳(번역 홈, 카메라 목록, 대화, 기록 상세)에 공식 배지 |
| 공식 배지 사용 | "you must include attribution to Google using one of the badges below" · "Do not change any of the Google marks in any way." | [배지 zip](https://docs.cloud.google.com/static/translate/images/google-translate-attribution.zip)의 이미지를 그대로 사용. 직접 쓴 글자만으로 충분한지는 문서에 없음 → 배지 이미지 사용 |
| 자동 번역임을 알림 | "you must make it clear to users that they are viewing automatic translations from Google Translate" | 배지로 충족 |
| 번역 실행 버튼 | "The button or user action that triggers a translation should be clearly labeled 'Translate with Google.'" | 우리 앱은 버튼 없이 자동 번역 + 엔진 자동 선택. 그대로 적용하기 어려움 → **미해결, 아래 참고** |
| 면책 문구 | "THIS SERVICE MAY CONTAIN TRANSLATIONS POWERED BY GOOGLE. GOOGLE DISCLAIMS ALL WARRANTIES …" 를 앱 안에서 볼 수 있게 | 설정 > 정보 > 번역 엔진 화면에 원문 전체 게시 |
| 스토어 설명 | "must state in the application description and help documentation that Google Translate is used to power translation within the application and provide links to the Cloud Translation site" | App Store 설명과 앱 내 도움말에 명시 |
| 앱 이름 | "the name of the product cannot use Google, Google Translate, or other Google Brand Features" | 앱 이름에 Google 금지 |
| 경쟁사 로고 | "The Google logo may never appear next to or on the same page with the logos of competing web or other search services." | **Google 배지가 있는 화면에 Apple 로고·"Apple 번역" 로고를 함께 두지 않는다.** 엔진 표시는 결과마다 하나만 |
| 사용 기기 제한 | 스마트폰·태블릿·PC만. 자동차·TV·스피커 등 임베디드는 사전 서면 허가 필요 | iPhone 전용이라 해당 없음. Watch를 넣지 않는 이유가 하나 더 생김 |

### 미해결 (출시 전 확인)

- "Translate with Google" 버튼 문구가 자동 번역 UI에도 적용되는지. Cloud API용 문서이고 ML Kit 지침은 "앱에 적용되는 범위에서"라고만 한다. 보수적 대안: ML Kit 언어 쌍일 때 번역 버튼·결과 영역에 배지를 항상 노출.
- 배지 최소 크기·색 규정: 문서에 수치 없음.
- 번역 결과 저장(기록·단어장)에 대한 제한: 문서에서 찾지 못함.
- 법률 검토는 아니다. 애매한 항목은 가장 보수적인 쪽으로 구현한다.

## 3. 배포·버전 (문서 기준)

- 설치: CocoaPods `pod 'GoogleMLKit/Translate'`. SPM 언급 없음.
- 릴리스 노트의 최신 iOS 항목: GoogleMLKit 9.0.0, MLKitTranslate 8.0.0 (2025-06-27). 이후 iOS 갱신 기록을 찾지 못함 → **Xcode 27·Swift 6·iOS 27 SDK에서 빌드되는지가 가장 큰 불확실성.**
- 최소 iOS: 마이그레이션 문서는 15.5, 릴리스 노트 원문 확인은 못 함.
- "ML Kit iOS APIs only run on 64-bit devices." Apple Silicon 시뮬레이터 지원 여부는 문서에 없음.
- 지원 언어: 개요 페이지 "58 languages", 언어 표는 **59행**. 중국어는 `zh` 하나(간체·번체 구분 없음).
- "Language models are around 30MB" · "Translators can occupy 30MB-150MB when loaded in memory."
- 영어 경유(pivot) 여부: 이번에 읽은 페이지에는 없음 → S3에서 한↔일 품질로 간접 확인.

## 4. 빌드 실측 (2026-12-15, Xcode 27.1, `Spikes/MLKitSpike`)

| 항목 | 결과 |
| --- | --- |
| 설치된 버전 | GoogleMLKit 9.0.0 / MLKitTranslate 8.0.x (CocoaPods) |
| 그대로 빌드 | **실패**: 의존 Pod들의 배포 타깃이 iOS 9~12로 되어 있어 Xcode 27(최소 15.0)이 거부 |
| 해결 | Podfile `post_install`에서 모든 Pod의 `IPHONEOS_DEPLOYMENT_TARGET`을 18.0으로 덮어쓰기 → 실기기용 빌드 성공 |
| 앱 크기 | 실험 앱 Debug 빌드 46MB(최적화 전, ML Kit 포함). Release·App Thinning 후 크기는 실기기 측정 필요 |
| 경고 | GoogleDataTransport·GoogleUtilities가 iOS 17.4에서 지원 중단된 SCNetworkReachability 사용(경고만) |
| **시뮬레이터** | **Apple Silicon 시뮬레이터에서 실행 불가.** Pod 설정에 `EXCLUDED_ARCHS[sdk=iphonesimulator*] = arm64`가 들어 있음 |
| Swift 6 | 콜백 API를 감싸는 코드에서 메인 액터 관련 경고 → continuation 래핑으로 해결 가능 |

### 설계 영향

- ML Kit를 본 앱에 그대로 넣으면 **시뮬레이터 빌드·UI 테스트 전체가 막힌다.** 해결안:
  1. (권장) ML Kit 의존을 별도 타깃(`MLKitBridge` 프레임워크)에 격리하고 실기기 빌드에서만 링크. 시뮬레이터에서는 `#if canImport(MLKitTranslate)`로 엔진을 빼고 가짜 엔진으로 테스트.
  2. 시뮬레이터 빌드 설정에서 Pod 링크 플래그를 제거(`OTHER_LDFLAGS[sdk=iphonesimulator*]`).
- Google 지표 전송(GoogleDataTransport)이 들어오는 것이 확인됨 → `docs/01` §5 고지와 개인정보 라벨 방침 그대로 유지.

## 5. 실측으로 남은 것

- [x] Xcode 27.1에서 CocoaPods + XcodeGen 빌드 성공 여부, 경고 (§4)
- [ ] 앱 용량 증가분, 언어 모델 실제 크기
- [ ] 번역기 로드 시 메모리 최고치
- [ ] ML Kit 초기화 전·후 네트워크 요청 목록(프록시 또는 Instruments)
- [ ] 비행기 모드에서 지표 전송 실패가 번역을 막지 않는지
- [x] arm64 시뮬레이터 실행 여부 → 불가 (§4)
