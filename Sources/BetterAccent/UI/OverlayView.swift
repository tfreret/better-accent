import SwiftUI

struct OverlayView: View {
    let candidates: [Character]
    let selectedIndex: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(candidates.enumerated()), id: \.offset) { offset, character in
                Text(String(character))
                    .font(.system(size: 22, weight: .medium))
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(offset == selectedIndex ? Color.accentColor : Color.secondary.opacity(0.15))
                    )
                    .foregroundStyle(offset == selectedIndex ? Color.white : Color.primary)
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .shadow(radius: 8)
    }
}
