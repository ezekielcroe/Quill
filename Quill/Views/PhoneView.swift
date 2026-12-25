#if os(iOS)
import SwiftUI

/// Whether this is a phone, and whether it is one that is open.
///
/// An iPhone holds the bank and nothing else, for writing ideas down wherever
/// the GM is. An iPhone Duo does the same while it is closed, and runs
/// everything once it is open, even in half of a split screen.
private struct PhoneMode: ViewModifier {
    @Binding var isBankOnly: Bool

    /// The phone that bends reports a hinge. No other device has one.
    @State private var isHingeOpen: Bool?
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 27.1, *) {
                content.onHingeChange { _, new in isHingeOpen = new.hinge.map { $0.status != .closed } }
            } else {
                content
            }
        }
        .environment(\.hasHinge, isHingeOpen != nil)
        .onChange(of: shouldHoldBankOnly, initial: true) { if shouldHoldBankOnly { isBankOnly = true } }
        // The hinge opens before the window grows. A split view made in
        // between starts out narrow, and forgets which record was open.
        .task(id: [shouldHoldBankOnly, isRoomy]) {
            guard isBankOnly, !shouldHoldBankOnly else { return }
            // Half of a split screen never grows that much.
            if !isRoomy { try? await Task.sleep(for: .seconds(0.6)) }
            if !Task.isCancelled { isBankOnly = false }
        }
    }

    private var isRoomy: Bool { width == .regular && height == .regular }

    private var shouldHoldBankOnly: Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return false }
        // Until the hinge is known, only the open display is roomy both ways.
        return !(isHingeOpen ?? isRoomy)
    }
}

extension View {
    /// Says whether there is only the bank on this screen.
    func phoneMode(isBankOnly: Binding<Bool>) -> some View { modifier(PhoneMode(isBankOnly: isBankOnly)) }
}

/// Before there is a campaign to write in.
struct PhoneWelcome: View {
    let onOpen: (Campaign) -> Void
    @State private var isAdding = false

    var body: some View {
        EmptyHint(icon: "book.closed", title: "No campaigns yet",
                  message: "Campaigns from your iPad or Mac appear here through iCloud. You can also start one now.") {
            Button("Create Campaign") { isAdding = true }.filledButton()
        }
        .background(.page)
        .sheet(isPresented: $isAdding) { NewCampaignSheet(onCreate: onOpen) }
    }
}

/// The bank of one campaign, with a menu to switch to another.
struct PhoneBank: View {
    let campaign: Campaign
    /// Last opened first.
    let campaigns: [Campaign]
    @Bindable var router: Router
    let onOpen: (Campaign) -> Void

    @State private var isAdding = false

    var body: some View {
        NavigationStack(path: $router.path) {
            BankView(campaign: campaign)
                .undoButton()
                .toolbar { ToolbarItem(placement: .topBarLeading) { campaignMenu } }
                .navigationDestination(for: Destination.self) { destination in
                    if case .note(let id) = destination {
                        RecordScreen(record: campaign.notes?.first { $0.id == id }) {
                            NoteDetailView(note: $0, campaign: campaign)
                        }
                    }
                }
        }
        .environment(\.isBankOnly, true)
        .sheet(isPresented: $isAdding) { NewCampaignSheet(onCreate: onOpen) }
    }

    private var campaignMenu: some View {
        Menu("Campaigns", systemImage: "book.closed") {
            ForEach(campaigns) { option in
                Toggle(option.name, isOn: Binding(get: { option.id == campaign.id }, set: { _ in onOpen(option) }))
            }
            Divider()
            Button("New Campaign…", systemImage: "plus") { isAdding = true }
        }
    }
}
#endif
