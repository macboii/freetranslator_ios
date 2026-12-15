---
name: privacy-audit
description: 오프라인·개인정보 원칙 위반과 표기 누락을 코드에서 찾는다. Phase 종료 시와 출시 전에 실행한다.
---

# 개인정보·오프라인 점검

읽기 전용 점검이다. 고치지 말고 보고한다.

1. 네트워크: `URLSession`, `URLRequest`, `WKWebView`, `NWConnection`, `http://`, `https://` 사용처를 찾는다. 허용 목록(ML Kit 모델 다운로드, 설정 앱 열기 URL, 정보 화면의 외부 링크, 홍보 카드의 App Store 제품 페이지) 밖이면 위반.
2. 의존성: `Podfile`·`Package.swift`·`project.yml`에 ML Kit 번역 외의 서드파티가 있는지.
3. 음성: `SFSpeechRecognizer` 사용처마다 `requiresOnDeviceRecognition = true`가 있는지.
4. 로그: `print(`·`Logger`·`os_log`에 원문·번역문이 들어가는지.
5. 저장: SwiftData 설정에 CloudKit이 없는지, 키보드가 파일·UserDefaults에 입력을 쓰는지.
6. 권한 문구: `project.yml`의 Usage Description 3종 존재와 내용.
7. `PrivacyInfo.xcprivacy` 존재와 required-reason API 선언.
8. Google 표기: ML Kit 결과가 표시되는 뷰(번역 홈, 카메라 목록, 대화, 기록)에 표기가 있는지.
9. Translate Now 관련 이름·문구·에셋이 섞여 있지 않은지.
10. 자사 앱 홍보: 번들 데이터만 쓰는지, 금지된 화면(번역 홈·카메라·대화·키보드·온보딩)에 없는지, 네트워크·집계 코드가 없는지.
11. ML Kit import가 `MLKitTranslationEngine` 밖에 없는지, 앱 시작 시 초기화하지 않는지.
12. `Localizable.xcstrings`에 한국어·영어 중 비어 있는 키가 없는지.

결과는 항목별 통과/위반과 `파일:줄`로 보고한다.
