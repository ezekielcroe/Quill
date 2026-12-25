import SwiftUI

/// A form in the app's own colours.
struct PageForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(Color.panel) }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            #if os(iOS)
            // Without a heading, the first section would start higher than the
            // one beside it.
            .contentMargins(.top, 20, for: .scrollContent)
            #endif
            .background(.page)
    }
}

/// A screen of cards that scrolls. It hands over the fold, for whatever lays
/// the cards out.
struct CardPage<Content: View>: View {
    @ViewBuilder let content: (Fold?) -> Content
    @State private var fold: Fold?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) { content(fold) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .readFold($fold)
                .frame(maxWidth: 1440)
                .padding(20)
                .frame(maxWidth: .infinity)
        }
        .background(.page)
    }
}

/// Cards under a heading, in as many columns as fit.
struct CardGroup<Cards: View>: View {
    let title: String
    let narrowest: CGFloat
    let fold: Fold?
    @ViewBuilder let cards: Cards

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader).padding(.horizontal, 4)
            CardColumns(narrowest: narrowest, fold: fold) { cards }
        }
    }
}

extension View {
    /// The surface that groups of things sit on.
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.panel, in: .card)
            .overlay { RoundedRectangle.card.strokeBorder(.primary.opacity(0.08)) }
    }
}

extension Shape where Self == RoundedRectangle {
    /// The outline of a card.
    static var card: RoundedRectangle {
        #if os(iOS)
        RoundedRectangle(cornerRadius: 20)
        #else
        RoundedRectangle(cornerRadius: 12)
        #endif
    }
}

/// A record's screen: what it says on one side and what it is linked to on the
/// other, or everything in one list where there isn't room for both.
struct RecordPage<Main: View, Links: View>: View {
    @ViewBuilder let main: Main
    @ViewBuilder let links: Links

    @State private var fold: Fold?
    @ScaledMetric private var roomForBoth: CGFloat = 760

    var body: some View {
        GeometryReader { page in
            if page.size.width >= roomForBoth {
                TwoPanes(share: 0.54, fold: fold) {
                    PageForm { main }
                    PageForm { links }
                }
            } else {
                PageForm {
                    main
                    links
                }
            }
        }
        .readFold($fold)
        .background(.page)
    }
}
