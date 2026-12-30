import SwiftUI

enum MainTab {
    case home
    case settings
}

struct ContentView: View {
    @StateObject private var manager = BotManager()
    @State private var sidebarOpen = false
    @State private var activeTab: MainTab = .home
    @State private var showAddAlert = false
    @State private var newBotName = ""
    @State private var showDeleteAlert = false
    @State private var showAbout = false
    @State private var toastMessage: String?
    @State private var now = Date()
    @State private var pulseAnim = false

    private let clockTimer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .leading) {
            mainScaffold

            if sidebarOpen {
                Color.black.opacity(0.38)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            sidebarOpen = false
                        }
                    }
                    .transition(.opacity)

                SidebarView(
                    manager: manager,
                    isOpen: $sidebarOpen,
                    onAddBot: {
                        newBotName = ""
                        showAddAlert = true
                    },
                    onShowAbout: {
                        showAbout = true
                    }
                )
                .shadow(color: Color.black.opacity(0.22), radius: 14, x: 4)
                .transition(.move(edge: .leading))
                .gesture(
                    DragGesture()
                        .onEnded { val in
                            if val.translation.width < -50 {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    sidebarOpen = false
                                }
                            }
                        }
                )
            }

            if let msg = toastMessage {
                VStack {
                    Spacer()
                    Text(msg)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.82))
                        .cornerRadius(20)
                        .padding(.bottom, 96)
                }
                .frame(maxWidth: .infinity)
                .transition(.opacity)
                .zIndex(50)
            }
        }
        .onReceive(clockTimer) { t in
            now = t
        }
        .alert("Tambah Bot", isPresented: $showAddAlert) {
            TextField("Nama bot", text: $newBotName)
            Button("Tambah") {
                manager.addBot(name: newBotName)
                activeTab = .home
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    sidebarOpen = false
                }
            }
            Button("Batal", role: .cancel) {}
        } message: {
            Text("Masukkan nama profil bot baru.")
        }
        .alert("Hapus Bot?", isPresented: $showDeleteAlert) {
            Button("Hapus", role: .destructive) {
                if let bot = manager.selectedBot {
                    manager.deleteBot(bot)
                    activeTab = .home
                }
            }
            Button("Batal", role: .cancel) {}
        } message: {
            Text("\(manager.selectedBot?.name ?? "Bot") dan log-nya akan dihapus dari daftar.")
        }
        .sheet(isPresented: $showAbout) {
            AboutView()
        }
    }

    private var mainScaffold: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                crimsonHeader

                // Overlapping white curved sheet
                ZStack {
                    AppTheme.pageBg
                        .clipShape(RoundedCorner(radius: 28, corners: [.topLeft, .topRight]))

                    ScrollView {
                        VStack(spacing: 16) {
                            // Space for floating quick-action cards
                            Spacer().frame(height: 52)

                            if let bot = manager.selectedBot {
                                if activeTab == .home {
                                    botHomeContent(bot)
                                } else {
                                    BotSettingsView(
                                        bot: bot,
                                        manager: manager,
                                        onSaved: {
                                            activeTab = .home
                                            showToast("Pengaturan tersimpan")
                                        },
                                        onDeleteRequested: {
                                            showDeleteAlert = true
                                        }
                                    )
                                    .padding(.horizontal, 16)
                                }
                            } else {
                                emptyStateView
                            }

                            Spacer().frame(height: 92)
                        }
                    }
                }
                .overlay(alignment: .top) {
                    floatingQuickActions
                        .offset(y: -34)
                }
                .offset(y: -22)
            }
            .background(AppTheme.pageBg)
            .ignoresSafeArea(edges: .top)

            floatingBottomBar
                .padding(.bottom, 12)
        }
    }

    private var crimsonHeader: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [AppTheme.crimsonTop, AppTheme.crimsonBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HeaderWaveShape()
                .fill(Color.white.opacity(0.08))
                .frame(height: 110)

            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            sidebarOpen = true
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                            .background(Color.white.opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Spacer()

                    // Active running badge bell
                    ZStack(alignment: .topTrailing) {
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                sidebarOpen = true
                            }
                        } label: {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 19))
                                .foregroundColor(.white)
                                .padding(8)
                        }
                        if manager.runningCount > 0 {
                            Text("\(manager.runningCount)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(AppTheme.crimsonBottom)
                                .frame(width: 18, height: 18)
                                .background(Color.white)
                                .clipShape(Circle())
                        }
                    }
                }

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(formattedTime)
                            .font(.system(size: 34, weight: .light, design: .rounded))
                            .foregroundColor(.white)
                        Text(formattedDate)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                            .lineLimit(1)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 3) {
                        Text(manager.selectedBot?.name ?? "MISI·KU")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(headerSubtitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.88))
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 52)
            .padding(.bottom, 58)
        }
        .frame(height: 215)
    }

    private var floatingQuickActions: some View {
        HStack(spacing: 18) {
            quickActionCard(
                icon: "slider.horizontal.3",
                label: "Pengaturan"
            ) {
                guard manager.selectedBot != nil else {
                    newBotName = ""
                    showAddAlert = true
                    return
                }
                activeTab = (activeTab == .settings) ? .home : .settings
            }

            quickActionCard(
                icon: "doc.on.doc",
                label: "Copy Log"
            ) {
                guard let bot = manager.selectedBot else { return }
                UIPasteboard.general.string = manager.logText(for: bot.id)
                showToast("Log \(bot.name) tersalin")
            }

            quickActionCard(
                icon: "sparkles",
                label: "Bersihkan"
            ) {
                guard let bot = manager.selectedBot else { return }
                manager.clearLog(for: bot.id)
                showToast("Log dibersihkan")
            }
        }
        .padding(.horizontal, 20)
    }

    private func quickActionCard(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color.white)
                        .frame(width: 68, height: 68)
                        .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)
                    Image(systemName: icon)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundColor(AppTheme.coralIcon)
                }
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AppTheme.dim)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private func botHomeContent(_ bot: BotProfile) -> some View {
        let st = manager.state(for: bot.id)
        let s = manager.stats(for: bot.id)

        return VStack(spacing: 18) {
            Text(st.isActive ? "BOT AKTIF" : "KONTROL BOT")
                .font(.system(size: 20, weight: .bold))
                .tracking(1.2)
                .foregroundColor(AppTheme.dim.opacity(0.85))

            // Hero Circular Gradient Button
            Button {
                if st.isActive {
                    manager.stopBot(id: bot.id)
                } else {
                    if bot.prCookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                       bot.igCookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        activeTab = .settings
                        showToast("Isi cookie platform & IG dulu")
                    } else {
                        manager.startBot(bot)
                    }
                }
            } label: {
                ZStack {
                    if st.isActive {
                        Circle()
                            .stroke(AppTheme.heroPink.opacity(0.30), lineWidth: 6)
                            .frame(width: 190, height: 190)
                            .scaleEffect(pulseAnim ? 1.07 : 0.98)
                            .opacity(pulseAnim ? 0.35 : 0.85)
                            .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulseAnim)
                    }

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: st.isActive
                                    ? [AppTheme.crimsonTop, AppTheme.heroMagenta]
                                    : [AppTheme.heroPink, AppTheme.heroMagenta, AppTheme.heroPurple],
                                startPoint: .topTrailing,
                                endPoint: .bottomLeading
                            )
                        )
                        .frame(width: 172, height: 172)
                        .shadow(color: AppTheme.heroMagenta.opacity(0.38), radius: 18, y: 8)

                    VStack(spacing: 10) {
                        Image(systemName: st.isActive ? "stop.fill" : "hand.tap.fill")
                            .font(.system(size: 52, weight: .medium))
                            .foregroundColor(.white)
                        Text(st.isActive ? "STOP BOT" : "JALANKAN")
                            .font(.system(size: 16, weight: .bold))
                            .tracking(0.8)
                            .foregroundColor(.white)
                    }
                }
            }
            .buttonStyle(.plain)
            .onAppear { pulseAnim = true }

            // Proxy & Mode indicator
            HStack(spacing: 6) {
                Image(systemName: bot.proxy.isEmpty ? "antenna.radiowaves.left.and.right" : "network")
                    .font(.system(size: 14))
                    .foregroundColor(AppTheme.warnAmber)
                Text((bot.proxy.isEmpty ? "Tanpa Proxy" : "Proxy Aktif") + " · " + bot.taskMode.label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(AppTheme.dim)
            }

            // 3-Column Metrics Row
            HStack(spacing: 0) {
                metricColumn(
                    icon: "checkmark.circle",
                    color: AppTheme.okGreen,
                    value: "\(s.done)",
                    label: "Selesai"
                )
                metricColumn(
                    icon: "arrow.triangle.2.circlepath",
                    color: AppTheme.warnAmber,
                    value: "\(s.feedback)",
                    label: "Feedback"
                )
                metricColumn(
                    icon: "exclamationmark.circle",
                    color: AppTheme.coralIcon,
                    value: "\(s.failed + s.skipped)",
                    label: "Gagal / Skip"
                )
            }
            .padding(.horizontal, 16)

            // Isolated Live Log Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Log \(bot.name)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AppTheme.ink)
                    Spacer()
                    Text(st.label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(st.isActive ? AppTheme.okGreen : AppTheme.dim)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background((st.isActive ? AppTheme.okGreen : AppTheme.dim).opacity(0.12))
                        .cornerRadius(8)
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        Text(manager.logText(for: bot.id))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(AppTheme.ink.opacity(0.88))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .id("LOG_BOTTOM")
                    }
                    .frame(height: 190)
                    .onChange(of: manager.logs[bot.id]?.count ?? 0) { _ in
                        withAnimation {
                            proxy.scrollTo("LOG_BOTTOM", anchor: .bottom)
                        }
                    }
                }
            }
            .padding(14)
            .background(Color.white)
            .cornerRadius(16)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border))
            .shadow(color: Color.black.opacity(0.04), radius: 8, y: 3)
            .padding(.horizontal, 16)
        }
    }

    private func metricColumn(icon: String, color: Color, value: String, label: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(AppTheme.ink)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(AppTheme.dim)
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyStateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "cpu.fill")
                .font(.system(size: 46))
                .foregroundColor(AppTheme.coralIcon.opacity(0.8))
            Text("Belum Ada Profil Bot")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(AppTheme.ink)
            Text("Tambahkan bot pertama Anda lewat tombol di bawah atau buka sidebar di pojok kiri atas.")
                .font(.system(size: 13))
                .foregroundColor(AppTheme.dim)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                newBotName = ""
                showAddAlert = true
            } label: {
                Text("+ Tambah Bot Baru")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(
                            colors: [AppTheme.heroPink, AppTheme.heroPurple],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(22)
            }
        }
        .padding(.vertical, 36)
    }

    private var floatingBottomBar: some View {
        HStack {
            bottomTabButton(icon: "person.2.fill", isActive: sidebarOpen) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    sidebarOpen.toggle()
                }
            }
            bottomTabButton(icon: "house.fill", isActive: !sidebarOpen && activeTab == .home) {
                activeTab = .home
            }
            bottomTabButton(icon: "gearshape.fill", isActive: !sidebarOpen && activeTab == .settings) {
                if manager.selectedBot == nil {
                    newBotName = ""
                    showAddAlert = true
                } else {
                    activeTab = .settings
                }
            }
        }
        .padding(.horizontal, 20)
        .frame(height: 58)
        .background(AppTheme.pillRed)
        .cornerRadius(28)
        .shadow(color: AppTheme.crimsonBottom.opacity(0.32), radius: 12, y: 5)
        .padding(.horizontal, 28)
    }

    private func bottomTabButton(icon: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(isActive ? AppTheme.yellowAccent : .white)
                RoundedRectangle(cornerRadius: 2)
                    .fill(isActive ? AppTheme.yellowAccent : Color.clear)
                    .frame(width: 28, height: 3)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
        }
        .buttonStyle(.plain)
    }

    private var formattedTime: String {
        let f = DateFormatter()
        f.dateFormat = "HH : mm"
        return f.string(from: now)
    }

    private var formattedDate: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.dateFormat = "EEEE, d MMMM yyyy"
        return f.string(from: now).capitalized
    }

    private var headerSubtitle: String {
        guard let bot = manager.selectedBot else {
            return "Siap dijalankan"
        }
        let st = manager.state(for: bot.id)
        return "\(st.label.capitalized) · \(bot.taskMode.label)"
    }

    private func showToast(_ msg: String) {
        withAnimation { toastMessage = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation {
                if toastMessage == msg { toastMessage = nil }
            }
        }
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}
