# 08. 통합 테스트 목록

개발하면서 함께 늘려 가는 목록이다. 기능을 추가할 때 여기에 항목을 먼저 적고, 자동 테스트를 붙인다.

- **자동(UI)**: 시뮬레이터 + 가짜 엔진(`-ui-testing`). `Tests/FreeTranslatorUITests`. `/test ui`로 실행.
- **자동(단위)**: 모델·저장소·라우팅. `Tests/FreeTranslatorTests`, `Packages/FTCore`. `/test`로 실행.
- **실기기**: 진짜 엔진·오프라인·권한. 순서는 `docs/05-device-test-checklist.md`. 결과는 아래 표의 "실기기" 칸에 날짜와 함께 적는다.

상태: ✅ 통과 · ❌ 실패 · ⏳ 미실행 · — 해당 없음

## 텍스트 번역·비교 (Phase 1)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-01 | 입력하면 잠시 뒤 자동으로 번역이 나온다 | UI `testTypingShowsTranslation` | ⏳ | ⏳ |
| IT-02 | 비교를 누르면 다른 엔진 결과가 차례로 채워지고, "이걸로 쓰기"로 위 결과가 바뀐다 | UI `testCompareShowsOtherEnginesAndUseThisPromotes` | ⏳ | ⏳ |
| IT-03 | 맞바꾸기를 누르면 언어가 바뀌고 번역문이 입력으로 올라간다 | UI `testSwapMovesResultIntoInput` | ⏳ | ⏳ |
| IT-04 | 지우기를 누르면 결과가 사라지고 붙여넣기·최근 번역이 보인다 | UI `testClearEmptiesInputAndShowsRecent` | ⏳ | ⏳ |
| IT-05 | 받아야 하는 언어를 고르면 받기 안내 → 받기 → 번역 | UI `testLanguageNeedingDownloadShowsDownloadThenTranslates` | ⏳ | ⏳ (Apple 시스템 시트) |
| IT-06 | 복사하면 "복사했어요"와 햅틱 | UI `testCopyShowsConfirmation` | ⏳ | ⏳ |
| IT-07 | 번역이 기록에 남고, 기록을 누르면 번역 화면에 다시 열린다 | UI `testHistoryKeepsTranslationAndReopensIt` | ⏳ | ⏳ |
| IT-08 | 크게 보기 → 닫기 | UI `testExpandShowsLargeTextAndCloses` | ⏳ | ⏳ |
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
| IT-23 | 결과 카드의 별을 누르면 즐겨찾기가 되고 기록의 즐겨찾기에 보인다 | 단위 `favoriteMarksCurrentHistoryRecord` | ⏳ | ⏳ |
| IT-24 | 키보드가 올라와 있어도 비교 버튼이 시스템 버튼에 가리지 않는다 | 스크린샷 확인 | ⏳ | ⏳ |

## 음성·대화 (Phase 2)

| ID | 시나리오 | 자동 | 자동 결과 | 실기기 |
| --- | --- | --- | --- | --- |
| IT-25 | 자동 감지 상태에서 음성 버튼 → 말할 언어 선택 → 바로 듣기 → 말이 끝나면 번역 | UI `testVoiceInputAsksLanguageThenTranslates` | ⏳ | ⏳ |
| IT-26 | 대화 모드: 내 쪽·상대 쪽이 번갈아 말하면 서로의 언어로 보이고, 닫을 때 저장을 묻는다 | UI `testConversationBothSidesTranslate` | ⏳ | ⏳ |
| IT-27 | 앱 실행 → 입력 가능까지 (시뮬레이터 4초 미만, 기기 목표 1초) | UI `testLaunchToInputUnderTwoSeconds` | ⏳ | ⏳ |
| IT-28 | 입력 → 결과 표시까지 (가짜 엔진 2.5초 미만, 기기 목표 1초) | UI `testTypingToResultUnderOneAndAHalfSeconds` | ⏳ | ⏳ |
| IT-29 | 1.5초 동안 말이 없으면 듣기가 끝나고 번역된다 | 단위 `silenceEndsListeningAndDeliversText` | ✅ | ⏳ |
| IT-30 | 권한을 거부하면 설정 열기 안내, 다른 기능은 정상 | 단위 `permissionDeniedReportsFailure` | ✅ | ⏳ |
| IT-31 | 기기 내 인식이 안 되는 언어는 음성 버튼이 숨겨진다 | 단위 `unsupportedLanguageReportsFailure` + 화면 | ✅ | ⏳ |
| IT-32 | 음성 인식이 안 되는 쪽은 대화 모드에서 키보드로 입력한다 | 단위 `typedInputWorksForSidesWithoutSpeech` | ✅ | ⏳ |
| IT-33 | 마주보기가 기본이고, 바꾼 배치를 다음에도 기억한다 | 단위 `layoutDefaultsToFaceToFaceAndIsRemembered` | ✅ | ⏳ |
| IT-34 | 상대 쪽 안내 문구·마이크 버튼이 상대 언어로 나온다 | 단위 `partnerPromptUsesPartnerLanguage` | ✅ | ⏳ |
| IT-35 | 비행기 모드에서 한국어↔영어 대화 왕복, 말이 끝난 뒤 1.5초 안에 번역 | — | — | ⏳ |
| IT-36 | 읽어주는 소리를 마이크가 다시 받아 적지 않는다 | — | — | ⏳ |
| IT-37 | 설정 > 목소리에서 언어별 목소리를 고르면 미리 들려주고, 이후 읽기에 쓰인다 | — | — | ⏳ |
| IT-38 | 언어 선택 창이 열리자마자 전체 목록이 정렬된 채 보이고 다시 정렬되지 않는다 | 단위 `loadsAllLanguagesConcurrentlyAndCaches` | ⏳ | ⏳ |

## 이후 Phase에서 추가할 항목 (자리만)

- 카메라(Phase 3): 2초 내 목록 표시, 깜빡임 없음, 일시 정지
- 키보드(Phase 4): 전체 접근 없이 동작, 50회 연속 번역 후에도 유지
- 단어장(Phase 5): 저장·복습 일정
- 추가 AI 모델(F12): RAM 부족 기기에서 숨김, 받지 않은 사용자 동작 불변
- 자사 앱 홍보(F11): 번역 홈·카메라·대화·키보드에 없음, 탭 전 네트워크 0
- ML Kit(S2 후): 결과 옆 Google 배지, 받기 전 네트워크 0
