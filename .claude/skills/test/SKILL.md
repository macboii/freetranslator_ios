---
name: test
description: 테스트를 빠른 것부터 실행한다(FTCore → 앱 단위 테스트). 인자로 core, app, ui 중 하나를 주면 그것만 실행한다.
---

# 테스트

순서대로 실행하고, 앞 단계가 실패하면 뒤 단계를 돌리지 않는다.

1. `swift test --package-path Packages/FTCore` (수 초)
2. 앱 단위 테스트:
   ```bash
   xcodebuild -workspace FreeTranslator.xcworkspace -scheme FreeTranslator \
     -destination 'id=F8BF072A-EF7D-4E88-8329-A41CEC54B1D9' -derivedDataPath build/dd -quiet test
   ```
3. `ui` 인자가 있을 때만 UI 테스트 스킴 실행.

보고에는 실패한 테스트 이름과 출력을 그대로 넣는다. 테스트를 통과시키려고 테스트를 지우거나 기대값을 바꾸지 않는다. 시뮬레이터 테스트는 Apple 번역·음성·카메라를 검증하지 못한다는 점을 덧붙인다.
