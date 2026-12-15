import SwiftUI
import TipKit

/// One-time hints for first-time users (docs/01 UX). Stored on device by TipKit; no network.
/// Each appears the first time its feature is on screen and never again once dismissed.

struct KeyboardTip: Tip {
    var title: Text { Text("tip.keyboard.title") }
    var message: Text? { Text("tip.keyboard.message") }
    var image: Image? { Image(systemName: "keyboard.chevron.compact.down") }
}

struct WordTapTip: Tip {
    var title: Text { Text("tip.wordTap.title") }
    var message: Text? { Text("tip.wordTap.message") }
    var image: Image? { Image(systemName: "hand.tap") }
}

struct VoiceTip: Tip {
    var title: Text { Text("tip.voice.title") }
    var message: Text? { Text("tip.voice.message") }
    var image: Image? { Image(systemName: "mic.fill") }
}

struct CompareTip: Tip {
    var title: Text { Text("tip.compare.title") }
    var message: Text? { Text("tip.compare.message") }
    var image: Image? { Image(systemName: "square.stack.3d.up") }
}

struct CameraTip: Tip {
    var title: Text { Text("tip.camera.title") }
    var message: Text? { Text("tip.camera.message.words") }
    var image: Image? { Image(systemName: "camera.viewfinder") }
}

struct ConversationTip: Tip {
    var title: Text { Text("tip.conversation.title") }
    var message: Text? { Text("tip.conversation.message") }
    var image: Image? { Image(systemName: "bubble.left.and.bubble.right") }
}

struct LookupTip: Tip {
    var title: Text { Text("tip.lookup.title") }
    var message: Text? { Text("tip.lookup.message") }
    var image: Image? { Image(systemName: "character.book.closed") }
}

struct SwipeTip: Tip {
    var title: Text { Text("tip.swipe.title") }
    var message: Text? { Text("tip.swipe.message") }
    var image: Image? { Image(systemName: "hand.draw") }
}

struct RefineTip: Tip {
    var title: Text { Text("tip.refine.title") }
    var message: Text? { Text("tip.refine.message") }
    var image: Image? { Image(systemName: "wand.and.stars") }
}

enum AppTips {
    private static let resetKey = "tips.resetOnNextLaunch"

    /// Call once at launch. UI tests hide every tip so popovers never cover what tests tap.
    static func configure(isUITesting: Bool) {
        if isUITesting, ProcessInfo.processInfo.arguments.contains("-ui-testing-tips") {
            // Tips on, as on a fresh install, to test that they never block a tap.
            Tips.showAllTipsForTesting()
            try? Tips.resetDatastore()
        } else if isUITesting {
            Tips.hideAllTipsForTesting()
        } else if UserDefaults.standard.bool(forKey: resetKey) {
            // TipKit can only reset before it is configured, so "show tips again" takes effect on relaunch.
            try? Tips.resetDatastore()
            UserDefaults.standard.set(false, forKey: resetKey)
        }
        try? Tips.configure([.displayFrequency(.immediate), .datastoreLocation(.applicationDefault)])
    }

    static func showAgainOnNextLaunch() {
        UserDefaults.standard.set(true, forKey: resetKey)
    }
}
