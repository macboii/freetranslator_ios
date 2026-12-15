import SwiftUI

@main
struct KeyboardHostApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    Section("설치") {
                        Text("설정 > 일반 > 키보드 > 키보드 > 새로운 키보드 추가 > KB Spike")
                        Text("전체 접근 허용은 켜지 마세요 (끈 상태에서 되는지가 시험 목적)")
                    }
                    Section("시험") {
                        Text("1. 먼저 EngineLab에서 한국어↔영어 언어를 받아 두세요")
                        Text("2. 비행기 모드를 켜세요")
                        Text("3. 아래 칸에서 KB Spike 키보드로 바꾸고 '번역 삽입'과 '×50'을 누르세요")
                        Text("4. 키보드에 표시되는 peak MB와 실패 횟수를 알려주세요")
                    }
                    Section("입력 칸") {
                        TextField("여기를 눌러 키보드를 여세요", text: .constant(""), axis: .vertical)
                    }
                }
                .navigationTitle("KB Spike")
            }
        }
    }
}
