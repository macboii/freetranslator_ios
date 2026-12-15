import UIKit
import Translation

// S4 spike: can a keyboard extension translate offline with Apple Translation, within its memory limit,
// without Full Access? Shows live memory footprint and the peak; "×50" stresses it.

final class KeyboardViewController: UIInputViewController {
    private let status = UILabel()
    private let memory = UILabel()
    private var peakMB: Double = 0
    private var timer: Timer?
    private var direction = (from: "ko", to: "en")
    private let samples = ["안녕하세요, 내일 봬요.", "가까운 지하철역이 어디인가요?", "오늘 좀 늦을 것 같아, 먼저 먹어."]

    override func viewDidLoad() {
        super.viewDidLoad()
        status.font = .preferredFont(forTextStyle: .footnote)
        status.numberOfLines = 2
        status.text = "S4 · fullAccess=\(hasFullAccess)"
        memory.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)

        let translate = button("번역 삽입", #selector(translateOnce))
        let stress = button("×50", #selector(stressTest))
        let swap = button("방향 ⇄", #selector(swapDirection))
        let next = button("🌐", #selector(handleInputModeList(from:with:)))
        next.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        let buttons = UIStackView(arrangedSubviews: [next, swap, translate, stress])
        buttons.distribution = .fillEqually
        buttons.spacing = 8
        let stack = UIStackView(arrangedSubviews: [status, memory, buttons])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            buttons.heightAnchor.constraint(equalToConstant: 48),
        ])
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMemory() }
        }
    }

    private func button(_ title: String, _ action: Selector) -> UIButton {
        let button = UIButton(configuration: .gray())
        button.setTitle(title, for: .normal)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func updateMemory() {
        let mb = Self.footprintMB()
        peakMB = max(peakMB, mb)
        memory.text = String(format: "memory %.1f MB · peak %.1f MB", mb, peakMB)
    }

    @objc private func swapDirection() {
        direction = (direction.to, direction.from)
        status.text = "방향 \(direction.from)→\(direction.to)"
    }

    @objc private func translateOnce() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let text = before.isEmpty ? samples[0] : before
        Task { await run(text, insert: true, deleteCount: before.count) }
    }

    @objc private func stressTest() {
        Task {
            var failures = 0
            for i in 0..<50 {
                let ok = await run(samples[i % samples.count], insert: false, deleteCount: 0)
                if !ok { failures += 1 }
                status.text = "×50 진행 \(i + 1)/50 · 실패 \(failures)"
            }
            status.text = "×50 완료 · 실패 \(failures) · peak \(String(format: "%.1f", peakMB)) MB"
        }
    }

    @discardableResult
    private func run(_ text: String, insert: Bool, deleteCount: Int) async -> Bool {
        let clock = ContinuousClock()
        let start = clock.now
        let result = await Self.translate(text, from: direction.from, to: direction.to)
        let elapsed = clock.now - start
        updateMemory()
        switch result {
        case .success(let output):
            status.text = "OK \(elapsed.formatted(.units(allowed: [.milliseconds]))) · \(output)"
            if insert {
                for _ in 0..<deleteCount { textDocumentProxy.deleteBackward() }
                textDocumentProxy.insertText(output)
            }
            return true
        case .failure(let error):
            status.text = "ERROR \(error)"
            return false
        }
    }

    @concurrent
    private static func translate(_ text: String, from: String, to: String) async -> Result<String, Error> {
        do {
            let session: TranslationSession
            if #available(iOS 26.4, *) {
                session = TranslationSession(installedSource: .init(identifier: from), target: .init(identifier: to),
                                             preferredStrategy: .lowLatency)
            } else {
                session = TranslationSession(installedSource: .init(identifier: from), target: .init(identifier: to))
            }
            return .success(try await session.translate(text).targetText)
        } catch {
            return .failure(error)
        }
    }

    private static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / 1_048_576
    }
}
