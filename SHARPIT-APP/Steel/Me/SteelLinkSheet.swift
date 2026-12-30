import AuthenticationServices
import SwiftUI

/// One source, from what it will be asked to what it now brings; opened on a source already linked, it lets it go. The provider's own page opens over it.
struct SteelLinkSheet: View {
    let links: SteelLinks
    let source: ManagedSource

    @Environment(\.webAuthenticationSession) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var isLeaving = false

    /// Already linked when it opened: read as it stands, with the way to let it go.
    private var isKept: Bool { links.stage == .ready && links.isLinked(source) }

    /// Before iOS's own window there is one way, on (HIG, Privacy, pre-alert screens): no « Fermer » beside it.
    private var isHeld: Bool { source.oauth == nil && !isKept && (links.stage == .ready || links.stage.isWorking) }

    var body: some View {
        let stage = isKept ? SteelLinkStage.linked : links.stage
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    SteelLinkMarks(source: source, stage: stage)
                    words(stage).id(phase(stage)).transition(.steelTurn)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .steelColumn()
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) { foot(stage).steelColumn().padding(.vertical, 12).background(SharpitColor.card) }
            .animation(SharpitMotion.reveal, value: stage)
            .steelPage()
            .toolbar {
                // Keeps the bar's height while « Fermer » is away: the page must not jump as it comes back.
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                if !isHeld {
                    ToolbarItem(placement: .cancellationAction) { Button("Fermer", systemImage: "xmark") { dismiss() } }
                }
            }
        }
        .tint(SharpitColor.foreground)
        .presentationDetents([.fraction(0.72), .large])
        .interactiveDismissDisabled(isHeld)
        .alert(source.disconnectTitle, isPresented: $isLeaving) {
            Button(source.disconnectLabel, role: .destructive) {
                Task {
                    await links.unlink(source)
                    dismiss()
                }
            }
            Button("Annuler", role: .cancel) {}
        } message: { Text(source.disconnectMessage) }
        .onChange(of: stage) { _, next in
            AccessibilityNotification.Announcement(SteelLinkWords.step(source, next)?.title ?? SteelLinkWords.title(source, next)).post()
        }
    }

    /// The words only turn when what they speak of does: a step changes inside its own tile.
    private func phase(_ stage: SteelLinkStage) -> String {
        switch stage {
        case .ready: "ready"
        case .opening, .authorizing, .checking: "working"
        case .linked: "linked"
        case .failed: "failed"
        }
    }

    private func words(_ stage: SteelLinkStage) -> some View {
        VStack(spacing: 0) {
            SteelSentence(SteelLinkWords.title(source, stage), size: 26).accessibilityAddTraits(.isHeader)
            if let note = isKept ? kept : SteelLinkWords.note(source, stage, hasHistory: links.isLinked(.strava) || links.isLinked(.appleHealth)) {
                Text(note).font(SteelType.label).foregroundStyle(SharpitColor.slate).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xs)
            }
            if let step = SteelLinkWords.step(source, stage) { SteelLinkStep(title: step.title, detail: step.detail).padding(.top, SharpitSpacing.lg) }
            if stage == .ready || stage.isWorking { promises.padding(.top, SharpitSpacing.lg) }
        }
    }

    /// What a linked source brings, or what stops it.
    private var kept: String {
        if source == .appleHealth, links.appleHealth.isStarting { return String(localized: "Je lis tes dernières semaines…") }
        return links.problem(with: source) ?? source.purpose
    }

    private var promises: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(SteelLinkWords.promises(source), id: \.self) { promise in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: promise.symbol).font(.system(size: 15)).foregroundStyle(SharpitColor.slate).frame(width: 24).accessibilityHidden(true)
                    Text(promise.text).font(SteelType.note).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func foot(_ stage: SteelLinkStage) -> some View {
        switch stage {
        case _ where isKept: letGo
        case .ready:
            VStack(spacing: 8) {
                Button(SteelLinkWords.action(source), action: link).buttonStyle(.steelTempered)
                // Its permission has run out: linked again, or let go for good.
                if links.hasLapsed(source) { letGo }
            }
        case .opening, .authorizing, .checking: EmptyView()
        case .linked: Button("Terminé") { dismiss() }.buttonStyle(.steelTempered)
        case .failed: Button("Réessayer", action: link).buttonStyle(.steelTempered)
        }
    }

    private var letGo: some View {
        Button(source.disconnectLabel) { isLeaving = true }.buttonStyle(.steelCold).disabled(links.busy != nil)
    }

    private func link() {
        let authenticate = session.providerOAuthConnect
        Task { await links.link(source, authenticate: authenticate) }
    }
}

/// What is waited on now.
private struct SteelLinkStep: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            ProgressView().frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(SteelType.row)
                Text(detail).font(SteelType.note).foregroundStyle(SharpitColor.slate)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .id(title)
            .transition(.steelTurn)
            Spacer(minLength: 0)
        }
        .padding(16)
        .steelTile(in: .rect(cornerRadius: SharpitRadius.panel, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
