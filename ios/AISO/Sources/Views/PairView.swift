import SwiftUI

/// First run: pair this phone with an AISO server using the link from the dashboard's Security tab.
struct PairView: View {
    @Environment(Session.self) private var session
    @State private var server = ""
    @State private var token = ""
    @State private var manual = false

    var body: some View {
        @Bindable var session = session
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 10) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.system(size: 56, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 104, height: 104)
                            .background(Color.aisoNavy.gradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                        Text("AISO").font(.largeTitle.bold())
                        Text("How AI answer engines see your bank, on your phone.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(.top, 32)

                    VStack(alignment: .leading, spacing: 12) {
                        Label("In AISO on your computer, open **Security → Paired phones** and pair this phone.", systemImage: "1.circle.fill")
                        Label("Copy the pairing link.", systemImage: "2.circle.fill")
                        Label("Tap **Paste** below.", systemImage: "3.circle.fill")
                    }
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))

                    PasteButton(payloadType: String.self) { strings in
                        guard let link = strings.first else { return }
                        Task { await session.pair(link: link) }
                    }
                    .labelStyle(.titleAndIcon)
                    .tint(.aisoAccent)
                    .disabled(session.isPairing)

                    if session.isPairing {
                        ProgressView("Checking with AISO…")
                    }

                    if let error = session.pairingError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    DisclosureGroup("Enter the address and token instead", isExpanded: $manual) {
                        VStack(spacing: 10) {
                            TextField("https://aiso.example.com", text: $server)
                                .textContentType(.URL).keyboardType(.URL)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                            SecureField("aiso_…", text: $token)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                            Button("Pair") { Task { await session.pair(server: server, token: token) } }
                                .buttonStyle(.borderedProminent)
                                .disabled(server.isEmpty || token.isEmpty || session.isPairing)
                        }
                        .textFieldStyle(.roundedBorder)
                        .padding(.top, 8)
                    }
                    .font(.callout)
                }
                .padding(.horizontal, 20)
            }
        }
    }
}
