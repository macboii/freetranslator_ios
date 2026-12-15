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
- 1.0에 없는 기능(키보드, 이어폰 통역, 사전, 녹음·회의록)을 쓰지 않는다. 1.0은 59개 언어(Apple 19 + Google ML Kit 40). ML Kit 언어는 Google 번역 사용과 Google 사용 통계를 반드시 함께 적는다.
- AI 다듬기·고품질 번역은 **Apple Intelligence 지원 기기에서만**이라고 적는다.
- 다른 회사·앱 이름을 비교 대상으로 쓰지 않는다.

## 2. 한국어 (대한민국 스토어)

**앱 이름** (19자)
```
Zero 번역기 - 온디바이스 AI
```
영어 스토어 이름 `Zero Translator - On-Device AI`와 같은 뜻. 한국 사용자가 가장 많이 검색하는 "번역기"를 이름에 넣는다 **[제안, 영어 이름 그대로 쓸 수도 있음]**.

**부제** (14자)
```
로그인·인터넷 없이 번역
```

**키워드** (100자 이내, 쉼표 뒤 공백 없음, 이름·부제에 있는 단어는 뺌)
```
오프라인,통역,통역기,카메라번역,음성번역,사진번역,대화,해외여행,일본어,영어,중국어,회화,단어장,메뉴판,스페인어,프랑스어,독일어,베트남어,태국어,러시아어
```

**프로모션 텍스트** (170자 이내)
```
모든 기능이 완전 무료예요. 언어를 한 번 받아 두면 인터넷 없이 번역하고, 번역 내용은 기기 밖으로 나가지 않아요. 해외여행, 공부, 업무 어디서든 가볍고 빠르게.
```

**설명**
```
평생 무료. 로그인 없이. 인터넷 없이.

Zero Translator는 iPhone 안에서 바로 번역하는 무료 번역기예요.
언어를 한 번 받아 두면 비행기 안, 해외 로밍이 없는 곳, 와이파이가 없는 곳에서도 번역할 수 있어요.

■ 100% 무료
· 모든 기능 무료, 횟수 제한 없음
· 구독·인앱 결제 없음

■ 기기 안에서 처리(온디바이스)
· 번역·음성 인식·카메라 인식을 iPhone 안에서 처리해요
· 번역할 글, 음성, 사진을 우리 서버로 보내지 않아요(서버 자체가 없어요)
· 로그인·계정이 필요 없어요

■ 빠르고 부드럽게
· 입력하면 바로 번역
· 앱이 가볍고, 오래된 iPhone에서도 매끄럽게

■ 주요 기능
· 텍스트 번역: 붙여넣기, 언어 자동 감지, 크게 보기
· 여러 번역 결과 비교: 같은 문장을 이 기기의 여러 번역 방식으로 비교하고 마음에 드는 결과를 골라요
· 음성 번역과 읽어주기: 목소리와 읽기 속도 선택
· 마주보기 대화: iPhone을 사이에 두고 두 사람이 각자 자기 언어로 대화
· 카메라 번역: 메뉴판·간판·안내문을 비추면 아래에 번역이 바로 떠요. 화면 정지·확대 지원
· 사진·스크린샷 번역: 사진첩 이미지 속 글자 번역
· 다듬기(Apple Intelligence 지원 기기): 존댓말·반말, 다른 표현, 내 문장 고치기, 문법 설명
· 단어장과 복습 카드, 나만의 표현 모음
· 번역 기록과 즐겨찾기

■ 이런 분께
· 해외여행: 메뉴판, 길 묻기, 가게에서 대화
· 학생: 원서 읽기, 단어 공부, 영작 점검
· 업무: 외국어 메일·자료를 기기 밖으로 보내지 않고 번역

■ 지원 언어
한국어, 영어, 일본어, 중국어(간체·번체), 스페인어, 프랑스어, 독일어, 이탈리아어, 포르투갈어, 러시아어, 아랍어, 힌디어, 인도네시아어, 태국어, 베트남어, 터키어, 폴란드어, 네덜란드어, 우크라이나어
· 처음 언어를 받을 때만 인터넷이 필요해요
· 음성·카메라 기능은 언어에 따라 지원 범위가 달라요

■ 개인정보
번역 기록과 단어장은 이 iPhone에만 저장되고, 어디로도 동기화하지 않아요.
```

**새로운 기능** (1.0)
```
Zero Translator 첫 버전이에요. 인터넷 없이, 무료로 번역해 보세요.
```

## 3. English (U.S. 등 영어 스토어)

**Name** (30 — 최대 길이)
```
Zero Translator - On-Device AI
```

**Subtitle** (24)
```
No login. Works offline.
```

**Keywords** (≤100, 이름에 있는 translator·on-device·ai는 뺌)
```
offline,translate,voice,camera,photo,conversation,interpreter,japanese,korean,spanish,travel
```

**Promotional text**
```
Every feature is completely free. Download a language once and translate without internet. Your text, voice and photos stay on your iPhone.
```

**Description**
```
Free forever. No login. No internet needed.

Zero Translator translates right on your iPhone. Download a language once, then translate on a plane, abroad without roaming, or anywhere without Wi-Fi.

100% FREE
• Every feature, no limits
• No subscriptions, no in-app purchases

ON-DEVICE
• Translation, speech recognition and camera text recognition run on your iPhone
• Your text, voice and photos are not sent to our servers (we don't have any)
• No account needed

FAST AND SMOOTH
• Results as you type
• Lightweight and smooth, even on older iPhones

FEATURES
• Text translation with paste, auto-detect and full-screen view
• Compare translations from the different on-device translation options and pick the one you like
• Voice translation and read-aloud with voice and speed choices
• Face-to-face conversation: place your iPhone between you and talk in your own languages
• Live camera translation for menus and signs, with freeze and zoom
• Photo and screenshot translation
• Refine (Apple Intelligence devices): formal or casual tone, alternative wording, fix my sentence, grammar notes
• Vocabulary list with review cards and your own phrase collections
• History and favorites

LANGUAGES
Korean, English, Japanese, Chinese (Simplified and Traditional), Spanish, French, German, Italian, Portuguese, Russian, Arabic, Hindi, Indonesian, Thai, Vietnamese, Turkish, Polish, Dutch, Ukrainian.
An internet connection is needed only to download a language the first time. Voice and camera support varies by language.

PRIVACY
Your history and vocabulary stay on this iPhone and are never synced anywhere.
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
- 모든 언어의 설명에 "앱 화면은 영어·한국어로 표시"를 넣는다. 앱 UI는 한국어·영어뿐이다.
- 홈 화면 이름은 앱 UI 언어만: 한국어 기기 `Zero 번역기`, 그 외 `Zero Translator`(`App/Resources/InfoPlist.xcstrings`). 다른 언어용 화면 이름을 넣으면 그 언어가 앱 지원 언어로 표시되므로 넣지 않는다.
- 스크립트(minihouse `tools/store`와 같은 방식, 같은 API 키):
  - `python3 scripts/store/lint_listing.py` — 길이 제한, 이름·부제·키워드의 가격 단어, 경쟁사 이름, 광고 약속, 키워드 형식 검사(네트워크 없음)
  - `uv run --with pyjwt --with cryptography python scripts/store/push_listing.py [빌드번호]` — 전 언어 이름·부제·설명·키워드·프로모션 텍스트, 심사 정보, 카테고리(유틸리티 / 여행), 저작권을 올린다
- 업로드 전에 필요한 것: App Store Connect에 앱 레코드 생성(API로는 만들 수 없음), 개인정보 처리방침·지원 페이지 주소(`site`), 심사 연락처.
