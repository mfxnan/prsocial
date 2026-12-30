import SwiftUI

struct SidebarView: View {
    @ObservedObject var manager: BotManager
    @Binding var isOpen: Bool
    var onAddBot: () -> Void
    var onShowAbout: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Crimson header
            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [AppTheme.crimsonTop, AppTheme.crimsonBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                HeaderWaveShape()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 60)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("MISI·KU")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        Text("Profil Bot (\(manager.bots.count))")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            isOpen = false
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.16))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 52)
                .padding(.bottom, 16)
            }
            .frame(height: 118)

            // Bot list
            ScrollView {
                VStack(spacing: 10) {
                    if manager.bots.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "cpu")
                                .font(.system(size: 28))
                                .foregroundColor(AppTheme.dim.opacity(0.6))
                            Text("Belum ada bot.\nTekan + Tambah bot.")
                                .font(.system(size: 13))
                                .foregroundColor(AppTheme.dim)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 28)
                    } else {
                        ForEach(manager.bots) { bot in
                            let st = manager.state(for: bot.id)
                            let s = manager.stats(for: bot.id)
                            let isSelected = manager.selectedBot?.id == bot.id

                            Button {
                                manager.selectedId = bot.id
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    isOpen = false
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .fill(
                                                st.isActive
                                                ? AnyShapeStyle(AppTheme.okGreen)
                                                : AnyShapeStyle(
                                                    LinearGradient(
                                                        colors: [AppTheme.crimsonTop, AppTheme.heroPink],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                            )
                                            .frame(width: 40, height: 40)
                                        Text(String(bot.name.prefix(1)).uppercased())
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundColor(.white)
                                    }

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(bot.name)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(AppTheme.ink)
                                            .lineLimit(1)

                                        HStack(spacing: 4) {
                                            Circle()
                                                .fill(st.isActive ? AppTheme.okGreen : AppTheme.dim.opacity(0.5))
                                                .frame(width: 6, height: 6)
                                            Text("\(st.label) · selesai \(s.done)")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundColor(st.isActive ? AppTheme.okGreen : AppTheme.dim)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(AppTheme.crimsonTop)
                                    }
                                }
                                .padding(10)
                                .background(isSelected ? AppTheme.crimsonTop.opacity(0.08) : AppTheme.cardBg)
                                .cornerRadius(14)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(isSelected ? AppTheme.crimsonTop : AppTheme.border, lineWidth: isSelected ? 1.5 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        onAddBot()
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                            Text("Tambah bot")
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            LinearGradient(
                                colors: [AppTheme.crimsonTop, AppTheme.heroPink],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(14)
                        .shadow(color: AppTheme.crimsonTop.opacity(0.25), radius: 6, y: 3)
                    }
                    .padding(.top, 4)

                    Text("Maks \(BotManager.maxConcurrent) bot jalan bersamaan, sisanya antre.")
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.dim)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(14)
            }

            Divider()

            // Bottom About bar
            Button {
                onShowAbout()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 16))
                    Text("Tentang · iOS v\(BotManager.appVersion)")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                }
                .foregroundColor(AppTheme.dim)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(AppTheme.cardBg)
            }
        }
        .frame(width: 280)
        .background(AppTheme.pageBg)
        .ignoresSafeArea(edges: .top)
    }
}
