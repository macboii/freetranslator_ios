# 구조 규칙

- 의존 방향: `App/Features` → `App/Engines`·`App/Storage` → `Packages/FTCore`. 역방향 금지.
- FTCore는 Foundation만 import한다. SwiftUI·Translation·MLKit·SwiftData를 넣지 않는다. `swift test`로 시뮬레이터 없이 돌아가야 한다.
- 기능끼리 직접 import하지 않는다. 공유가 필요하면 `DesignSystem`·`Engines`·`FTCore`로 내린다.
- 엔진·저장소·음성은 프로토콜 뒤에 둔다. 뷰모델은 구체 타입을 모른다. 테스트는 가짜 구현을 주입한다.
- 어떤 엔진을 쓸지는 `EngineRouter`만 결정한다. 뷰나 뷰모델에 언어·엔진 분기를 쓰지 않는다.
- 언어 목록을 하드코딩한 배열로 화면을 만들지 않는다. `LanguageCatalog` + 런타임 가용성 조회를 거친다.
- 프로젝트 설정은 `project.yml`에서만 바꾼다. 타깃·빌드 설정·권한 문구 포함.
- 서드파티 의존성 추가는 사용자 승인이 필요하다.
- `Spikes/`의 코드를 출시 타깃에서 참조하지 않는다.
- 백엔드 없음: 서버·클라우드 DB·인증·BaaS(Supabase, Firebase 등)를 붙이는 코드나 설정을 만들지 않는다. 저장은 SwiftData(사용자 데이터)·SQLite(사전팩, 시스템 `libsqlite3`)·UserDefaults(설정)·FileManager(리소스 파일)만 쓴다.
- 다운로드형 리소스는 `ResourcePackManaging` 뒤에서만 다룬다. 기능 코드는 파일 경로나 배포 방식을 모른다.
