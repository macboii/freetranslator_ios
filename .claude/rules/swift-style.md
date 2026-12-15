---
paths:
  - "**/*.swift"
---

# Swift 코드 규칙

- Swift 6 엄격한 동시성. `@unchecked Sendable`, `nonisolated(unsafe)`는 이유를 주석으로 남길 때만 쓴다.
- 비동기는 async/await. 콜백 API(ML Kit 등)는 `withCheckedThrowingContinuation`으로 감싼다.
- 상태는 `@Observable`. `ObservableObject`·Combine은 새로 쓰지 않는다.
- 뷰는 얇게. 로직은 모델이나 FTCore로 옮긴다. 뷰 파일 하나는 200줄 안팎.
- 강제 언래핑(`!`), `try!`, `fatalError`는 출시 코드에 쓰지 않는다(미리보기·테스트 제외).
- iOS 26 전용 API(FoundationModels, SpeechAnalyzer, `TranslationSession(installedSource:)`)는 `if #available(iOS 26, *)`와 `@available`로 격리하고, 분기는 팩토리 한 곳에 모은다.
- 식별자·주석은 영어. 주석은 "왜"만 적는다.
- 사용자에게 보이는 문자열을 코드에 직접 쓰지 않는다. `Localizable.xcstrings` 키를 쓴다.
- 새 타입을 추가하면 SwiftUI `#Preview`(뷰) 또는 테스트(로직)를 함께 추가한다.
- 테스트는 Swift Testing(`@Test`, `#expect`). UI 테스트만 XCTest.
