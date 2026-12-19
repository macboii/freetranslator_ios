# 08. App Store 등록 문구 (ASO)

작성일 2026-12-15 · 상태: 1.0 초안 · 범위는 `04` "5일 출시 계획"의 1.0 기준

## 1. 원칙

핵심 메시지 세 가지를 앞세운다(`01` §1 셀링 포인트): **100% 무료 · 기기 안에서(온디바이스) 오프라인 · 부드러움.**

### 심사 지침상 어디에 무엇을 쓸 수 있나

| 칸 | 길이 | "무료·Free" | 비고 |
| --- | --- | --- | --- |
| 앱 이름 | 30자 | 넣지 않음 | 지침 2.3.7(가격 정보로 메타데이터 채우기 금지) |
| 부제 | 30자 | 넣지 않음 | 2.3.7 |
| 키워드 | 100자 | **넣지 않음** | 2.3.7이 가격 정보를 명시. 경쟁 앱·회사 이름(Papago, Google, DeepL 등)도 금지 |
| 프로모션 텍스트 | 170자 | 사용 가능 | 심사 없이 언제든 바꿀 수 있음 |
| 설명 | 4000자 | 사용 가능 | 사실이어야 함(구독·인앱 결제가 없으므로 사실) |
| 스크린샷 문구 | — | 1장 정도 사용 | 과장·가격 강조 배지는 피한다 |

### 사실과 맞춰야 하는 표현 (과장하면 반려·신고 사유)

- "오프라인": **언어를 받은 뒤에는** 인터넷 없이 동작. 처음 언어를 받을 때는 인터넷이 필요하다고 함께 쓴다.
- **광고에 대해서는 아무것도 약속하지 않는다**("광고 없음", "방해 광고 없음" 모두 금지). 이후 버전에 광고가 들어갈 수 있다(2026-12-15 사용자 결정).
- "어떤 데이터도 나가지 않는다"고 단정하지 않는다(`privacy-offline` 규칙). "번역 내용·음성·사진은 기기 밖으로 보내지 않아요"로 쓴다.
- 1.0에 없는 기능(키보드, 이어폰 통역)을 쓰지 않는다. 녹음·회의록, 단어 사전, 문서 번역은 1.0에 들어갔다(2026-12-16 대조). 1.0은 59개 언어(Apple 19 + Google ML Kit 40). ML Kit 언어는 Google 번역 사용과 Google 사용 통계를 반드시 함께 적는다.
- AI 다듬기·고품질 번역은 **Apple Intelligence 지원 기기에서만**이라고 적는다.
- 다른 회사·앱 이름을 비교 대상으로 쓰지 않는다.

## 2. 한국어 (대한민국 스토어)

**앱 이름** (18자)
```
Zero 번역기: 온디바이스 AI
```
영어 스토어 이름 `Zero Translator: On-Device AI`와 같은 뜻. 한국 사용자가 가장 많이 검색하는 "번역기"를 이름에 넣는다 **[제안, 영어 이름 그대로 쓸 수도 있음]**.

**부제** (20자)
```
오프라인 AI 번역, 가입 없이 술술
```

**키워드** (100자 이내, 쉼표 뒤 공백 없음, 이름·부제에 있는 단어는 뺌)
```
녹음,받아쓰기,통역기,카메라번역,음성번역,사진번역,대화,해외여행,일본어,영어,중국어,회화,단어장,메뉴판,스페인어,프랑스어,독일어,베트남어,태국어,러시아어
```

**프로모션 텍스트** (170자 이내)
```
모든 기능이 완전 무료예요. 언어를 한 번 받아 두면 인터넷 없이 번역하고, 녹음은 실시간으로 받아쓰며 줄마다 번역해요. 카메라·대화·사진까지 모두 iPhone 안에서 부드럽게.
```

**설명**
```
평생 무료. 로그인 없이. 인터넷 없이.

Zero Translator는 iPhone 안에서 바로 번역하는 번역기예요.
언어를 한 번 받아 두면 비행기 안, 로밍이 없는 해외, 와이파이가 없는 곳에서도 번역할 수 있어요.

■ 100% 무료
· 모든 기능 무료, 횟수 제한 없음
· 구독·인앱 결제 없음

■ 기기 안에서 처리(온디바이스)
· 번역, 음성 인식, 카메라 글자 인식, 녹음 받아쓰기를 모두 iPhone 안에서 처리해요
· 번역할 글, 음성, 사진, 녹음을 우리 서버로 보내지 않아요(서버 자체가 없어요)
· 로그인·계정이 필요 없어요

■ 빠르고 부드럽게
· 입력하면 바로 번역, 대화에서는 말을 멈추면 바로 번역해 읽어 줘요
· 앱이 가볍고, 오래된 iPhone에서도 매끄럽게

■ 주요 기능
· 텍스트 번역: 언어 자동 감지, 철자 틀린 단어 바로잡기, 크게 보기
· 번역 비교: 같은 문장을 기기 안의 여러 번역 방식으로 비교하고 마음에 드는 결과 선택
· 음성 번역과 읽어주기: 목소리와 읽기 속도 선택
· 마주보기 대화: iPhone을 사이에 두고 각자 자기 언어로 말하면 번역해 바로 읽어 줘요
· 카메라 번역: 메뉴판·간판을 비추면 바로 번역. 글자 영역을 탭하면 그 부분의 번역과 단어 뜻
· 사진·스크린샷·문서 번역
· 녹음·회의록
  – 녹음하는 동안 실시간 받아쓰기와 줄마다 번역
  – 한국어와 영어처럼 섞어 말해도 문장마다 언어를 알아서 받아써요
  – 저장하면 녹음 파일 전체로 다시 받아쓰고, AI가 받아쓰기와 번역을 검토해 다듬어요(iOS 26 이상, AI 교정은 Apple Intelligence 지원 기기)
  – 문장을 누르면 그 부분부터 재생, 단어를 누르면 사전
  – 요약·할 일 정리(Apple Intelligence 지원 기기), 문서로 공유
· 단어 사전과 단어장: 뜻 찾기, 복습 카드, 나만의 표현 모음
· 다듬기(Apple Intelligence 지원 기기): 존댓말·반말, 다른 표현, 내 문장 고치기, 문법 설명
· 번역 기록, 별표 하나로 저장

■ 지원 언어
한국어, 영어, 일본어, 중국어(간체·번체), 스페인어, 프랑스어, 독일어, 이탈리아어, 포르투갈어, 러시아어, 아랍어, 힌디어, 인도네시아어, 태국어, 베트남어, 터키어, 폴란드어, 네덜란드어, 우크라이나어
· 처음 언어를 받을 때만 인터넷이 필요해요
· 음성·카메라 기능은 언어에 따라 지원 범위가 달라요

■ 앱 화면 언어
영어, 한국어, 일본어, 중국어(간체), 중국어(번체), 포르투갈어(브라질), 스페인어, 독일어, 프랑스어, 베트남어, 태국어, 인도네시아어
다른 언어로 설정된 기기에서는 영어로 표시돼요.

■ 개인정보
번역 기록과 단어장은 이 iPhone에만 저장되고, 어디로도 동기화하지 않아요.

■ Google 번역으로 40개 언어 추가
덴마크어, 스웨덴어, 그리스어, 히브리어 등 40개 언어는 Google 번역(Google Translate)으로 번역해요. 앱 안에서 언어별로 받아 두면(약 30MB) 인터넷 없이 iPhone 안에서 번역돼요. 이 언어를 처음 받을 때부터 Google이 기기 정보와 사용 통계를 받아요(번역하는 글은 받지 않아요). 위 19개 언어만 쓰면 Google과 통신하지 않아요.
Google 번역: https://cloud.google.com/translate
```

**새로운 기능** (1.0)
```
Zero Translator 첫 버전이에요. 인터넷 없이, 무료로 번역해 보세요.
```

## 3. English (U.S. 등 영어 스토어)

**Name** (29)
```
Zero Translator: On-Device AI
```

**Subtitle** (28)
```
Smooth offline AI translator
```

**Keywords** (≤100, 이름에 있는 translator·on-device·ai는 뺌)
```
transcribe,translate,camera,conversation,interpreter,japanese,korean,chinese,spanish,french,travel
```

**Promotional text**
```
Every feature is completely free. Download a language once and translate without internet. Record with a live transcript and line-by-line translation, all on your iPhone.
```

**Description**
```
Free forever. No login. No internet needed.

Zero Translator translates right on your iPhone. Download a language once, then translate on a plane, abroad without roaming, or anywhere without Wi-Fi.

100% FREE
• Every feature, no limits
• No subscriptions, no in-app purchases

ON-DEVICE
• Translation, speech recognition, camera text recognition and recording transcripts all run on your iPhone
• Your text, voice, photos and recordings are not sent to our servers (we don't have any)
• No account needed

FAST AND SMOOTH
• Results as you type; in conversations, the translation is spoken the moment you stop talking
• Lightweight and smooth, even on older iPhones

FEATURES
• Text translation with auto-detect, spelling fixes and full-screen view
• Compare translations from the different on-device translation options and pick the one you like
• Voice translation and read-aloud with voice and speed choices
• Face-to-face conversation: place your iPhone between you, speak your own languages and hear the translation right away
• Camera translation for menus and signs; tap an area of text to translate it and look up its words
• Photo, screenshot and document translation
• Recordings and meeting notes
  – Live transcript while you record, with a translation under every line
  – Mixed languages, like Korean and English, are transcribed sentence by sentence in the right language
  – After saving, the whole recording is transcribed again and AI reviews and polishes the transcript and translation (iOS 26 or later; AI review on Apple Intelligence devices)
  – Tap a sentence to play from there, tap a word to see it in the dictionary
  – Summary and to-dos (Apple Intelligence devices), share as a document
• Dictionary and vocabulary: look up words, review cards, your own phrase collection
• Refine (Apple Intelligence devices): formal or casual tone, alternative wording, fix my sentence, grammar notes
• History, and one star to save anything

LANGUAGES
Korean, English, Japanese, Chinese (Simplified and Traditional), Spanish, French, German, Italian, Portuguese, Russian, Arabic, Hindi, Indonesian, Thai, Vietnamese, Turkish, Polish, Dutch, Ukrainian.
An internet connection is needed only to download a language the first time. Voice and camera support varies by language.

APP LANGUAGE
The app is displayed in English, Korean, Japanese, Simplified Chinese, Traditional Chinese, Portuguese (Brazil), Spanish, German, French, Vietnamese, Thai and Indonesian. On devices set to another language, it appears in English.

PRIVACY
Your history and vocabulary stay on this iPhone and are never synced anywhere.

40 MORE LANGUAGES WITH GOOGLE TRANSLATE
40 more languages, including Danish, Swedish, Greek and Hebrew, are translated with Google Translate. Download each language in the app (about 30 MB) and it translates on your iPhone without internet. From the first download of one of these languages, Google receives device information and usage statistics (not the text you translate). If you use only the 19 languages above, the app does not communicate with Google.
Google Translate: https://cloud.google.com/translate
```

## 4. 스크린샷 문구 (6장, 한국어 / 영어)

| # | 화면 | 한국어 | English |
| --- | --- | --- | --- |
| 1 | 번역 홈 | 완전 무료, 인터넷 없이 번역 | Free. Offline. On-device. |
| 2 | 여러 결과 비교 | 여러 번역을 한눈에 비교 | Compare translations side by side |
| 3 | 마주보기 대화 | 마주 앉아 각자 언어로 대화 | Talk face to face |
| 4 | 카메라 | 메뉴판을 비추면 바로 번역 | Point your camera. Read the menu. |
| 5 | 다듬기 | 존댓말·다른 표현까지 | Refine tone and wording |
| 6 | 단어장 | 번역한 단어로 바로 복습 | Review the words you translated |

- 1번에만 "무료"를 쓰고 나머지는 기능을 보여준다.
- 6.9인치(필수)와 6.5인치 크기. 실제 앱 화면으로 만든다(가짜 결과 금지).

## 5. 출시 전 확인

- [ ] App Store Connect 개인정보 라벨: ML Kit(1.0 포함)가 진단·사용 데이터와 설치 식별자를 Google로 보내므로 "데이터를 수집하지 않음"으로 낼 수 없다. "사용자와 연결되지 않음 / 추적에 사용 안 함"으로 신고(`docs/spikes/S2-mlkit-compliance.md`)
- [ ] 설명의 지원 언어가 앱에서 실제로 받을 수 있는 목록과 같은지(런타임 조회 결과 기준)
- [ ] 1.0에 실제로 들어간 기능만 설명에 남았는지(5일차에 다시 대조)
- [ ] 연령 등급 4+ 설문
- [x] 설명에 Google 번역 사용 문구와 https://cloud.google.com/translate 링크(ML Kit 표기 의무) — 22개 언어 모두 반영, `lint_listing.py`가 검사

## 6. 언어별 등록과 업로드

- **원본은 `scripts/store/listing.json`이다.** 이 문서의 한국어·영어 문안을 옮겨 두었고, 다른 언어도 같은 파일에 있다. 문구를 바꿀 때는 listing.json을 고치고 이 문서는 한국어·영어만 맞춘다.
- 대상 스토어(앱이 번역하는 19개 언어 기준): ko, en-US·en-GB·en-CA·en-AU, ja, zh-Hans, zh-Hant, es-ES, es-MX, fr-FR·fr-CA, de-DE, it, pt-BR, pt-PT, ru, ar-SA, hi, id, th, vi, tr, pl, nl-NL, uk.
- 모든 언어의 설명에 "앱 화면 언어" 단락을 넣는다: UI 12개 언어 목록 + "그 밖의 언어 기기에서는 영어로 표시"(2026-12-15 반영, UI 목록: `01` §1).
- 홈 화면 이름은 UI 12개 언어 모두 `InfoPlist.xcstrings`에 넣는다(예: 일본어 `Zero翻訳`). 그 외 언어 기기는 `Zero Translator`.
- 스크립트(minihouse `tools/store`와 같은 방식, 같은 API 키):
  - `python3 scripts/store/lint_listing.py` — 길이 제한, 이름·부제·키워드의 가격 단어, 경쟁사 이름, 광고 약속, 키워드 형식 검사(네트워크 없음)
  - `uv run --with pyjwt --with cryptography python scripts/store/push_listing.py [빌드번호]` — 전 언어 이름·부제·설명·키워드·프로모션 텍스트, 심사 정보, 카테고리(생산성 / 참고), 저작권을 올린다
- 업로드 전에 필요한 것: App Store Connect에 앱 레코드 생성(API로는 만들 수 없음), 개인정보 처리방침·지원 페이지 주소(`site`), 심사 연락처.

## 7. 스토어 마케팅 자산

1.0(2026-12-16 심사 제출)에 들어간 것:

| 자산 | 상태 | 만드는 법 |
| --- | --- | --- |
| 스크린샷 | 6장 × 39개 언어, 6.9인치(1320×2868) 한 크기만 올리면 작은 화면은 자동 축소 | iPhone 12 Pro에서 `AppStoreScreenshotUITests`로 찍고 `frame_screenshots.swift`로 문구 입힘 → `push_screenshots.py` |
| 제품 페이지 헤더 | 35개 폴더(5244×2950, 3840×1646), 직접 업로드 | `header_image.swift` → `~/Desktop/ZeroTranslator_header/<언어>/` |
| 검색 결과 이미지 | 35개 폴더(5244×2950, 3840×2560, 1920×1280), 직접 업로드 | `SEARCH=1 header_image.swift` → `~/Desktop/ZeroTranslator_search/<언어>/` |

- 헤더·검색 결과는 API로 올리거나 조회할 수 없다. App Store Connect 화면에서 언어별로 올린다.
- 화면을 못 찍은 언어(pt-BR: Apple 포르투갈어 번역 모델을 받지 못함)는 영어 화면을 쓴다. 기기에서 포르투갈어를 받은 뒤 다시 찍으면 바뀐다.

1.0 이후에 할 것:

- [ ] **앱 미리보기 영상(15~30초)** — 다음 업데이트에서 한다. 움직여야 장점이 보이는 기능을 보여 준다.
  - 장면 후보: 카메라로 메뉴판 비추고 탭 → 바로 번역, 녹음하며 받아쓰기·번역이 줄마다 번갈아 나오는 화면, 마주보기 대화
  - 실제 기기에서 화면 녹화(가짜 결과 금지, `-demo` 데이터는 써도 됨). 6.9인치 규격(886×1920 세로)으로 내보낸다.
  - 첫 3초가 자동 재생 미리보기로 쓰이므로 첫 장면에 핵심(오프라인·무료)을 둔다. 소리는 꺼진 채 재생되므로 자막을 넣는다.
  - 대표 언어(ko, en, ja)부터 만들고, 나머지는 영어 영상을 쓴다.
- [ ] iPhone Duo 스크린샷 — 해당 기기 사용자가 늘면 추가(선택)
- [ ] pt-BR 스크린샷·헤더 재촬영(포르투갈어 화면)

## 8. 출시와 웹사이트 (2026-12-19 기준)

- **출시:** 1.0이 2026-12-17 App Store에 나왔다. 무료, iOS 18 이상, 카테고리 생산성. 앱 ID `6847429872`.
  - 한국: https://apps.apple.com/kr/app/id6847429872
  - 미국: https://apps.apple.com/us/app/id6847429872
  - 개발자 페이지: https://apps.apple.com/us/developer/appscape-inc/id1532364137
- **소개 페이지:** https://appscape.io/ko/zero-translator/ (한국 스토어 버튼), https://appscape.io/zero-translator/ (미국 스토어 버튼). '출시 예정' 문구를 내리고 상단에 다운로드 버튼을 넣었다. 홈 제품 카드도 '서비스 중 / Available now'와 App Store 링크로 바꿨다. 웹사이트만 고친 것이라 앱 재제출은 필요 없다. 원본은 `appscape_web` 저장소.
- **개인정보 처리방침·지원 주소는 옮기지 않는다:** `/zero-translator/privacy`, `/zero-translator/support`는 App Store Connect에 등록돼 있다.
- **검색·AI 노출(SEO·AEO):**
  - 소개 페이지 구조화 데이터: MobileApplication(스토어 주소, 출시일, 가격 0, 생산성), FAQPage, BreadcrumbList. 지원 페이지 FAQPage.
  - `https://appscape.io/llms.txt`: 앱 요약과 한·미 스토어 링크(AI 검색용).
  - 검색·AI 봇(Googlebot, 네이버 Yeti, GPTBot, ClaudeBot 등)은 나라별 언어 이동을 건너뛰어 한·영 주소를 각각 그대로 읽는다. 일반 방문자는 한국이면 `/ko/`로 간다.
  - 모든 페이지에 링크 공유 이미지(`og:image`, 큰 카드)가 있다.
- **남은 일:**
  - [ ] Google Search Console·네이버 서치어드바이저에 사이트맵(https://appscape.io/sitemap.xml) 재제출, 소개 페이지 색인 요청 (직접)
  - [ ] 평점이 쌓이면 구조화 데이터에 `aggregateRating`을 넣는다. 지금은 평가 0건이라 넣지 않는다(꾸며 넣기 금지). 이게 있어야 Google 앱 리치 결과가 나온다.
  - [ ] 앱 설명·기능이 바뀌면 소개 페이지 한·영, FAQ, `llms.txt`를 같이 고친다.
