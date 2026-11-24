import SwiftUI

struct ExpandableCard<Label: View, Detail: View>: View {
    let title: String
    let value: String
    let tint: Color
    @ViewBuilder var label: Label
    @ViewBuilder var detail: Detail

    @State private var isExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The label reserves the collapsed size. The overlay can grow independently.
        header
            .hidden()
            .accessibilityHidden(true)
            .overlay(alignment: .topLeading) {
                GlassEffectContainer {
                    surface
                }
                .fixedSize(horizontal: false, vertical: true)
                .offset(y: isExpanded && !reduceMotion ? -3 : 0)
            }
            .zIndex(isExpanded ? 1 : 0)
    }

    private var header: some View {
        label
            .padding(15)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private var surface: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                header.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(isExpanded ? .cancelAction : nil)
            .accessibilityLabel(title)
            .accessibilityValue(value + "，" + (isExpanded ? "已展开" : "已收起"))
            .accessibilityHint(isExpanded ? "收起卡片内的详情" : "在卡片内展开详情")

            if isExpanded {
                VStack(alignment: .leading, spacing: 9) {
                    Divider()
                    detail
                }
                .padding(.horizontal, 15)
                .padding(.bottom, 15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: toggle)
                .transition(.opacity)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
        .background {
            let outline = RoundedRectangle(cornerRadius: 17)
            outline.fill(Color(nsColor: .controlBackgroundColor))
                .overlay {
                    RadialGradient(colors: [tint.opacity(0.33), tint.opacity(0.04)],
                                   center: .topTrailing, startRadius: 4, endRadius: 170)
                        .clipShape(outline)
                }
        }
        .glassEffect(.regular.tint(tint.opacity(0.12)).interactive(), in: .rect(cornerRadius: 17))
        .shadow(color: .black.opacity(isExpanded ? 0.17 : 0), radius: 15, x: 0, y: 8)
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.12)) {
            isExpanded.toggle()
        }
    }
}
