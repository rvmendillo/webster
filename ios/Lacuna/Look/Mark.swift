import LacunaKit
import SwiftUI

/// The logo, drawn from the shapes in LacunaKit.
struct Mark: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / Logo.size
            for piece in Logo.pieces {
                let place = CGRect(x: piece.x * scale, y: piece.y * scale, width: piece.width * scale, height: piece.height * scale)
                context.fill(Path(roundedRect: place, cornerRadius: piece.radius * scale), with: .color(.brand(piece.fills ? .marigold : .ink)))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The logo with the name and the line under it.
struct Lockup: View {
    var body: some View {
        VStack(spacing: 6) {
            Mark().frame(width: 132)
            Text(Logo.name).font(.serif(.largeTitle, .bold)).foregroundStyle(Color.brand(.ink))
            Text(Logo.tagline).font(.headline).foregroundStyle(Color.brand(.quiet)).multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
    }
}
