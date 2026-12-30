import SwiftUI

struct BotSettingsView: View {
    let bot: BotProfile
    @ObservedObject var manager: BotManager
    var onSaved: () -> Void
    var onDeleteRequested: () -> Void

    @State private var name: String = ""
    @State private var prCookie: String = ""
    @State private var igCookie: String = ""
    @State private var proxy: String = ""
    @State private var dailyTarget: String = "0"
    @State private var taskDelay: String = "0"
    @State private var restEvery: String = "5"
    @State private var restMinutes: String = "10"
    @State private var taskMode: TaskMode = .both
    @State private var savedToast = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "gearshape.fill")
                    .foregroundColor(AppTheme.crimsonTop)
                Text("Pengaturan Bot")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(AppTheme.ink)
                Spacer()
                if savedToast {
                    Text("Tersimpan ✓")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AppTheme.okGreen)
                }
            }

            Text("Semua setting khusus untuk bot ini. Cookie disimpan lokal di perangkat.")
                .font(.system(size: 12))
                .foregroundColor(AppTheme.dim)

            fieldGroup("Nama bot") {
                TextField("Nama bot", text: $name)
                    .textFieldStyle(.plain)
                    .padding(11)
                    .background(AppTheme.pageBg)
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border))
            }

            sectionHeader("Cookie akun bot ini")

            cookieField(
                label: "Cookie platform (token=...; door=... atau JSON)",
                text: $prCookie
            )

            cookieField(
                label: "Cookie Instagram (sessionid=...; ds_user_id=... atau JSON)",
                text: $igCookie
            )

            sectionHeader("Proxy bot ini")

            fieldGroup("Proxy khusus (kosong = tanpa proxy)") {
                TextField("http://user:pass@ip:port atau ip:port:user:pass", text: $proxy)
                    .font(.system(size: 13, design: .monospaced))
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .padding(11)
                    .background(AppTheme.pageBg)
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border))
            }

            sectionHeader("Ritme & Tugas")

            HStack(spacing: 10) {
                fieldGroup("Target harian (0 = ∞)") {
                    TextField("0", text: $dailyTarget)
                        .keyboardType(.numberPad)
                        .padding(11)
                        .background(AppTheme.pageBg)
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border))
                }
                fieldGroup("Jeda detik (0 = 12-18s)") {
                    TextField("0", text: $taskDelay)
                        .keyboardType(.decimalPad)
                        .padding(11)
                        .background(AppTheme.pageBg)
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border))
                }
            }

            HStack(spacing: 10) {
                fieldGroup("Istirahat tiap N task") {
                    TextField("5", text: $restEvery)
                        .keyboardType(.numberPad)
                        .padding(11)
                        .background(AppTheme.pageBg)
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border))
                }
                fieldGroup("Lama istirahat (menit)") {
                    TextField("10", text: $restMinutes)
                        .keyboardType(.decimalPad)
                        .padding(11)
                        .background(AppTheme.pageBg)
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border))
                }
            }

            fieldGroup("Jenis tugas") {
                Picker("Jenis tugas", selection: $taskMode) {
                    ForEach(TaskMode.allCases) { m in
                        Text(m.label).tag(m)
                    }
                }
                .pickerStyle(.segmented)
            }

            HStack(spacing: 10) {
                Button {
                    save()
                } label: {
                    Text("Simpan Pengaturan")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            LinearGradient(
                                colors: [AppTheme.crimsonTop, AppTheme.heroPink],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(14)
                }

                Button {
                    onDeleteRequested()
                } label: {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(AppTheme.badRed)
                        .frame(width: 48, height: 44)
                        .background(AppTheme.badRed.opacity(0.10))
                        .cornerRadius(14)
                }
            }
            .padding(.top, 6)
        }
        .padding(16)
        .background(AppTheme.cardBg)
        .cornerRadius(18)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppTheme.border))
        .shadow(color: Color.black.opacity(0.04), radius: 8, y: 3)
        .onAppear { syncFromBot() }
        .onChange(of: bot.id) { _ in syncFromBot() }
    }

    private func syncFromBot() {
        name = bot.name
        prCookie = bot.prCookie
        igCookie = bot.igCookie
        proxy = bot.proxy
        dailyTarget = String(bot.dailyTarget)
        taskDelay = bot.taskDelay == 0 ? "0" : String(bot.taskDelay)
        restEvery = String(bot.restEvery)
        restMinutes = String(Int(bot.restMinutes))
        taskMode = bot.taskMode
    }

    private func save() {
        var updated = bot
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty { updated.name = trimmedName }
        updated.prCookie = prCookie.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.igCookie = igCookie.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.proxy = proxy.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.dailyTarget = Int(dailyTarget.trimmingCharacters(in: .whitespaces)) ?? 0
        updated.taskDelay = Double(taskDelay.trimmingCharacters(in: .whitespaces)) ?? 0
        updated.restEvery = Int(restEvery.trimmingCharacters(in: .whitespaces)) ?? 5
        updated.restMinutes = Double(restMinutes.trimmingCharacters(in: .whitespaces)) ?? 10
        updated.taskMode = taskMode
        manager.updateBot(updated)

        savedToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            savedToast = false
            onSaved()
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(AppTheme.crimsonTop)
            .padding(.top, 4)
    }

    private func fieldGroup<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(AppTheme.dim)
            content()
        }
    }

    private func cookieField(label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(AppTheme.dim)
                    .lineLimit(1)
                Spacer()
                Button {
                    if let clip = UIPasteboard.general.string {
                        text.wrappedValue = clip
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "doc.on.clipboard")
                        Text("Paste")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AppTheme.crimsonTop)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppTheme.crimsonTop.opacity(0.10))
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)

                Button {
                    text.wrappedValue = ""
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "xmark.circle")
                        Text("Clear")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AppTheme.dim)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppTheme.dim.opacity(0.10))
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }

            TextEditor(text: text)
                .font(.system(size: 12, design: .monospaced))
                .frame(minHeight: 68)
                .padding(6)
                .scrollContentBackground(.hidden)
                .background(AppTheme.pageBg)
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border))
        }
    }
}
