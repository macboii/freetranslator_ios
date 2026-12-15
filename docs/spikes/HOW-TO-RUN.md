# Phase 0 실기기 시험 방법

실험 앱은 `Spikes/` 안에 있고 출시 앱과 섞이지 않는다. iPhone을 Mac에 연결하고 잠금을 푼 뒤 진행한다.

## 설치 (Claude Code가 실행)

```bash
cd Spikes && xcodegen generate
xcodebuild -project Spikes.xcodeproj -scheme EngineLab -destination 'id=<기기 UDID>' -allowProvisioningUpdates build
xcodebuild -project Spikes.xcodeproj -scheme KeyboardHost -destination 'id=<기기 UDID>' -allowProvisioningUpdates build
cd MLKitSpike && pod install && xcodebuild -workspace MLKitSpike.xcworkspace -scheme MLKitSpike -destination 'id=<기기 UDID>' -allowProvisioningUpdates build
```

## 사용자가 할 일 (약 20분)

| 순서 | 앱 | 할 일 | 알려줄 것 |
| --- | --- | --- | --- |
| 1 | EngineLab | Wi-Fi 켠 상태로 "언어 받기"를 en, ja, zh-Hans로 한 번씩 | 받기 완료 여부 |
| 2 | 설정 | 비행기 모드 켜기 | — |
| 3 | EngineLab | S1 지원표 → CSV 내보내기 | CSV 파일 |
| 4 | EngineLab | S1 속도 → CSV 내보내기 | CSV 파일 |
| 5 | EngineLab | S3 60문장 → CSV 내보내기 (몇 분 걸림) | CSV 파일 |
| 6 | EngineLab | S5/S6 목록 → CSV 내보내기 | CSV 파일 |
| 7 | 설정 | 일반 > 키보드 > 새로운 키보드 추가 > KB Spike (**전체 접근 허용은 끈 채로**) | — |
| 8 | KB Spike | 입력 칸에서 KB Spike로 바꾸고 "번역 삽입", "×50" | 화면의 peak MB, 실패 횟수, 키보드가 꺼졌는지 |
| 9 | 메모·카카오톡 | 같은 키보드로 "번역 삽입" | 동작 여부 |
| 10 | MLKitSpike | Wi-Fi 켜고 "모델 받기" → 비행기 모드로 "번역 ×5" | 화면 로그 |

CSV는 공유 시트로 Mac에 AirDrop하거나 메모에 붙여 넣어 주면 된다. 결과는 Claude Code가 `docs/spikes/S1~S6` 문서로 정리한다.
