# 08. 통합 테스트 목록

개발하면서 함께 늘려 가는 목록이다. 기능을 추가할 때 여기에 항목을 먼저 적고, 자동 테스트를 붙인다.

- **자동(UI)**: 시뮬레이터 + 가짜 엔진(`-ui-testing`). `Tests/ZeroTranslatorUITests`. `/test ui`로 실행.
- **자동(단위)**: 모델·저장소·라우팅. `Tests/ZeroTranslatorTests`, `Packages/FTCore`. `/test`로 실행.
- **실기기**: 진짜 엔진·오프라인·권한. 순서는 `docs/05-device-test-checklist.md`. 결과는 아래 표의 "실기기" 칸에 날짜와 함께 적는다.

상태: ✅ 통과 · ❌ 실패 · ⏳ 미실행 · — 해당 없음

## 텍스트 번역·비교 (Phase 1)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-01 | 입력하면 잠시 뒤 자동으로 번역이 나온다 | UI `testTypingShowsTranslation` | ✅ | ⏳ |
| IT-02 | 비교를 누르면 다른 엔진 결과가 차례로 채워지고, "이걸로 쓰기"로 위 결과가 바뀐다 | UI `testCompareShowsOtherEnginesAndUseThisPromotes` | ✅ | ⏳ |
| IT-03 | 맞바꾸기를 누르면 언어가 바뀌고 번역문이 입력으로 올라간다 | UI `testSwapMovesResultIntoInput` | ✅ | ⏳ |
| IT-04 | 지우기를 누르면 결과가 사라지고 붙여넣기·최근 번역이 보인다 | UI `testClearEmptiesInputAndShowsRecent` | ✅ | ⏳ |
| IT-05 | 받아야 하는 언어를 고르면 받기 안내 → 받기 → 번역 | UI `testLanguageNeedingDownloadShowsDownloadThenTranslates` | ✅ | ⏳ (Apple 시스템 시트) |
| IT-06 | 복사하면 "복사했어요"와 햅틱 | UI `testCopyShowsConfirmation` | ✅ | ⏳ |
| IT-07 | 번역이 기록에 남고, 기록을 누르면 번역 화면에 다시 열린다 | UI `testHistoryKeepsTranslationAndReopensIt` | ✅ | ⏳ |
| IT-08 | 크게 보기 → 닫기 | UI `testExpandShowsLargeTextAndCloses` | ✅ | ⏳ |
| IT-09 | 자동 감지: 일본어를 붙여넣으면 "일본어 (감지됨)"으로 번역 | 단위 `autoDetectFindsJapanese` | ✅ | ⏳ |
| IT-10 | "이걸로 쓰기"로 고른 엔진이 다음 번역부터 기본이 된다 | 단위 `usingAlternativePromotesItAndRemembersPreference` | ✅ | ⏳ |
| IT-11 | 비교는 누를 때만 다른 엔진을 실행한다(배터리·메모리) | 단위 `comparisonRunsEnginesOnlyWhenAsked` | ✅ | ⏳ |
| IT-12 | 같은 문장을 이어서 입력하면 기록이 한 건만 남는다 | 단위 `typingTheSameSentenceKeepsOneRecord` | ✅ | ⏳ |
| IT-13 | 기록이 1,000건을 넘으면 즐겨찾기가 아닌 오래된 것부터 지운다 | 단위 `limitDropsOldestNonFavorites` | ✅ | — |
| IT-14 | 앱을 다시 켜도 언어 쌍이 유지된다 | 단위 `choicePersistsAcrossLaunches` | ✅ | ⏳ |
| IT-15 | 첫 설치 직후에도 기록이 디스크에 저장된다(앱 재실행 후 남아 있음) | — (첫 설치에서 저장 폴더가 없던 버그 수정, 2026-12-15) | — | ⏳ |
| IT-16 | 비행기 모드에서 받은 언어 번역 | — | — | ⏳ |
| IT-17 | Apple Intelligence 기기에서 고품질이 기본, 비교에 일반 모드가 따로 나온다 | 단위 라우터 테스트 | ✅ | ⏳ |
| IT-18 | Apple Intelligence 없는 기기에서 고품질 항목이 비교 목록에 없다 | 단위 `olderDeviceFallsBackToStandard` | ✅ | ⏳ |
| IT-19 | 아랍어 결과가 오른쪽 정렬로 보인다 | — | — | ⏳ |
| IT-20 | 다크 모드가 기본이고 설정에서 라이트·시스템으로 바꿀 수 있다 | 단위 `appearanceDefaultsToDark` | ✅ | ⏳ |
| IT-21 | 글자 크기 최대에서 잘리거나 겹치지 않는다 | 미리보기(XXL) | — | ⏳ |
| IT-22 | 기기 언어가 한국어가 아니면 첫 실행 도착 언어가 한국어다 | 단위 `defaultTargetFollowsDeviceLanguage` | ✅ | ⏳ |
| IT-23 | 결과 카드의 별을 누르면 즐겨찾기가 되고 기록의 즐겨찾기에 보인다 | 단위 `favoriteMarksCurrentHistoryRecord` | ✅ | ⏳ |
| IT-24 | 키보드가 올라와 있어도 비교 버튼이 시스템 버튼에 가리지 않는다 | 스크린샷 확인(완료 버튼을 입력 카드 안으로 옮김) | ✅ | ⏳ |

## 음성·대화 (Phase 2)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-25 | 자동 감지 상태에서 음성 버튼 → 말할 언어 선택 → 바로 듣기 → 말이 끝나면 번역 | UI `testVoiceInputAsksLanguageThenTranslates` | ✅ | ⏳ |
| IT-26 | 대화 모드: 내 쪽·상대 쪽이 번갈아 말하면 서로의 언어로 보이고, 닫을 때 저장을 묻는다 | UI `testConversationBothSidesTranslate` | ✅ | ⏳ |
| IT-27 | 앱 실행 → 첫 화면 (기기 Release 목표 1초). 시뮬레이터 Release 실측 2026-12-15: 1.9~2.8초(이 중 1.1~1.6초는 시뮬레이터 프로세스 시작 비용, 앱 초기화 0.08초, 첫 그리기 0.75초) | UI `testLaunchCompletesAndReportsTime`(멈춤 감지용) + `FT_TRACE_LAUNCH=1` 추적 | ✅ | ⏳ |
| IT-28 | 입력 → 결과 표시까지 (가짜 엔진 2.5초 미만, 기기 목표 1초) | UI `testTypingToResultUnderOneAndAHalfSeconds` | ✅ | ⏳ |
| IT-29 | 1.5초 동안 말이 없으면 듣기가 끝나고 번역된다 | 단위 `silenceEndsListeningAndDeliversText` | ✅ | ⏳ |
| IT-30 | 권한을 거부하면 설정 열기 안내, 다른 기능은 정상 | 단위 `permissionDeniedReportsFailure` | ✅ | ⏳ |
| IT-31 | 기기 내 인식이 안 되는 언어는 음성 버튼이 숨겨진다 | 단위 `unsupportedLanguageReportsFailure` + 화면 | ✅ | ⏳ |
| IT-32 | 음성 인식이 안 되는 쪽은 대화 모드에서 키보드로 입력한다 | 단위 `typedInputWorksForSidesWithoutSpeech` | ✅ | ⏳ |
| IT-33 | 마주보기가 기본이고, 바꾼 배치를 다음에도 기억한다 | 단위 `layoutDefaultsToFaceToFaceAndIsRemembered` | ✅ | ⏳ |
| IT-34 | 상대 쪽 안내 문구·마이크 버튼이 상대 언어로 나온다 | 단위 `partnerPromptUsesPartnerLanguage` | ✅ | ⏳ |
| IT-35 | 비행기 모드에서 한국어↔영어 대화 왕복, 말이 끝난 뒤 1.5초 안에 번역 | — | — | ⏳ |
| IT-36 | 읽어주는 소리를 마이크가 다시 받아 적지 않는다 | — | — | ⏳ |
| IT-37 | 설정 > 목소리에서 언어별 목소리를 고르면 미리 들려주고, 이후 읽기에 쓰인다 | — | — | ⏳ |
| IT-38 | 언어 선택 창이 열리자마자 전체 목록이 정렬된 채 보이고 다시 정렬되지 않는다 | 단위 `loadsAllLanguagesConcurrentlyAndCaches` | ✅ | ⏳ |

## ML Kit·Google 표기 (Phase 1)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-39 | 시뮬레이터 빌드에는 ML Kit이 빠지고 실기기 빌드에는 들어간다 | 빌드 + 심볼 확인(실기기 MLKTranslator 115개, 시뮬레이터 0개) | ✅ | — |
| IT-40 | ML Kit 언어(예: 덴마크어)를 고르면 받기 카드에 Google 사용 통계 고지가 보인다 | — | — | ⏳ |
| IT-41 | ML Kit 언어를 받기 전에는 Google로 가는 통신이 0건이다(앱 시작·번역·언어 선택 모두) | — | — | ⏳ (프록시/네트워크 기록) |
| IT-42 | 받은 뒤 비행기 모드에서 한국어→덴마크어 번역, 결과 옆에 "powered by Google Translate" 배지 | UI(가짜 ML Kit로 배지 표시) | ⏳ | ⏳ |
| IT-43 | 다크 모드에서는 흰색 배지, 라이트 모드에서는 컬러 배지 | 에셋 설정 | ✅ | ⏳ |
| IT-44 | 설정 > 번역 엔진과 Google 표기에 면책 문구 전문과 배지가 있다 | — | — | ⏳ |
| IT-45 | 메모리에 ML Kit 번역기는 하나만 올라간다(언어 쌍을 바꿔도 최고치가 계속 늘지 않음) | — | — | ⏳ (Xcode 메모리 게이지) |

## 카메라·사진 (3일차)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-46 | 번역 홈 → 카메라 열기 → 닫기. 실시간 카메라가 안 되는 기기에서는 "사진 고르기"가 주 버튼으로 보인다 | UI `testCameraOpensWithPhotoOptionAndCloses` + 스크린샷 | ✅ | ⏳ |
| IT-49 | 같은 글자가 0.5초 이상 보여야 목록에 오르고, 깜빡이는 글자는 오르지 않는다 | 단위 `TextStabilizerTests` 5개 | ✅ | ⏳ |
| IT-50 | 목록은 위→아래 순서, 다시 비춘 글자는 다시 번역하지 않는다(캐시) | 단위 `reappearingLineIsNotTranslatedAgain` | ✅ | ⏳ |
| IT-51 | 일본어 메뉴판을 비추면 2초 안에 아래 목록에 번역 | — | — | ⏳ |
| IT-52 | 정지 → 목록 고정, 다시 시작 → 갱신 / 1×·2× 확대 / 손전등 | 단위 `pausedModelIgnoresNewFrames` | ✅ | ⏳ |
| IT-53 | 셔터로 찍거나 사진첩·스크린샷을 고르면 번호 표시 + 같은 번호 목록, 고품질 모드로 번역 | — | — | ⏳ |
| IT-54 | ML Kit 언어의 카메라·사진 결과 옆에 Google 배지 | — | — | ⏳ |

## 단어장·다듬기·고치기·홍보 (4일차)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-47 | 결과의 책갈피 → "단어장에 저장했어요" → 단어장 탭에서 복습 → 알아요 → 요약 | UI `testSaveThenReview` | ✅ | ⏳ |
| IT-48 | 더 보기 → 직접 고치기 → 결과가 고친 문장으로 바뀌고 "되돌리기"로 원래 번역 | UI `testEditResultAndRevert` | ✅ | ⏳ |
| IT-55 | 같은 단어를 두 번 저장해도 하나만 남는다 / 문장은 "표현", 짧은 말은 "단어"로 나뉜다 | 단위 `VocabularyStoreTests` | ✅ | — |
| IT-56 | 복습 일정: 알아요 → 3·7·14·30일, 몰라요 → 다음 날 | 단위 `LeitnerSchedulerTests` | ✅ | — |
| IT-57 | 고친 문장과 원래 번역이 기록에 함께 남는다 | 단위 `editReplacesShownResultAndIsKeptInHistory` | ✅ | — |
| IT-58 | Apple Intelligence 기기: 다듬기 버튼 → 더 정중하게/편하게/자연스럽게/다른 표현/문법 설명/내 문장 고치기, "이 문장으로 바꾸기" | — | — | ⏳ |
| IT-59 | Apple Intelligence 미지원·꺼짐 기기: 다듬기 버튼과 비교 목록의 Apple Intelligence 항목이 보이지 않는다 | 시뮬레이터에서 숨김 확인 | ⏳ | ⏳ |
| IT-60 | 다듬기에 질문·지시를 넣어도 답하지 않고 다듬기만 한다(4+ 등급) | — | — | ⏳ |
| IT-61 | 자사 앱 홍보는 설정·기록 맨 아래·복습 완료, 번역 홈 빈 화면 배너(번역 5번 이후 7일에 1회, 닫으면 30일)에만, "광고" 표시와 숨기기, 탭 전 네트워크 0 (1.0 홍보 앱: 미니하우스 id6835686054) | 단위 `bundledAppsAreShown`, `HomePromoTests` | ✅ | ⏳ |

## 다국어 UI (4일차, 12개 언어)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-62 | ko·en·ja·zh-Hans·zh-Hant·pt-BR·es·de·fr·vi·th·id 12개 언어가 모든 문자열을 번역해 담고 있다 | 단위 `LocalizationTests` + `scripts/strings.py --strict` | ✅ | — |
| IT-63 | 목록 밖 언어(예: 아랍어) 기기에서는 영어로 뜬다 | UI `testUnsupportedFallsBackToEnglish` | ✅ | ⏳ |
| IT-64 | 독일어·프랑스어에서 결과 카드 버튼·비교 칩·탭 이름이 잘리지 않는다 (2026-12-15 칩 여백·엔진 줄 바꿈·언어 이름 대문자 수정 후 확인) | UI 스크린샷 `LocalizationScreenshotUITests` | ✅ | ⏳ |
| IT-65 | 권한 문구(마이크·음성 인식·카메라)와 홈 화면 이름이 기기 언어로 나온다 | — | — | ⏳ |
| IT-66 | Google 사용 통계 고지가 12개 언어 모두 원문과 같은 뜻이다(표본 ja·de·vi·zh-Hans 대조 완료) | 수동 대조 | ✅ | — |
| IT-67 | 크래시 회귀: 저장소가 컨테이너를 잡고 있어 테스트·앱에서 SwiftData trap이 없다 | 단위 `VocabularyStoreTests` 전체 | ✅ | — |

## 이후 Phase에서 추가할 항목 (자리만)

- 카메라(Phase 3): 2초 내 목록 표시, 깜빡임 없음, 일시 정지
- 키보드(Phase 4): 전체 접근 없이 동작, 50회 연속 번역 후에도 유지
- 추가 AI 모델(F12): RAM 부족 기기에서 숨김, 받지 않은 사용자 동작 불변

## 단어 찾기·녹음·기록 수정 (4일차 추가)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-68 | 즐겨찾기 0개에서 "즐겨찾기"를 눌러도, 맞는 결과가 없는 검색어를 넣어도 필터·검색창이 남아 되돌아갈 수 있다 | UI `testEmptyFavoritesKeepsFilterAndSearch` | ⏳ | ⏳ |
| IT-69 | 단어장 → 단어 찾기 → 입력 → 뜻 → 저장(중복 저장 안 됨) | UI `testLookUpAndSaveWord` + 단위 `WordLookupTests` | ⏳ | ⏳ |
| IT-71 | 단어 찾기 마이크로 말해서 찾기, 미지원 언어면 마이크 숨김 | — | — | ⏳ |
| IT-72 | "Apple 사전에서 보기"는 정의가 있는 단어에서만 보인다 | — | — | ⏳ |
| IT-73 | Apple Intelligence 기기에서 뜻풀이·예문, 미지원 기기에서 구역 없음 | — | — | ⏳ |
| IT-70 | 번역 홈 → 녹음 → 녹음 화면이 열린다 | UI `testRecordingsScreenOpens` | ⏳ | — |
| IT-74 | 녹음 시작(첫 회 안내) → 말하면 문장별 원문·번역이 시간과 함께 쌓임 → 중요 표시 → 일시 정지·재개 → 끝내기·제목 → 목록에 저장 | — | — | ⏳ |
| IT-75 | 저장한 녹음에서 문장을 누르면 그 시점부터 재생, 문장 고치기, 녹음 파일만 지우기 | — | — | ⏳ |
| IT-76 | PDF·Markdown·녹음 파일 공유(파일 앱에 저장해서 열어 보기) | 단위 `markdownHasTranscriptBookmarksAndAttribution`, `pdfHasPagesForLongText` | ⏳ | ⏳ |
| IT-77 | Apple Intelligence 기기: 요약·핵심·할 일 만들기, `기기 안 AI 요약` 표시 | 단위 `longTranscriptsAreChunked` | ⏳ | ⏳ |
| IT-78 | 화면 잠금·다른 앱 전환 중에도 녹음이 이어진다(받아쓰기는 화면이 켜져 있을 때 보장) | — | — | ⏳ |
| IT-79 | 비행기 모드에서 10분 녹음·받아쓰기·번역이 끊기지 않는다 | — | — | ⏳ |

## 음성 대체 경로·팁·단어 사전·단어 누르기 (2026-12-15 추가)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-84 | 음성 버튼 → 3초쯤 뒤에 말을 시작해도 끊기지 않고 번역 / 아무 말도 안 하면 "아무 말도 듣지 못했어요" | 단위 `firstWordsLaterThanSilenceTimeoutAreNotCutOff`, `hearingNothingTellsTheUser` | ✅ | ⏳ |
| IT-85 | SpeechTranscriber를 못 쓰는 기기·언어는 기존 인식기로 받아쓰기(설정 > 정보에 표시) | 단위 `usesLegacyWhenAnalyzerCannotHandleTheLanguage` | ✅ | ⏳ (iPhone 12 Pro) |
| IT-86 | 녹음 중 인식기가 끊겨도 받아쓰기가 이어지고 문장이 중복되지 않는다 | 단위 `continuousListeningSurvivesARecognizerDrop` | ✅ | ⏳ |
| IT-87 | 비교 목록에 Apple Intelligence가 없다 | 단위(FTCore 라우터) | ✅ | ⏳ |
| IT-80 | 단어장 사전: 뜻 후보를 탭해서 고른다(엔진 이름·Google 배지) | UI `testLookUpAndSaveWord` | ⏳ | ⏳ |
| IT-81 | 고른 뜻을 직접 고친 뒤 저장하면 고친 뜻이 "단어" 칸에 저장된다 | 단위 `choosingAndEditingTheMeaningIsWhatGetsSaved` | ⏳ | ⏳ |
| IT-88 | Apple Intelligence 미지원 기기: AI 뜻풀이 구역이 없다 / 지원 기기: 품사 + 번호 뜻, 탭하면 뜻으로 선택 | 단위 `aiDefinitionHiddenWithoutAppleIntelligence` | ⏳ | ⏳ (12 Pro: 없음, 17: 있음) |
| IT-83 | 번역 후 원문 단어를 누르면 사전 팝업 → 저장 → 단어장 "찾아본 단어"에 남는다 | UI `testTapWordInOriginalShowsMeaningAndIsKept` | ⏳ | ⏳ |
| IT-89 | 카메라: 화면 글자·아래 목록 원문·사진 원문을 누르면 단어 목록 → 단어 누르면 사전 카드 | — | — | ⏳ |
| IT-90 | 사용 팁: 각 기능을 처음 만날 때 한 번만, 번역 홈은 한 번에 하나, 설정 "사용 팁 다시 보기" 후 다시 실행하면 다시 보임 | UI 테스트는 팁을 숨김 | — | ⏳ |
| IT-91 | 키보드 팁: 처음 입력할 때 "완료" 또는 아래로 쓸어내리기 안내, 단어장·기록에서도 쓸어내리면 키보드가 내려간다 | — | — | ⏳ |
| IT-82 | 네 탭 위 간격이 같고 제목이 모두 작은 인라인 제목이다 | UI `testTabTopsLineUp` 스크린샷 | ✅ | ⏳ |
| IT-92 | 60분 화면 꺼짐 녹음(iPhone 12 Pro): 배터리 소모·발열·누락 문장 기록, 60분 이후에도 계속 녹음 | — | — | ⏳ |
| IT-93 | 기기별 작업량: 메모리·발열 조합마다 카메라 줄 수·비교 엔진 수·문서 파트·녹음 중 번역·AI 허용이 표대로 | 단위 `DeviceBudgetTests` | ✅ | — |
| IT-94 | 뜨거울 때(`-heat serious`) 카메라 안내가 보이고 비교 버튼이 숨는다 | — | — | ⏳ |
| IT-95 | 녹음 중 앱이 강제 종료돼도 다음 실행에서 녹음과 문장이 남는다 | 단위 `interruptedRecordingIsRecoveredOnLaunch` | ⏳ | ⏳ |
| IT-96 | 실기기 발열 시험(카메라 5분·녹음 60분)에서 앱 종료·고온 경고 없음 | — | — | ⏳ (`05` §14) |

| IT-97 | 첫 설치(팁 보임)·자동 감지 상태에서 음성 버튼 첫 탭에 언어 선택 시트가 뜬다. 팁은 모두 화면 안 인라인(팝오버 없음) | UI `testVoiceButtonWorksWhileTipIsShowing` (`-ui-testing-tips`) | ✅ | ⏳ (iPhone 17에서 재현됐던 버그) |
| IT-100 | 번역 홈·단어 찾기 음성은 멈추기를 누를 때만 끝난다(긴 침묵에도 계속), 빨간 멈추기 + 경과 시간 | 단위 `manualListeningOutlastsLongPauses` | ✅ | ⏳ |
| IT-101 | 수동 음성에서 30초 동안 아무 말 없으면 "아무 말도 듣지 못했어요"로 종료 | 단위 `manualListeningWithNothingSaidEnds` | ✅ | ⏳ |
| IT-102 | 인식기가 중간에 스스로 끝나도 이어 붙여 계속 듣는다 | 단위 `manualListeningContinuesAfterTheRecognizerEnds` | ✅ | ⏳ |
| IT-103 | 듣는 중 홈으로 나가거나 화면을 끄면 들은 데까지 끝나고 번역 | — | — | ⏳ |
| IT-104 | 같은 언어에서 SpeechAnalyzer가 두 번 연속 아무것도 못 들으면 SFSpeechRecognizer로 전환, 설정에 buffers·results 표시 | 단위 `silentNewerRecognizerHandsOverToTheOlderOne` | ✅ | ⏳ (iPhone 17) |
| IT-105 | 단어 뜻은 사용자 언어로(한국어 기기 "Perjury" → 위증), 기본 도착 언어 = 사용자 언어, 한국어 입력은 그 번역만 영어로 | 단위 `meaningIsInTheUsersLanguageNotTheTranslateTarget`, `inputAlreadyInTheTargetGoesToThePartnerLanguage` | ✅ | ⏳ |
| IT-106 | 같은 문장을 다시 번역하면 기록이 두 건이 되지 않고 맨 위로 올라온다 | 단위 `sameTextLaterMovesExistingRecordToTop` | ✅ | ⏳ |
| IT-98 | 입력 칸 글자 선택 시 복사 메뉴, 복사 버튼 | UI `testInputCanBeCopied` | ✅ | ⏳ |
| IT-99 | 단어장 검색: 입력 중 결과가 자동으로 펼쳐지고, 없으면 "단어장에 없어요" + 사전에서 찾기 | UI `testVocabularySearchSaysWhenNothingIsSaved` | ✅ | ⏳ |
| IT-115 | 아무 말도 인식 안 됨 → 원인·해결 안내 + [다시 말하기] + [준비 상태 보기] → 설정의 준비 상태 화면 | UI `testNothingHeardOffersFixesAndReadiness` | ⏳ | ⏳ |
| IT-116 | 설정 맨 위 준비 상태: 문제 항목 빨간 점·그 자리 해결, 전체 화면에 권한·언어별 음성 모델·Apple Intelligence | UI `testSettingsShowsReadiness` | ⏳ | ⏳ (12 Pro: AI 미지원 표시) |
| IT-117 | 같은 실패 2번 연속이면 [인식 방식 바꾸기]가 첫 버튼, 누르면 다른 인식기로 다시 듣기 | 단위 `repeatedFailureIsCounted`, `chosenRecognizerIsUsed` | ⏳ | ⏳ (iPhone 17) |
| IT-118 | iOS 설정에서 권한을 켜고 앱으로 돌아오면 준비 상태가 바로 갱신 | — | — | ⏳ |
| IT-119 | 음성 입력이 안 되는 언어(예: 덴마크어 받아쓰기 언어 미설치)에서 마이크가 흐리게 보이고, 누르면 이유·[자동 감지로 듣기]·[말할 언어 바꾸기] | — | — | ⏳ |
| IT-120 | 받아쓰기 언어를 iOS 설정에서 추가하고 돌아오면 마이크가 다시 켜진다 | — | — | ⏳ |
| IT-121 | 지역 없는 언어 코드(da, sv, fi 등)도 음성 인식 로캘로 맞게 바뀐다(da → da-DK) | — | — | ⏳ (덴마크어 실기기) |
| IT-122 | 녹음 문장이 시간 아닌 문장 끝(. ? !)에서 나뉘고, 쉬지 않고 28초 넘으면 한 번 끊긴다 | 단위 `recordingsAreSplitIntoSentences` | ✅ | ⏳ |
| IT-123 | 자동 감지 음성: 한국어+영어 동시 인식으로 "Hi, how are you" → 영어, "안녕하세요" → 한국어 | 단위 `LanguageChooserTests`, `simultaneousListeningFollowsTheLanguageSpoken` | ✅ | ⏳ (iPhone 17) |

| IT-124 | 카메라에서 글자를 인식해 번역해도 앱이 꺼지지 않는다(Apple 번역 언어가 아직 없으면 시스템 다운로드 시트 대신 앱 안내) | — | — | ⏳ (iPhone 17) |
| IT-125 | 사진 번역: 줄바꿈된 문장이 한 문단으로 합쳐지고, 하이픈·중국어·일본어 줄은 공백 없이 이어진다 | 단위 `PhotoParagraphTests` | ✅ | ⏳ |
| IT-126 | 단어장 사전에서 철자 틀린 단어("Astonaut")는 고친 철자(Astronaut)로 찾고 저장, [입력한 대로 찾기]로 되돌림 | 단위 `misspelledWordsAreFixed` | ✅ | ⏳ |
| IT-127 | 번역 화면: 철자 틀린 한 단어는 자동으로 고쳐 번역, 문장은 "이것을 찾으셨나요?" 제안 | 단위 `misspelledWordsAreFixed` | ✅ | ⏳ |
| IT-128 | 대화: 말을 멈추면 약 1초 안에 번역되고 바로 소리로 읽어 준다 | — | — | ⏳ (iPhone 17) |
| IT-129 | 카메라 화면에서 글자 영역을 탭하면 번역문이 먼저 나오고, 그 아래 원문과 단어 칩이 있으며 단어를 누르면 사전 뜻 | — | — | ⏳ (iPhone 17) |
| IT-130 | 저장된 녹음 상세에서 원문 단어를 누르면 사전 팝업(문장 언어 기준), 단어 밖을 누르면 그 문장부터 재생 | — | — | ⏳ (iPhone 17) |
| IT-131 | 녹음 후처리: 번역이 끝나면 "AI가 번역을 다듬고 있어요" 표시 후 Apple Intelligence가 번역문을 다듬는다(글자 체계·길이가 크게 바뀐 결과는 버림) | 단위 `implausibleTranslationReviewsAreDropped` | ✅ | ⏳ (iPhone 17) |
| IT-132 | 설정 맨 아래 "Appscape" 섹션(앱 평가하기·앱 공유하기·개인정보 처리방침)과 "Appscape의 다른 앱"(미니하우스 아이콘·소개·[받기] → App Store 오버레이) | UI `testSettingsListsMoreApps` | ✅ | ⏳ (출시 후 평가 링크) |
