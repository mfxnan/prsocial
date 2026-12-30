import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var statusText = "Versi sekarang: iOS v\(BotManager.appVersion)"
    @State private var checking = false
    @State private var releaseURL: URL?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(
                                LinearGradient(
                                    colors: [AppTheme.crimsonTop, AppTheme.heroPurple],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 56, height: 56)
                        Image(systemName: "bolt.shield.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("MISI·KU iOS")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(AppTheme.ink)
                        Text("Panel misi Instagram multi-bot")
                            .font(.system(size: 13))
                            .foregroundColor(AppTheme.dim)
                    }
                }

                Text("Tiap bot memiliki halaman, cookie, proxy, statistik, dan log terpisah. Feedback pada follow otomatis beralih ke tugas like.")
                    .font(.system(size: 13))
                    .foregroundColor(AppTheme.dim)

                VStack(alignment: .leading, spacing: 8) {
                    Text(statusText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(AppTheme.ink)

                    Button {
                        checkUpdate()
                    } label: {
                        HStack {
                            if checking {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(checking ? "Mengecek..." : "Cek Update GitHub")
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(AppTheme.crimsonTop)
                        .cornerRadius(12)
                    }
                    .disabled(checking)

                    if let url = releaseURL {
                        Link(destination: url) {
                            Text("Buka Halaman Release")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(AppTheme.okGreen)
                                .cornerRadius(12)
                        }
                    }
                }
                .padding(14)
                .background(AppTheme.pageBg)
                .cornerRadius(14)

                Spacer()
            }
            .padding(20)
            .navigationTitle("Tentang")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Tutup") { dismiss() }
                }
            }
        }
    }

    private func checkUpdate() {
        checking = true
        statusText = "Mengecek release terbaru…"
        Task {
            defer { checking = false }
            guard let url = URL(string: "https://api.github.com/repos/mfxnan/prsocial/releases/latest") else { return }
            var req = URLRequest(url: url, timeoutInterval: 10)
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            do {
                let (data, _) = try await URLSession.shared.data(for: req)
                if let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let tag = (obj["tag_name"] as? String) ?? ""
                    let htmlUrl = (obj["html_url"] as? String) ?? ""
                    statusText = "Versi sekarang: iOS v\(BotManager.appVersion)\nRelease terbaru: \(tag)"
                    if let u = URL(string: htmlUrl) {
                        releaseURL = u
                    }
                }
            } catch {
                statusText = "Gagal cek update: \(error.localizedDescription)"
            }
        }
    }
}
