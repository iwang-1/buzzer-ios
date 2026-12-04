import SwiftUI
import BuzzerKit

struct BuzzerScreen: View {
    @ObservedObject var model: BuzzerModel
    var onLeave: () -> Void

    private var banner: String {
        guard let s = model.state else { return "Joining…" }
        switch s.phase {
        case "lobby": return "Waiting for the host to start"
        case "board": return "Host is picking a clue"
        case "reading": return "Host is reading the clue"
        case "open": return model.canBuzz ? "Buzz in!" : "Locked out of this clue"
        case "buzzed":
            if model.isWinner { return "You buzzed first!" }
            let who = s.players.first { $0.id == s.winner }?.name ?? "Someone"
            return "\(who) buzzed first"
        case "reveal": return s.answer.map { "Answer: \($0)" } ?? "Answer revealed"
        case "finished": return "Game over"
        default: return s.phase
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(model.state?.title ?? "").font(.headline)
                Spacer()
                Button("Leave", action: onLeave)
            }
            if let me = model.me {
                Text("\(me.name): \(me.score)").font(.title3.monospacedDigit()).accessibilityIdentifier("score")
            }
            Text(banner).font(.title2.bold()).multilineTextAlignment(.center).accessibilityIdentifier("banner")
            if let clue = model.state?.clue, model.state?.phase != "finished" {
                Text(clue).font(.title3).multilineTextAlignment(.center).padding().frame(maxWidth: .infinity)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            }
            Spacer()
            Button { Task { await model.buzz() } } label: {
                Text("BUZZ").font(.system(size: 56, weight: .black)).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(model.canBuzz ? .green : .gray)
            .disabled(!model.canBuzz).accessibilityIdentifier("buzz")
            if let m = model.message { Text(m).font(.footnote).foregroundStyle(.red) }
        }
        .padding()
    }
}
