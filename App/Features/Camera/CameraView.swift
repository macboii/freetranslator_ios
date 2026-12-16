import SwiftUI
import PhotosUI
import TipKit
import FTCore

/// Live camera translation with the results listed below the preview (no AR overlay), plus photos.
struct CameraView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var translate
    @Environment(SpeechSynthesizer.self) private var speech
    @Environment(\.dismiss) private var dismiss
    @State private var model: CameraTranslateModel?
    @State private var controller = ScannerController()
    @State private var zoom: Double = 1
    @State private var torchOn = false
    @State private var expanded = false
    @State private var picker: LanguagePickerView.Side?
    @State private var photoItem: PhotosPickerItem?
    @State private var photo: PhotoTranslateModel?
    @State private var copiedTrigger = 0
    @State private var picked: PickedText?
    /// The live scanner is taken off screen before any sheet or cover appears over the camera, and
    /// comes back when it closes. Presenting a sheet over VisionKit's scanner crashed the app on
    /// device (2026-12-15: UISheetPresentationController _tryToConnectToRemoteSheet).
    @State private var scannerParked = false
    @State private var showPhotoPicker = false

    private var somethingPresented: Bool { picker != nil || picked != nil || photo != nil || showPhotoPicker }

    private let isLiveAvailable = LiveTextScanner.isAvailable

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.ignoresSafeArea()
                if isLiveAvailable, let model, !scannerParked {
                    LiveTextScanner(isPaused: model.isPaused, zoom: zoom, torchOn: torchOn,
                                    onItems: { model.ingest($0) },
                                    onTap: { text in present { picked = PickedText(text: text) } },
                                    controller: controller)
                        .ignoresSafeArea()
                }
                // A plain vertical stack: controls, messages and the list never overlap.
                VStack(spacing: 0) {
                    topBar
                    if environment.budget.isThrottled {
                        Label("device.hot", systemImage: "thermometer.high")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, Spacing.s)
                            .frame(minHeight: 32)
                            .background(.orange.opacity(0.85), in: Capsule())
                            .foregroundStyle(.white)
                            .padding(.top, Spacing.xs)
                    }
                    Spacer(minLength: Spacing.m)
                    if isLiveAvailable {
                        TipView(CameraTip())
                            .padding(.horizontal, Spacing.m)
                        controls
                        resultPanel(height: geometry.size.height * (expanded ? 0.7 : 0.34))
                    } else {
                        photoOnlyContent
                        Spacer(minLength: Spacing.m)
                    }
                }
                .ignoresSafeArea(edges: isLiveAvailable ? .bottom : [])
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .onAppear {
            // App Store screenshots: a menu photo translated, without the live camera.
            if environment.isDemo { scannerParked = true }
            makeModel()
            if environment.isDemo {
                // A foreign menu read in the speaker's own language.
                photo = PhotoTranslateModel(image: DemoContent.menuImage(),
                                            translator: ScanTranslator(registry: environment.registry)) {
                    (DemoContent.target, DemoContent.language)
                }
            }
        }
        .onChange(of: environment.budget) { _, budget in model?.apply(budget) }
        .onChange(of: translate.target) { _, _ in model?.languagesChanged() }
        .onChange(of: translate.effectiveSource) { _, _ in model?.languagesChanged() }
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .sheet(item: $picker) { side in LanguagePickerView(side: side) }
        .fullScreenCover(item: $photo) { photo in
            PhotoTranslateView(model: photo).appleTranslationHost(environment.appleBridge, id: "photo")
        }
        .sheet(item: $picked) { CameraWordPicker(text: $0.text) }
        .sensoryFeedback(.success, trigger: copiedTrigger)
        .onChange(of: somethingPresented) { _, presented in
            // Bring the camera back once the sheet is gone.
            if !presented { scannerParked = false }
        }
    }

    /// Parks the scanner, then presents on the next run loop turn so VisionKit is gone first.
    private func present(_ show: @escaping () -> Void) {
        guard isLiveAvailable else {
            show()
            return
        }
        scannerParked = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            show()
        }
    }

    /// Devices without live text (and the simulator) still translate photos and screenshots.
    private var photoOnlyContent: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("camera.unavailable.title")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("camera.unavailable.detail")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("camera.photo.pick", systemImage: "photo.on.rectangle")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    .foregroundStyle(.white)
            }
            .accessibilityIdentifier("camera.photo")
            .padding(.top, Spacing.s)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Spacing.xl)
    }

    // MARK: Pieces

    private var topBar: some View {
        HStack(spacing: Spacing.xs) {
            roundButton("xmark", label: "action.close") { dismiss() }
                .accessibilityIdentifier("camera.close")
            Spacer()
            Button { present { picker = .source } } label: { chip(translate.isAutoDetect ? String(localized: "language.auto") : translate.effectiveSource?.displayName ?? "") }
            Image(systemName: "arrow.right").foregroundStyle(.white.opacity(0.7)).accessibilityHidden(true)
            Button { present { picker = .target } } label: { chip(translate.target.displayName) }
            Spacer()
            if isLiveAvailable {
                roundButton(torchOn ? "flashlight.on.fill" : "flashlight.off.fill", label: "camera.torch") {
                    torchOn.toggle()
                }
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, Spacing.s)
        .padding(.top, Spacing.xs)
    }

    private var controls: some View {
        HStack(spacing: Spacing.l) {
            // The photo picker is a sheet too: park the scanner first.
            Button { present { showPhotoPicker = true } } label: {
                CameraCircle(systemImage: "photo.on.rectangle", size: 48)
            }
            .accessibilityLabel(Text("camera.photo"))
            .accessibilityIdentifier("camera.photo")
            if isLiveAvailable, let model {
                Button {
                    Task { if let image = await controller.capturePhoto() { openPhoto(image) } }
                } label: {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 66, height: 66)
                        .overlay(Circle().fill(.white).padding(6))
                }
                .accessibilityLabel(Text("camera.shutter"))
                Button { model.togglePause() } label: {
                    CameraCircle(systemImage: model.isPaused ? "play.fill" : "pause.fill", size: 48)
                }
                .accessibilityLabel(Text(model.isPaused ? "camera.resume" : "camera.pause"))
                Button { zoom = zoom < 1.5 ? 2 : 1 } label: {
                    Text(verbatim: zoom < 1.5 ? "1×" : "2×")
                        .font(.subheadline.weight(.bold))
                        .frame(width: 48, height: 48)
                        .background(.ultraThinMaterial, in: Circle())
                        .foregroundStyle(.white)
                }
                .accessibilityLabel(Text("camera.zoom"))
            }
        }
        .padding(.bottom, Spacing.s)
    }

    private func resultPanel(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            Capsule().fill(.secondary).frame(width: 36, height: 5).padding(.vertical, Spacing.xs)
                .accessibilityHidden(true)
            if let model, !model.lines.isEmpty {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(model.lines) { line in
                            CameraLineRow(line: line, target: translate.target,
                                          onPickWords: { present { picked = PickedText(text: line.original) } }) { text in
                                UIPasteboard.general.string = text
                                copiedTrigger += 1
                            }
                            Divider()
                        }
                    }
                    .padding(.horizontal, Spacing.m)
                }
            } else {
                Text("camera.empty")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground), in: UnevenRoundedRectangle(topLeadingRadius: Radius.card, topTrailingRadius: Radius.card))
        .gesture(DragGesture(minimumDistance: 12).onEnded { value in
            withAnimation(.snappy) { expanded = value.translation.height < 0 }
        })
        .onTapGesture(count: 2) { withAnimation(.snappy) { expanded.toggle() } }
        .animation(.snappy, value: expanded)
    }

    private func chip(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Spacing.s)
            .frame(minHeight: 36)
            .background(.ultraThinMaterial, in: Capsule())
            .foregroundStyle(.white)
    }

    private func roundButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { CameraCircle(systemImage: systemImage, size: 44) }
            .accessibilityLabel(Text(label))
    }


    // MARK: Actions

    private func makeModel() {
        guard model == nil else { return }
        let translateModel = translate
        model = CameraTranslateModel(translator: ScanTranslator(registry: environment.registry)) {
            (translateModel.isAutoDetect ? nil : translateModel.effectiveSource, translateModel.target)
        }
        model?.apply(environment.budget)
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                openPhoto(image)
            }
            photoItem = nil
        }
    }

    private func openPhoto(_ image: UIImage) {
        let translateModel = translate
        model?.togglePauseIfRunning()
        scannerParked = isLiveAvailable
        photo = PhotoTranslateModel(image: image, translator: ScanTranslator(registry: environment.registry)) {
            (translateModel.isAutoDetect ? nil : translateModel.effectiveSource, translateModel.target)
        }
    }
}

/// Round translucent control used over the camera preview.
private struct CameraCircle: View {
    let systemImage: String
    let size: CGFloat

    var body: some View {
        Image(systemName: systemImage)
            .font(.body.weight(.semibold))
            .frame(width: size, height: size)
            .background(.ultraThinMaterial, in: Circle())
            .foregroundStyle(.white)
    }
}

private struct CameraLineRow: View {
    let line: CameraTranslateModel.Line
    let target: Language
    let onPickWords: () -> Void
    let onCopy: (String) -> Void
    @Environment(SpeechSynthesizer.self) private var speech

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.xs) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                // Tapping the original opens its words for dictionary lookup.
                Button(action: onPickWords) {
                    HStack(spacing: Spacing.xxs) {
                        Text(line.original)
                        Image(systemName: "character.book.closed").font(.caption2)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("translate.words.hint"))
                if let translation = line.translation {
                    Text(translation)
                        .font(.body.weight(.semibold))
                        .environment(\.layoutDirection, target.layoutDirection)
                    if line.engine == .mlKit { EngineLabel(engine: .mlKit) }
                } else if line.failed {
                    Text("compare.failed").font(.body).foregroundStyle(.secondary)
                } else {
                    Text(line.original).font(.body.weight(.semibold)).redacted(reason: .placeholder)
                }
            }
            Spacer(minLength: 0)
            if let translation = line.translation {
                IconButton(systemImage: "doc.on.doc", label: "action.copy") { onCopy(translation) }
                if speech.canSpeak(target) {
                    IconButton(systemImage: "speaker.wave.2", label: "action.speak") {
                        speech.toggle(translation, language: target)
                    }
                }
            }
        }
        .padding(.vertical, Spacing.xs)
        .frame(minHeight: 52)
    }
}

extension CameraTranslateModel {
    /// Freezes the live list while a photo is open so it does not churn in the background.
    func togglePauseIfRunning() {
        if !isPaused { togglePause() }
    }
}

extension PhotoTranslateModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
