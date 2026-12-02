import SwiftUI

enum InputLayoutPreview: String {
    case romaji, flick, pinyin
}

struct InputStyleSelectionCard: View {
    let title: LocalizedStringKey
    let example: String
    let preview: InputLayoutPreview
    let isSelected: Bool
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    private var keyFill: Color { colorScheme == .dark ? .white.opacity(0.22) : .white }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: BikeyMetrics.Spacing.m) {
                miniKeyboard
                    .frame(width: 64, height: 52)
                    .background(isSelected ? AppColor.lavender : AppColor.rule.opacity(0.4),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: BikeyMetrics.Spacing.xs) {
                    Text(title)
                        .bikeyFont(17, weight: .semibold)
                        .foregroundStyle(AppColor.ink)
                    Text(verbatim: example)
                        .bikeyFont(13, relativeTo: .footnote)
                        .foregroundStyle(AppColor.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(isSelected ? AppColor.purple : AppColor.softText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, BikeyMetrics.Spacing.m)
            .padding(.vertical, 14)
            .background(isSelected ? AppColor.paleLavender : AppColor.surface,
                        in: RoundedRectangle(cornerRadius: BikeyMetrics.Radius.largeCard, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: BikeyMetrics.Radius.largeCard, style: .continuous)
                    .strokeBorder(isSelected ? AppColor.purple : AppColor.rule.opacity(0.5),
                                  lineWidth: isSelected ? 1.5 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: example))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("inputStyle." + preview.rawValue)
    }

    private var miniKeyboard: some View {
        VStack(spacing: 2) {
            if preview == .flick {
                ForEach(["あかさ", "たなは", "まやら"], id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(Array(row), id: \.self) { kana in
                            Text(verbatim: String(kana))
                                .font(.system(size: 8, weight: .medium))
                                .frame(width: 12, height: 10)
                                .background(keyFill, in: RoundedRectangle(cornerRadius: 2))
                        }
                    }
                }
            } else {
                if preview == .pinyin {
                    Text(verbatim: "你   好")
                        .font(.system(size: 8, weight: .medium))
                }
                ForEach([10, 9, 7], id: \.self) { count in
                    HStack(spacing: 1) {
                        ForEach(0..<count, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1)
                                .fill(keyFill)
                                .frame(width: 4, height: 7)
                        }
                    }
                }
            }
        }
        .foregroundStyle(AppColor.ink)
        .shadow(color: AppColor.ink.opacity(0.23), radius: 0.4, y: 0.7)
    }
}
