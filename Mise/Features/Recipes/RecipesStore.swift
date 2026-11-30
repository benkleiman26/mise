import Foundation

/// Section 5.1's library screen.
///
/// 427 recipes in one alphabetical list is worse than no list: the answer to
/// "what are we eating on Thursday" is in there and cannot be found. So this
/// holds the search, the facets and the sort, and the view holds none of it.
@MainActor
@Observable
final class RecipesStore {
    enum Sort: String, CaseIterable, Identifiable {
        case standbysFirst, title, quickest, recentlyAdded
        var id: String { rawValue }

        var label: String {
            switch self {
            case .title: "A to Z"
            case .quickest: "Quickest first"
            case .standbysFirst: "Standbys first"
            case .recentlyAdded: "Added recently"
            }
        }
    }

    /// A time limit, in the sizes a weeknight actually comes in.
    enum TimeLimit: Int, CaseIterable, Identifiable {
        case twenty = 20, thirty = 30, fortyFive = 45
        var id: Int { rawValue }
        var label: String { "Under \(rawValue) min" }
    }

    private let recipes: any RecipeRepository

    private(set) var items: [Recipe] = []
    private(set) var loadProblem: String?

    var query: String = ""
    var selectedTags: Set<String> = []
    var selectedKinds: Set<DishType> = []
    var onlyFavourites = false
    /// The standbys, as their own control rather than one collection among
    /// forty. They answer a different question from the rest of the library:
    /// not what kind of dish this is, but whether it is one of the handful
    /// worth reaching for on a night that was going to end in a takeout
    /// order. See STANDBYS.md.
    var onlyStandbys = false
    var timeLimit: TimeLimit?
    var sort: Sort = .standbysFirst

    init(recipes: any RecipeRepository) {
        self.recipes = recipes
    }

    static let standbyTag = "standby"

    /// The tiers within the standbys, in the order a tired person wants them:
    /// what needs no cooking, what comes off the shelf alone, what is already
    /// cooked and waiting, and what Sunday was for.
    ///
    /// The order matters more than it looks. Five of the twenty standbys are
    /// not dinners, they are the Sunday prep components from STANDBYS.md, and
    /// sorting the block alphabetically puts A Pot of Grains, A Pot of White
    /// Beans and A Sheet Pan of Roasted Vegetables at the top of the app. At
    /// 6pm the first thing on the screen would be a pot of beans.
    static let standbyTiers = ["assemble", "pantry", "make ahead", "prep"]

    static func tier(of recipe: Recipe) -> String? {
        recipe.tags.first { tag in
            standbyTiers.contains { $0.caseInsensitiveCompare(tag) == .orderedSame }
        }?.lowercased()
    }

    /// Where a recipe sits in the standby order, or past the end if it is not
    /// a standby at all.
    static func tierIndex(of recipe: Recipe) -> Int {
        guard let tier = tier(of: recipe),
              let index = standbyTiers.firstIndex(of: tier)
        else { return standbyTiers.count }
        return index
    }

    static func isStandby(_ recipe: Recipe) -> Bool {
        recipe.tags.contains { $0.caseInsensitiveCompare(standbyTag) == .orderedSame }
    }

    /// The browse screen: a named block of standbys, then the rest.
    ///
    /// Only when nothing is typed and nothing is filtered. The moment either
    /// happens this is one unnamed section of `visible`, which is the screen
    /// exactly as it was, with its relevance ranking and its count line and
    /// its Clear button. The new code runs in one state.
    var sections: [(title: String?, recipes: [Recipe])] {
        let shown = visible
        guard sort == .standbysFirst, query.isEmpty, !hasFilters else {
            return [(nil, shown)]
        }
        let standbys = shown.filter(Self.isStandby).sorted { left, right in
            let a = Self.tierIndex(of: left)
            let b = Self.tierIndex(of: right)
            if a != b { return a < b }
            return left.title.localizedCaseInsensitiveCompare(right.title) == .orderedAscending
        }
        let rest = shown.filter { !Self.isStandby($0) }
        guard !standbys.isEmpty else { return [(nil, rest)] }
        return [("Standbys", standbys), ("Everything else", rest)]
    }

    /// Adds or removes the standby tag.
    ///
    /// Tags are read-only everywhere else in the app, so without this the
    /// block at the top of the library is frozen at whatever arrived with the
    /// seed. Twenty recipes is about four weeks for a household of four.
    func toggleStandby(_ recipe: Recipe) {
        do {
            if Self.isStandby(recipe) {
                recipe.tags.removeAll { $0.caseInsensitiveCompare(Self.standbyTag) == .orderedSame }
            } else {
                recipe.tags.append(Self.standbyTag)
            }
            recipe.updatedAt = .now
            try recipes.save()
            load()
        } catch {
            loadProblem = "That could not be saved. \(error)"
        }
    }

    /// What is currently narrowing the list, in words.
    ///
    /// A sheet holds the controls, which keeps the top of the screen calm and
    /// hides the state. So the state comes back out here, under the row, where
    /// "19 of 447" on its own would not say why.
    var filterSummary: String {
        var parts: [String] = []
        if onlyStandbys { parts.append("Standbys") }
        if onlyFavourites { parts.append("Favorites") }
        if let limit = timeLimit { parts.append(limit.label.lowercased()) }
        parts.append(contentsOf: selectedKinds
            .map(\.displayName)
            .sorted())
        parts.append(contentsOf: selectedTags.sorted())
        return parts.joined(separator: " · ")
    }

    /// How many separate choices are on, for the badge on the button.
    var filterCount: Int {
        var n = selectedKinds.count + selectedTags.count
        if onlyFavourites { n += 1 }
        if timeLimit != nil { n += 1 }
        return n
    }

    var hasFilters: Bool {
        !selectedTags.isEmpty || !selectedKinds.isEmpty || onlyFavourites
            || onlyStandbys || timeLimit != nil
    }

    func clearFilters() {
        selectedTags = []
        selectedKinds = []
        onlyFavourites = false
        onlyStandbys = false
        timeLimit = nil
    }

    /// Every dish type present in the library, with counts, in the order the
    /// enum declares rather than by popularity, so the row does not reshuffle
    /// itself as the library grows.
    var kinds: [(kind: DishType, count: Int)] {
        var counts: [DishType: Int] = [:]
        for recipe in items {
            for kind in Set(recipe.kinds) { counts[kind, default: 0] += 1 }
        }
        return DishType.allCases.compactMap { kind in
            guard let count = counts[kind], count > 0 else { return nil }
            return (kind: kind, count: count)
        }
    }

    /// Every tag in the library with how many recipes carry it, most used
    /// first. These are the NYT folders and the Mealime collections, which came
    /// across with the imports and are the closest thing to how the household
    /// already thinks about its recipes.
    var tags: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for recipe in items {
            // Deduped per recipe by `collections(of:)`, because two spellings
            // that fold together must not count the same recipe twice.
            for tag in Self.collections(of: recipe) {
                counts[tag, default: 0] += 1
            }
        }
        return counts
            .map { (name: $0.key, count: $0.value) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }
    }

    /// Folder names that say where a recipe was filed rather than what it is.
    ///
    /// DECISIONS.md already ruled on this: "Some folder names describe a
    /// status rather than a topic: Cooked Recipes, Recipe Box, Saved. Those
    /// become the `cooked` flag or nothing at all, never a tag." The import
    /// path never honoured it. The live library carries "Saved Recipes" on
    /// 168 recipes of 170 that have any tag, "Main Course" on 145, "Dinner"
    /// on 139 and "Recipes" on 43, so the four commonest answers to "how do
    /// you think about your recipes" are no answer at all.
    ///
    /// Done at display time rather than by rewriting the rows. Rewriting
    /// would stamp `updatedAt` on 170 recipes and send all of them over the
    /// wire to buy exactly what this buys.
    private static let notACollection: Set<String> = [
        "saved recipes", "saved", "recipes", "recipe box", "box", "cooked recipes",
        "cooked", "my recipes", "favorites", "favourites", "all recipes",
        "uncategorized", "uncategorised", "imported",
        // Meals rather than kinds. Every dinner is "dinner", and the Plan tab
        // is where a meal gets its slot.
        "main course", "main courses", "main", "mains", "dinner", "lunch",
        "breakfast", "entree", "entrees", "side dish", "side dishes",
        "appetizer", "appetizers", "appetiser", "appetisers", "brunch",
    ]

    /// This recipe's collections, folded and deduped, in the order its tags
    /// were written. One function, because the filter sheet and the recipe
    /// screen both say "Collections" and have to mean the same thing by it.
    static func collections(of recipe: Recipe) -> [String] {
        var seen: Set<String> = []
        var names: [String] = []
        for raw in recipe.tags {
            guard let name = collection(from: raw), seen.insert(name).inserted else { continue }
            names.append(name)
        }
        return names
    }

    /// The tag as a collection name, or nil when it is not one.
    ///
    /// DECISIONS.md: "Filler words are dropped too, so 'Easy Kid-Friendly
    /// Recipes' becomes 'kid friendly'". That is why the library holds both
    /// "Kid-Friendly" on 76 recipes and "Easy Kid-Friendly Recipes" on 70,
    /// as two rows, when they are one collection.
    static func collection(from raw: String) -> String? {
        var text = raw.lowercased()
        text = String(text.map { $0.isLetter || $0.isNumber ? $0 : " " })
        var words = text.split(separator: " ").map(String.init)

        // Leading and trailing filler only. "Easy Chicken" is filler plus a
        // thing; "Chicken and Rice" is not two things with filler between.
        let filler: Set<String> = ["easy", "quick", "simple", "best", "my", "our",
                                   "all", "recipes", "recipe", "favorite", "favourite"]
        while let first = words.first, filler.contains(first) { words.removeFirst() }
        while let last = words.last, filler.contains(last) { words.removeLast() }

        // Both forms are tested against the deny-list, because the filler
        // strip runs first and eats the evidence. "recipe" is filler, so
        // "Recipe Box" reached the guard as "box" and passed, and Recipe Box
        // is one of exactly three names DECISIONS.md spells out as never a
        // tag.
        let whole = text.split(separator: " ").joined(separator: " ")
        guard !notACollection.contains(whole) else { return nil }

        let name = words.joined(separator: " ")
        guard !name.isEmpty, !notACollection.contains(name) else { return nil }
        return name
    }

    /// Every word typed has to appear somewhere in the recipe, rather than the
    /// whole phrase appearing as one run of characters.
    ///
    /// Found on 2026-11-01: searching "lemon past" returned nothing while
    /// "Lemon Garlic Butter Pasta" sat in the list. People type the words they
    /// remember, not the title, and they stop typing halfway through a word.
    var visible: [Recipe] {
        let terms = Self.terms(in: query)

        let filtered = items.filter { recipe in
            if onlyFavourites, !recipe.isFavorite { return false }
            if onlyStandbys, !recipe.tags.contains(where: { $0.caseInsensitiveCompare(Self.standbyTag) == .orderedSame }) {
                return false
            }
            if let limit = timeLimit {
                // A recipe with no time recorded is not known to be quick, and
                // 159 of the owner's have none. Claiming them would make the
                // filter a lie.
                guard recipe.totalMinutes > 0, recipe.totalMinutes <= limit.rawValue else { return false }
            }
            if !selectedKinds.isEmpty {
                // Any of the chosen kinds, not all: "pasta or soup" is what
                // picking two of these means, since a dish is rarely both and
                // asking for both would always come back empty.
                let own = Set(recipe.kinds)
                guard !own.isDisjoint(with: selectedKinds) else { return false }
            }
            if !selectedTags.isEmpty {
                // Every chosen tag has to be on it. Narrowing is what a second
                // tap means.
                //
                // Both sides folded, the same way the list of collections is
                // built, or the two disagree: the row would read "kid
                // friendly" while the recipe carries "Kid-Friendly", and
                // tapping the row would empty the screen. It is also what
                // makes one tap find both the 76 recipes tagged
                // "Kid-Friendly" and the 70 tagged "Easy Kid-Friendly
                // Recipes", which are one collection written twice. A
                // selection that folds to nothing, meaning a name the cull
                // rejects, matches nothing rather than quietly widening the
                // result.
                let own = Set(Self.collections(of: recipe))
                let wanted = selectedTags.map(Self.collection(from:))
                guard wanted.allSatisfy({ name in
                    guard let name else { return false }
                    return own.contains(name)
                }) else { return false }
            }
            return true
        }

        guard !terms.isEmpty else { return filtered.sorted(by: order) }

        // Ranked, not filtered alphabetically.
        //
        // Searching used to join the title, the summary, the tags and every
        // ingredient name into one string and ask whether it contained the
        // word. So "chicken" returned every recipe holding chicken broth, and
        // the four hundred results came back A to Z, with no way to tell a
        // recipe called Chicken Soup from one that happens to use a stock
        // cube. The answer was in there and so was everything else.
        let scored = filtered.compactMap { recipe -> (Recipe, Int)? in
            let score = Self.relevance(of: recipe, to: terms)
            return score > 0 ? (recipe, score) : nil
        }
        return scored
            .sorted { left, right in
                if left.1 != right.1 { return left.1 > right.1 }
                return order(left.0, right.0)
            }
            .map(\.0)
    }

    /// How well a recipe answers the query, or zero if it does not.
    ///
    /// Every term still has to appear somewhere, which is what makes a second
    /// word narrow rather than widen. What changed is that where it appears
    /// decides the order: the title is what the dish is called, a tag is what
    /// somebody filed it under, and an ingredient is a thing it happens to
    /// contain, which is the weakest claim of the three and was previously
    /// worth exactly as much as the first.
    private static func relevance(of recipe: Recipe, to terms: [String]) -> Int {
        let title = tokens(recipe.title)
        let tags = recipe.tags.flatMap(tokens)
        let summary = tokens(recipe.summary)
        let ingredients = recipe.ingredients.flatMap { tokens($0.name) }

        var total = 0
        for term in terms {
            let here: Int
            if title.contains(term) { here = 10 }
            else if title.contains(where: { $0.hasPrefix(term) }) { here = 7 }
            else if tags.contains(where: { $0.hasPrefix(term) }) { here = 4 }
            else if summary.contains(where: { $0.hasPrefix(term) }) { here = 2 }
            else if ingredients.contains(where: { $0.hasPrefix(term) }) { here = 1 }
            else { return 0 }
            total += here
        }
        return total
    }

    /// Words, so a term matches the start of one rather than any run of
    /// letters anywhere. Searching for "pan" used to find "Japanese".
    private static func tokens(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private var order: (Recipe, Recipe) -> Bool {
        switch sort {
        case .title:
            return { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .quickest:
            // Unknown times go last rather than first, since zero would sort
            // them to the top and they are the least known, not the quickest.
            return { left, right in
                let a = left.totalMinutes == 0 ? Int.max : left.totalMinutes
                let b = right.totalMinutes == 0 ? Int.max : right.totalMinutes
                if a != b { return a < b }
                return left.title.localizedCaseInsensitiveCompare(right.title) == .orderedAscending
            }
        case .standbysFirst:
            // Inside the browse sections this never runs: `sections` orders
            // the standby block by tier itself. It is here so that choosing
            // the default sort while a search or a filter is on still means
            // something, and what it means is the same idea flattened.
            return { left, right in
                let a = Self.tierIndex(of: left)
                let b = Self.tierIndex(of: right)
                if a != b { return a < b }
                return left.title.localizedCaseInsensitiveCompare(right.title) == .orderedAscending
            }
        case .recentlyAdded:
            return { $0.createdAt > $1.createdAt }
        }
    }

    /// Split on anything that is not a letter or a digit, so "lemon, garlic"
    /// and "lemon garlic" behave the same.
    private static func terms(in query: String) -> [String] {
        query
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }



    func load() {
        do {
            items = try recipes.all()
            loadProblem = nil
        } catch {
            items = []
            loadProblem = "The recipe library could not be read. \(error)"
        }
    }

    func toggleFavourite(_ recipe: Recipe) {
        do {
            recipe.isFavorite.toggle()
            recipe.updatedAt = .now
            try recipes.save()
        } catch {
            loadProblem = "That could not be saved. \(error)"
        }
    }
}
