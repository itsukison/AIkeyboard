import KeyboardPreferences
import SwiftUI

struct KeyboardInputPicker: View {
    @Binding var language: KeyboardLanguage
    @Binding var style: KeyboardPreferences.KeyboardStyle

    var body: some View {
        VStack(spacing: BikeyMetrics.Spacing.s) {
            InputStyleSelectionCard(
                title: "ローマ字", example: "日本語　ka → か", preview: .romaji,
                isSelected: language == .japanese && style != .japaneseFlick
            ) {
                style = .japaneseRomaji
                language = .japanese
            }
            InputStyleSelectionCard(
                title: "フリック", example: "日本語　あ → い", preview: .flick,
                isSelected: language == .japanese && style == .japaneseFlick
            ) {
                style = .japaneseFlick
                language = .japanese
            }
            InputStyleSelectionCard(
                title: "ピンイン", example: "简体中文　nihao → 你好", preview: .pinyin,
                isSelected: language == .simplifiedChinese
            ) {
                language = .simplifiedChinese
            }
        }
    }
}
