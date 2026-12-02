import UIKit

@main
final class Host: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let controller = UIViewController()
        controller.view.backgroundColor = .systemBackground
        let editor = Editor()
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--prototype") {
            // Seed only the disposable simulator's App Group, using the local practice response.
            let preferences = UserDefaults(suiteName: "group.com.core7.keigobutton")!
            preferences.set("simplifiedChinese", forKey: "keyboardLanguage")
            preferences.set(Date().addingTimeInterval(300).timeIntervalSince1970, forKey: "onboardingPracticeUntil")
            preferences.set(["ご確認のほど、よろしくお願いいたします。"], forKey: "onboardingPracticeCandidates")
            let prompt: [String: Any] = [
                "id": UUID().uuidString, "slot": "main", "title": "敬語", "prompt": "练习",
                "isEnabled": true, "sortOrder": 0, "createdAt": 0, "updatedAt": 0
            ]
            preferences.set(try! JSONSerialization.data(withJSONObject: [prompt]), forKey: "userPromptEntries")
            preferences.synchronize()
        }
        #endif
        if ProcessInfo.processInfo.arguments.contains("--prototype") {
            editor.text = "我们明天，行吗？"
            editor.selectedRange = NSRange(location: 4, length: 0)
        }
        editor.accessibilityIdentifier = "draft"
        editor.font = .systemFont(ofSize: 22)
        editor.frame = CGRect(x: 8, y: 96, width: window.bounds.width - 16, height: 160)
        controller.view.addSubview(editor)
        window.rootViewController = controller
        self.window = window
        window.makeKeyAndVisible()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { editor.becomeFirstResponder() }
        return true
    }
}

final class Editor: UITextView {
    override var textInputMode: UITextInputMode? {
        // The extension registers as Japanese even when the user selects pinyin inside it.
        let prefix = ProcessInfo.processInfo.arguments.contains("--apple") ? "zh-Hans" : "ja"
        return UITextInputMode.activeInputModes.first { $0.primaryLanguage?.hasPrefix(prefix) == true }
            ?? super.textInputMode
    }

    override var textInputContextIdentifier: String? { "keigo.pinyin.baseline" }
}
