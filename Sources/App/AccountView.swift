// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

struct AccountView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmRemove = false
    @State private var showGuide = false
    @State private var showLog = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    BrandHeadline(lead: L("Your"), highlight: L("access."), size: 28)

                    if model.hasCode {
                        VStack(alignment: .leading, spacing: 12) {
                            AccessCard()
                            Button(L("Remove code from this iPhone"), role: .destructive) { confirmRemove = true }
                                .font(.footnote.weight(.medium))
                                .padding(.horizontal, 4)
                        }
                        .appearIn(distance: 14)
                    } else {
                        Surface {
                            VStack(alignment: .leading, spacing: 14) {
                                Text(L("Enter the code from your cardmuse.app order email. Codes bought for Mac or Windows work here too."))
                                    .font(.subheadline)
                                    .foregroundStyle(CardMuseBrand.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                                AccessCodeForm()
                            }
                            .padding(16)
                        }
                        .appearIn(distance: 14)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(text: L("Help"))
                        Surface {
                            LinkRow(title: L("How CardMuse works"), icon: "sparkles") { showGuide = true }
                            Divider().padding(.leading, 52)
                            LinkRow(title: L("Get designs and codes"), icon: "cart", url: URL(string: "https://cardmuse.app/#pricing")!)
                            Divider().padding(.leading, 52)
                            LinkRow(title: L("Help center"), icon: "questionmark.circle", url: CardMuseBrand.helpURL)
                            Divider().padding(.leading, 52)
                            LinkRow(title: L("Contact support"), icon: "envelope", url: URL(string: "mailto:\(CardMuseBrand.supportEmail)")!)
                        }
                    }
                    .appearIn(delay: 0.08, distance: 14)

                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(text: L("About"))
                        Surface {
                            LinkRow(title: L("Terms and privacy"), icon: "doc.text", url: URL(string: "https://cardmuse.app/terms")!)
                            Divider().padding(.leading, 52)
                            LinkRow(title: L("Open-source licence (GPL-3.0)"), icon: "chevron.left.forwardslash.chevron.right",
                                    url: URL(string: "https://cardmuse.app/ios")!)
                        }
                        Text(L("CardMuse for iPhone \(version). Based on Facet by huamidev, GPL-3.0. Only the picture of your card changes; CardMuse never reads card numbers or payment data."))
                            .font(.caption).foregroundStyle(CardMuseBrand.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                            // Hidden diagnostics: long-press to open the session log when something goes wrong.
                            .onLongPressGesture(minimumDuration: 1.2) {
                                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                                showLog = true
                            }
                    }
                    .appearIn(delay: 0.16, distance: 14)
                }
                .padding(20)
                .padding(.bottom, 70)
            }
            .background(CardMuseBrand.paper.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .brandNavigation()
            .toolbar { ToolbarItem(placement: .principal) { Image("cardmuse-logo").resizable().scaledToFit().frame(height: 24) } }
            .confirmationDialog(L("Remove the access code from this iPhone?"), isPresented: $confirmRemove, titleVisibility: .visible) {
                Button(L("Remove"), role: .destructive) { model.signOut() }
            }
            .sheet(isPresented: $showGuide) { OnboardingView(onFinish: { showGuide = false }).environmentObject(CatalogStore.shared) }
            .sheet(isPresented: $showLog) { NavigationStack { LogView() }.tint(CardMuseBrand.accentHover) }
            .task { await model.refresh() }
        }
        .tint(CardMuseBrand.accentHover)
    }
}

/// The saved code as one card. Always full width with the same blocks in the
/// same order for every plan (status, plan, code, what it unlocks), so the
/// screen does not shift when the plan is re-checked in the background.
private struct AccessCard: View {
    @EnvironmentObject var model: AppModel
    private let inset: CGFloat = 18
    private let green = CardMuseBrand.positive

    private var isUnknown: Bool { model.plan == .unknown }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                status
                if !isUnknown {
                    Text(model.scopeLabel)
                        .font(.system(size: 22, weight: .bold))
                        .tracking(-0.3)
                        .foregroundStyle(CardMuseBrand.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.ownsEverything, let until = model.accessExpiresAt {
                    Label(L("Until \(until.formatted(date: .abbreviated, time: .omitted))"), systemImage: "calendar")
                        .font(.subheadline)
                        .foregroundStyle(CardMuseBrand.muted)
                }
            }
            .padding(.horizontal, inset)
            .padding(.top, inset)
            .padding(.bottom, 14)

            Divider().padding(.leading, inset)

            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: L("Access code"))
                Text(model.maskedCode)
                    .font(.system(.body, design: .monospaced).weight(.medium))
                    .foregroundStyle(CardMuseBrand.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, inset)
            .padding(.vertical, 14)

            unlocked
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardMuseBrand.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(CardMuseBrand.line.opacity(0.7), lineWidth: 1))
    }

    private var status: some View {
        HStack(spacing: 6) {
            if isUnknown {
                ProgressView().controlSize(.small)
                Text(L("Checking your code…"))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(CardMuseBrand.muted)
            } else {
                Image(systemName: "checkmark.seal.fill").font(.footnote)
                Text(L("Active")).font(.footnote.weight(.semibold))
            }
        }
        .foregroundStyle(green)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(isUnknown ? CardMuseBrand.surfaceMuted : CardMuseBrand.positiveSoft, in: Capsule())
    }

    /// What the code unlocks: the purchased designs as pictures, or one calm line.
    @ViewBuilder private var unlocked: some View {
        switch model.plan {
        case .pack(let designs):
            if !designs.isEmpty {
                Divider().padding(.leading, inset)
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: designs.count > 1 ? L("Your designs") : L("Your design"))
                        .padding(.horizontal, inset)
                    // The row runs edge to edge of the card; the card's shape clips it.
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(designs) { design in
                                PackCard(design: design, code: model.accessCode).frame(width: 150)
                            }
                        }
                        .padding(.horizontal, inset)
                        .padding(.top, 4)
                        .padding(.bottom, 14)
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, 4)
            }
        case .fullAccess, .timed:
            Divider().padding(.leading, inset)
            HStack(spacing: 10) {
                Image(systemName: "square.grid.2x2.fill").foregroundStyle(CardMuseBrand.accent)
                Text(L("Every design in the Studio is yours."))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(CardMuseBrand.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, inset)
            .padding(.vertical, 14)
        case .unknown:
            EmptyView()
        }
    }
}

private struct LinkRow: View {
    let title: String
    let icon: String
    var url: URL?
    var action: (() -> Void)?
    @Environment(\.openURL) private var openURL

    init(title: String, icon: String, url: URL) { self.title = title; self.icon = icon; self.url = url }
    init(title: String, icon: String, action: @escaping () -> Void) { self.title = title; self.icon = icon; self.action = action }

    var body: some View {
        Button {
            if let action { action() } else if let url { openURL(url) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).frame(width: 22).foregroundStyle(CardMuseBrand.accent)
                Text(title).foregroundStyle(CardMuseBrand.ink)
                Spacer()
                Image(systemName: url != nil ? "arrow.up.right" : "chevron.right")
                    .font(.caption.weight(.bold)).foregroundStyle(CardMuseBrand.muted)
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
