import SwiftUI
import BuzzerKit

struct JoinScreen: View {
    @Binding var serverURL: String
    var onJoin: (URL, String, String, Int?) -> Void
    @State private var code = ""
    @State private var name = ""
    @State private var teams: [String] = []
    @State private var team = 0

    private var url: URL? { URL(string: serverURL.trimmingCharacters(in: .whitespaces)) }
    private var ready: Bool { url != nil && code.count >= 4 && !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("Game") {
                    TextField("Server address", text: $serverURL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        .accessibilityIdentifier("server")
                    TextField("Room code", text: $code)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .accessibilityIdentifier("code")
                }
                Section("You") {
                    TextField("Your name", text: $name).accessibilityIdentifier("name")
                    if !teams.isEmpty {
                        Picker("Team", selection: $team) {
                            ForEach(teams.indices, id: \.self) { Text(teams[$0]).tag($0) }
                        }.accessibilityIdentifier("team")
                    }
                }
                Button("Join game") { if let url { onJoin(url, code.uppercased(), name, teams.isEmpty ? nil : team) } }
                    .disabled(!ready).accessibilityIdentifier("join")
            }
            .navigationTitle("Buzzer")
            .task(id: code + serverURL) {   // team games need a team index to join
                guard let url, code.count >= 4 else { teams = []; return }
                teams = (try? await GameClient(baseURL: url).teamNames(code: code)) ?? []
                team = 0
            }
        }
    }
}
