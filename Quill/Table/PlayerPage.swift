import Foundation

/// Turns `PlayerNotes` into a web page.
///
/// The page is finished HTML, so a saved copy reads properly in viewers that
/// don't run scripts. On a live page, `player.js` only swaps in newer notes.
enum PlayerPage {

    // MARK: Whole pages

    /// The page a player opens. `path` is the player's private link.
    static func live(_ notes: PlayerNotes, path: String) -> String {
        document(
            title: "\(notes.campaignName), notes for \(notes.playerName)",
            head: "<link rel=\"stylesheet\" href=\"/player.css\"><script src=\"/player.js\" defer></script>",
            body: """
            <div class="bar">
            <p id="status" role="status">Connecting…</p>
            <a class="button" id="save" href="\(path)/save" download>Save notes</a>
            </div>
            <main id="notes" data-path="\(path)">\(content(notes, path: path))</main>
            """
        )
    }

    /// One file that works without a connection. `picture` supplies each JPEG.
    static func saved(_ notes: PlayerNotes, on date: Date = .now, picture: (UUID) -> Data?) -> String {
        document(
            title: "\(notes.campaignName), notes for \(notes.playerName)",
            head: """
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
            <style>\(asset("player", "css"))</style>
            """,
            body: """
            <main id="notes">\(content(notes) { image in
                picture(image.handoutID).map { "data:image/jpeg;base64,\($0.base64EncodedString())" }
            })
            <p class="meta">Saved \(time(date)). Your GM's code gives you the live version at the table.</p></main>
            """
        )
    }

    /// Shown for a link that was reset or never existed.
    static let unknownLink = document(
        title: "Link not found",
        head: "<link rel=\"stylesheet\" href=\"/player.css\">",
        body: """
        <main><section class="empty"><h1>This link has stopped working</h1>
        <p>Your GM may have made a new one. Ask them to show your code again, then scan it.</p></section></main>
        """
    )

    static func saved(campaign: Campaign, player: Player) -> String {
        saved(PlayerNotes(campaign: campaign, player: player)) {
            PlayerNotes.picture(handoutID: $0, campaign: campaign, player: player)
        }
    }

    static func fileName(campaign: String, player: String, on date: Date = .now) -> String {
        let day = date.formatted(.iso8601.year().month().day())
        let name = "\(shortened(campaign)) - \(shortened(player)) - \(day)"
        return String(name.map { "/\\:*?\"<>|".contains($0) || $0.isNewline ? "-" : $0 }) + ".html"
    }

    /// Devices refuse file names over 255 bytes, and an emoji can take 25.
    private static func shortened(_ name: String) -> String {
        var name = name.trimmed
        while name.utf8.count > 100 { name.removeLast() }
        return name.trimmed
    }

    static func asset(_ name: String, _ type: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: type),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            assertionFailure("\(name).\(type) is missing from the app")
            return ""
        }
        return text
    }

    // MARK: Contents

    /// The part of the page that changes. Live updates send only this.
    static func content(_ notes: PlayerNotes, path: String) -> String {
        content(notes) { "\(path)/image/\($0.handoutID.uuidString)?v=\($0.version)" }
    }

    private static func content(_ notes: PlayerNotes, source: (PlayerNotes.Picture) -> String?) -> String {
        let subtitle = (["Notes for \(notes.playerName)", notes.date].compactMap { $0 } + notes.moons).map { escape($0) }
        let header = "<header><h1>\(escape(notes.campaignName))</h1><p>\(subtitle.joined(separator: "<br>"))</p></header>"
            + stats(notes.stats)
        guard let latest = notes.latest else {
            return header + """
            <section class="empty"><h2>Nothing shared yet</h2>
            <p>Events, threads and handouts appear here by themselves when your GM shares them with you.</p></section>
            """
        }
        let jumps = notes.groups.indices.map { "<a href=\"#g\($0)\">\(escape(notes.groups[$0].title))</a>" }
        let groups = notes.groups.enumerated().map { index, group in
            """
            <section id="g\(index)"><h2>\(escape(group.title))</h2><div class="list">
            \(group.entries.map { row($0, source: source) }.joined(separator: "\n"))
            </div></section>
            """
        }
        return header + """
        <nav aria-label="Jump to"><a href="#latest">Latest</a>\(jumps.joined())</nav>
        <div class="columns">
        <section id="latest" data-entry="\(anchor(latest.id))" data-title="\(escape(latest.title))" data-shared="\(stamp(latest))">
        <h2>Latest</h2><article class="card"><h3>\(escape(latest.title))</h3>
        <p class="meta">\(escape(latest.kind)), shared \(time(latest.sharedAt))</p>
        \(latest.progress.map { meter($0) } ?? "")
        \(details(latest, source: source))</article></section>
        <div class="groups">\(groups.joined(separator: "\n"))</div>
        </div>
        """
    }

    private static func stats(_ stats: [PlayerNotes.Stat]) -> String {
        guard !stats.isEmpty else { return "" }
        let items = stats.map { "<div><dt>\(escape($0.name))</dt><dd>\(escape($0.value))</dd></div>" }
        return "<section id=\"stats\"><h2>Your stats</h2><dl>\(items.joined())</dl></section>"
    }

    private static func row(_ entry: PlayerNotes.Entry, source: (PlayerNotes.Picture) -> String?) -> String {
        let summary = entry.progress.map { meter($0) } ?? "<span class=\"excerpt\">\(escape(excerpt(entry)))</span>"
        return """
        <details id="\(anchor(entry.id))" data-shared="\(stamp(entry))">
        <summary><span class="title">\(escape(entry.title))</span>\(summary)</summary>
        <div class="body" id="\(textAnchor(entry.id))"><p class="meta">Shared \(time(entry.sharedAt))</p>\(details(entry, source: source))</div>
        </details>
        """
    }

    private static func details(_ entry: PlayerNotes.Entry, source: (PlayerNotes.Picture) -> String?) -> String {
        var parts: [String] = []
        if let detail = entry.detail { parts.append("<p class=\"detail\">\(escape(detail))</p>") }
        if let picture = entry.picture, let source = source(picture) {
            parts.append("<img src=\"\(source)\" width=\"\(picture.width)\" height=\"\(picture.height)\" alt=\"Picture for \(escape(entry.title))\">")
        }
        if !entry.text.isEmpty { parts.append("<p class=\"text\">\(escape(entry.text))</p>") }
        if let reasons = entry.progress?.reasons, !reasons.isEmpty {
            let items = reasons.map { "<li><span class=\"text\">\(escape($0.text))</span> <span class=\"meta\">\(time($0.date))</span></li>" }
            parts.append("<h4>What moved it</h4><ul class=\"reasons\">\(items.joined())</ul>")
        }
        for list in entry.links {
            let links = list.links.map { "<a href=\"#\(textAnchor($0.id))\">\(escape($0.name))</a>" }
            parts.append("<p class=\"links\"><span>\(escape(list.title))</span> \(links.joined(separator: ", "))</p>")
        }
        return parts.joined(separator: "\n")
    }

    // MARK: Pieces

    private static func document(title: String, head: String, body: String) -> String {
        """
        <!DOCTYPE html>
        <html lang="en"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="color-scheme" content="light dark"><meta name="referrer" content="no-referrer">
        <link rel="icon" href="data:,">
        <title>\(escape(title))</title>
        \(head)
        </head><body>
        \(body)
        </body></html>
        """
    }

    /// Where a track stands, with a bar when it has segments.
    private static func meter(_ progress: PlayerNotes.Progress) -> String {
        let bar = progress.segments.map { filled, total in
            let cells = (0..<total).map { $0 < filled ? "<i class=\"on\"></i>" : "<i></i>" }
            return "<span class=\"segments\" aria-hidden=\"true\">\(cells.joined())</span>"
        }
        return "<span class=\"meter\">\(bar ?? "")<span>\(escape(progress.summary))</span></span>"
    }

    private static func excerpt(_ entry: PlayerNotes.Entry) -> String {
        entry.text.isEmpty ? entry.detail ?? "" : String(entry.text.prefix(140))
    }

    private static func anchor(_ id: UUID) -> String { "e-\(id.uuidString)" }

    /// Links point inside the entry, because browsers open a closed entry to
    /// reach its contents. That works in saved files, which have no script.
    private static func textAnchor(_ id: UUID) -> String { "t-\(id.uuidString)" }

    private static func stamp(_ entry: PlayerNotes.Entry) -> Int { Int(entry.sharedAt.timeIntervalSince1970 * 1000) }

    private static func time(_ date: Date) -> String {
        escape(date.formatted(.dateTime.day().month().hour().minute()))
    }

    static func escape(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.utf8.count)
        for character in text {
            switch character {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            case "'": result += "&#39;"
            default: result.append(character)
            }
        }
        return result
    }
}
