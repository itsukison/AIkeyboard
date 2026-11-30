import KeyboardPreferences
import SwiftUI

struct PinyinLanguagePicker: View {
    @Binding var language: KeyboardLanguage

    var body: some View {
        Picker("キーボード言語", selection: $language) {
            Text(verbatim: "日本語").tag(KeyboardLanguage.japanese)
            Text(verbatim: "简体中文 · 拼音").tag(KeyboardLanguage.simplifiedChinese)
        }
        .pickerStyle(.segmented)
        .padding(.vertical, 8)
    }
}
