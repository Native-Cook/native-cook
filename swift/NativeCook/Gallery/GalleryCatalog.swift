import Foundation

/// The registry arranged as the website's tree: parent group → child category → blocks. Categories
/// with no block in this app, and groups left empty by that, are left out.
enum GalleryCatalog {
    struct Category: Identifiable, Hashable {
        let id: String
        let name: String
        let parent: String
        let parentName: String
        let blocks: [Block]

        static func == (a: Category, b: Category) -> Bool { a.id == b.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    struct Group: Identifiable {
        let id: String
        let name: String
        let categories: [Category]
        var count: Int { categories.reduce(0) { $0 + $1.blocks.count } }
    }

    static let groups: [Group] = {
        let byTitle = Dictionary(grouping: blockRegistry, by: \.category)
        var groups: [Group] = blockCategoryGroups.compactMap { group in
            let categories = group.categories.compactMap { category -> Category? in
                guard let blocks = byTitle[category.title], !blocks.isEmpty else { return nil }
                return Category(id: category.id, name: category.name, parent: group.id,
                                parentName: group.name, blocks: blocks)
            }
            return categories.isEmpty ? nil : Group(id: group.id, name: group.name, categories: categories)
        }
        // A block whose category is not in the tree yet still gets a place, at the end.
        let known = Set(blockCategoryGroups.flatMap { $0.categories.map(\.title) })
        var seen: [String] = []
        for block in blockRegistry where !known.contains(block.category) && !seen.contains(block.category) {
            seen.append(block.category)
        }
        if !seen.isEmpty {
            groups.append(Group(id: "other", name: "Other", categories: seen.map { title in
                Category(id: title.lowercased(), name: title, parent: "other", parentName: "Other",
                         blocks: byTitle[title] ?? [])
            }))
        }
        return groups
    }()

    static func category(of block: Block) -> Category? {
        groups.lazy.flatMap(\.categories).first { $0.blocks.contains { $0.slug == block.slug } }
    }

    static func group(id: String) -> Group? { groups.first { $0.id == id } }

    /// Blocks whose name or spec holds every word of the query, names first.
    static func search(_ query: String) -> [Block] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        let ordered = groups.flatMap(\.categories).flatMap(\.blocks)
        let matches = ordered.filter { block in
            let text = (block.name + " " + block.spec + " " + block.category).lowercased()
            return words.allSatisfy(text.contains)
        }
        return matches.filter { block in words.allSatisfy(block.name.lowercased().contains) }
            + matches.filter { block in !words.allSatisfy(block.name.lowercased().contains) }
    }
}
