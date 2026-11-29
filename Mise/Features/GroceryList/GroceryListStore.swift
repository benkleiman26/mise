import Foundation

/// The hero screen's store. Builds `ListGenerator`'s inputs out of what is in
/// the store, runs it, and writes the result back as `GroceryItem` rows.
///
/// Section 5.3 rule by rule happens inside `ListGenerator`, which is tested
/// against the real seed library. This file is only the wiring.
@MainActor
@Observable
final class GroceryListStore {
    struct Section: Identifiable {
        let aisle: Aisle
        let items: [GroceryItem]
        var title: String { aisle.displayName }
        var id: String { aisle.rawValue }
    }

    private let lists: any GroceryListRepository
    private let plans: any MealPlanRepository
    private let recipes: any RecipeRepository
    private let canonicalItems: any CanonicalItemRepository
    private let pantry: any PantryRepository
    private let households: any HouseholdRepository

    private(set) var sections: [Section] = []
    private(set) var generatedAt: Date?
    private(set) var problem: String?

    /// A shopping list should get shorter as you shop. Ticked rows leave the
    /// list rather than sitting there struck through, because the thing a
    /// shopper wants to see is what is left.
    var showsCompleted = false {
        didSet { if showsCompleted != oldValue { load() } }
    }

    /// Counted off the whole list rather than off what is on screen, which is
    /// the point: hiding the ticked ones must not change what the footer says
    /// is left.
    private(set) var remainingCount = 0
    private(set) var completedCount = 0
    /// Whether there is a list at all, as opposed to one with nothing left on
    /// it. An empty screen means two very different things.
    private(set) var hasList = false

    /// Meals on the plan that put nothing on the list, because the recipe has
    /// no ingredients recorded. Said out loud, because the alternative is a
    /// short list and no reason for it.
    private(set) var mealsWithoutIngredients: [String] = []


    init(
        lists: any GroceryListRepository,
        plans: any MealPlanRepository,
        recipes: any RecipeRepository,
        canonicalItems: any CanonicalItemRepository,
        pantry: any PantryRepository,
        households: any HouseholdRepository
    ) {
        self.lists = lists
        self.plans = plans
        self.recipes = recipes
        self.canonicalItems = canonicalItems
        self.pantry = pantry
        self.households = households
    }

    var isEmpty: Bool { sections.isEmpty }

    /// Whether this week has any meals on it.
    ///
    /// The two buttons that make a list are disabled when it does not. The
    /// honest answer to "make the list" with nothing planned is that there is
    /// nothing to make it from, and a disabled button says so before the tap
    /// instead of after it.
    ///
    /// Only the plan is read, not the library, because this is evaluated on
    /// every render and the library is hundreds of recipes. A meal pointing at
    /// a recipe this phone has not got still counts as a planned meal here,
    /// which is the right answer for whether the button should work.
    ///
    /// A failed read answers yes, so that a database that cannot be read looks
    /// like a database that cannot be read rather than like an empty week.
    /// `regenerate()` then reports the real error.
    var hasPlannedMeals: Bool {
        guard let all = try? plans.all() else { return true }
        let weekStart = PlanStore.currentWeekStart
        return all.contains {
            Calendar.current.isDate($0.weekStartDate, inSameDayAs: weekStart) && !$0.entries.isEmpty
        }
    }

    /// The meals a row came from, by title. Section 5.3: tap an item and see
    /// which meals need it, which is how a shopper decides whether to skip it.
    func meals(for item: GroceryItem) -> [String] {
        guard !item.sourceRecipeIDs.isEmpty else { return [] }
        let wanted = Set(item.sourceRecipeIDs)
        let titles = (try? recipes.all())?
            .filter { wanted.contains($0.id) }
            .map(\.title) ?? []
        return titles.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func load() {
        do {
            guard let list = try currentList() else {
                sections = []
                generatedAt = nil
                hasList = false
                remainingCount = 0
                completedCount = 0
                return
            }
            show(list)
            problem = nil
        } catch {
            // Every one of these, not just the rows.
            //
            // The catch used to clear `sections` and write a correct error
            // string while leaving the three counters holding whatever the
            // last good load put there, and the view picks its branch from
            // exactly those. So a read failure rendered "Everything is ticked
            // off. All 23 items, bought." and the error was rendered inside a
            // branch that case can never reach.
            //
            // This is the mechanism behind a week of bugs found by noticing a
            // wrong number in a shop. The screen could not say it had failed,
            // so the only detector left was arithmetic.
            sections = []
            hasList = false
            remainingCount = 0
            completedCount = 0
            mealsWithoutIngredients = []
            problem = "The grocery list could not be read. \(error)"
        }
    }

    /// Section 4: regenerating preserves the check state of unchanged items and
    /// every manual item. `ListGenerator` does that; this hands it the old list.
    func regenerate() {
        do {
            let householdID = try self.householdID()
            let existing = try currentList()

            // An empty week is not an instruction to empty the list.
            //
            // Nothing stopped this. With no meals planned the generator
            // returns nothing, every row falls outside `kept`, and each one
            // goes out through `lists.deleteItem`, which records a tombstone.
            // A tombstone is not an absence, it is a decision: the other
            // phone reads it as "this was taken off the list" and removes its
            // own copy. So one tap on a Monday wipes a list somebody else is
            // shopping from, on a phone that never saw the tap.
            //
            // And Monday is the ordinary case, not the unlucky one. The plan
            // is keyed to the current week, so on the first day of a new week
            // `planInputs()` is empty for everybody, every time.
            guard try !planInputs().isEmpty else {
                problem = "Nothing is planned for this week, so there is nothing to make a list from. "
                    + "The list you have is untouched."
                return
            }

            let previous = existing?.orderedItems.map { draft($0) } ?? []

            let generated = try makeGenerator().generate(plan: try planInputs(), carryingOver: previous)
            mealsWithoutIngredients = generated.mealsWithoutIngredients

            let list = existing ?? GroceryList(
                id: StableID.groceryList(householdID: householdID),
                householdID: householdID
            )
            if existing == nil { lists.insert(list) }

            // Updated in place, keyed by what each line is rather than by when
            // it was made.
            //
            // Clearing the list and building it again was simpler and wrong in
            // two ways once a second phone exists. It wrote a tombstone per
            // row, and a tombstone is a decision: the other phone reads it as
            // "this was taken off the list" and removes its own copy. And the
            // replacement rows carried new random ids, so both phones ended up
            // with their own "2 lemons" and the list showed everything twice.
            var byID: [UUID: GroceryItem] = [:]
            for row in list.items { byID[row.id] = row }

            var kept: Set<UUID> = []
            for (index, item) in generated.items.enumerated() {
                // Two lines that key the same would collide. The generator
                // merges on the canonical item so this should not happen, but
                // the tie-break has to be deterministic rather than lucky:
                // both phones must land on the same answer.
                var tieBreak = 0
                var id = StableID.groceryItem(
                    listID: list.id,
                    canonicalItemID: item.canonicalItemID,
                    displayName: item.displayName
                )
                while kept.contains(id) {
                    tieBreak += 1
                    id = StableID.groceryItem(
                        listID: list.id,
                        canonicalItemID: item.canonicalItemID,
                        displayName: item.displayName,
                        tieBreak: tieBreak
                    )
                }
                kept.insert(id)

                if let row = byID[id] {
                    row.position = index
                    row.canonicalItemID = item.canonicalItemID
                    row.displayName = item.displayName
                    row.quantities = item.quantities
                    row.manualQuantities = item.manualQuantities
                    row.aisle = item.aisle
                    row.isChecked = item.isChecked
                    row.sourceRecipeIDs = item.sourceRecipeIDs
                    row.isManual = item.isManual
                    row.updatedAt = .now
                } else {
                    let row = GroceryItem(
                        id: id,
                        householdID: householdID,
                        position: index,
                        canonicalItemID: item.canonicalItemID,
                        displayName: item.displayName,
                        quantities: item.quantities,
                        manualQuantities: item.manualQuantities,
                        aisle: item.aisle,
                        isChecked: item.isChecked,
                        sourceRecipeIDs: item.sourceRecipeIDs,
                        isManual: item.isManual
                    )
                    row.list = list
                    list.items.append(row)
                }
            }

            let gone = list.items.filter { !kept.contains($0.id) }
            list.items.removeAll { !kept.contains($0.id) }
            for row in gone { lists.deleteItem(row) }
            list.generatedAt = .now
            list.updatedAt = .now
            try lists.save()

            show(list)
            problem = nil
        } catch {
            problem = "The list could not be made. \(error)"
        }
    }

    func toggle(_ item: GroceryItem) {
        do {
            item.isChecked.toggle()
            item.updatedAt = .now
            try lists.save()
            load()
        } catch {
            problem = "That could not be saved. \(error)"
        }
    }

    /// Section 5.3: a manual item survives regeneration, which is how the dish
    /// soap stays on the list.
    func addManual(_ text: String) {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        do {
            let householdID = try self.householdID()
            let list: GroceryList
            if let existing = try currentList() {
                list = existing
            } else {
                list = GroceryList(
                    id: StableID.groceryList(householdID: householdID),
                    householdID: householdID
                )
                lists.insert(list)
            }

            let parsed = IngredientParser.parse(name)
            let match = try makeMatcher().match(parsed.name)
            let display = parsed.name.isEmpty ? name : parsed.name
            let hand = parsed.quantity.map { [Quantity($0, parsed.unit)] } ?? []

            // Asked for on 2026-11-01: typing something already on the list
            // adds to that row rather than making a second one. The hand added
            // part is recorded separately so the next regeneration adds it
            // once instead of compounding it.
            if let existing = row(in: list, matching: match.item?.id, named: display) {
                existing.quantities = UnitConverter.combine(existing.quantities + hand)
                existing.manualQuantities = UnitConverter.combine(existing.manualQuantities + hand)
                // There is more to buy than when it was ticked.
                existing.isChecked = false
                existing.updatedAt = .now
            } else {
                // The same key the generator uses, so that regenerating
                // updates this row rather than deleting it and making a new
                // one, and so that both phones adding "paper towels" by hand
                // end up with one line instead of two.
                let row = GroceryItem(
                    id: StableID.groceryItem(
                        listID: list.id,
                        canonicalItemID: match.item?.id,
                        displayName: display
                    ),
                    householdID: householdID,
                    position: (list.items.map(\.position).max() ?? -1) + 1,
                    canonicalItemID: match.item?.id,
                    displayName: display,
                    quantities: hand,
                    manualQuantities: hand,
                    aisle: match.aisle,
                    isManual: true
                )
                row.list = list
                list.items.append(row)
            }
            list.updatedAt = .now
            try lists.save()
            show(list)
        } catch {
            problem = "That item could not be added. \(error)"
        }
    }

    /// Applies what the detail sheet was edited to, in one write.
    ///
    /// One write rather than one per field, because every write stamps
    /// `updatedAt` and becomes a record the other phone has to take, and a
    /// person correcting a name types twelve times to mean one change.
    func update(_ item: GroceryItem, name: String, amount: String, aisle: Aisle) {
        do {
            let newName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let typed = amount.trimmingCharacters(in: .whitespacesAndNewlines)
            var changed = false

            if !newName.isEmpty, newName != item.displayName {
                item.displayName = newName
                changed = true
            }

            let amounts: [Quantity]
            if typed.isEmpty {
                amounts = []
            } else {
                let parsed = IngredientParser.parse(typed)
                amounts = parsed.quantity.map { UnitConverter.combine([Quantity($0, parsed.unit)]) } ?? []
            }
            if amounts != item.quantities {
                // Both, because a person who has typed over the amount means
                // the list to say that, and the manual half is what survives
                // the next regeneration.
                item.quantities = amounts
                item.manualQuantities = amounts
                changed = true
            }

            if aisle != item.aisle {
                item.aisle = aisle
                // An item the grocery table knows moves the table with it.
                // Putting acai in Produce once should put it there next week
                // and on the other phone, not just on this line of this list.
                if let canonicalID = item.canonicalItemID,
                   let canonical = try canonicalItems.find(id: canonicalID) {
                    canonical.aisle = aisle
                    canonical.updatedAt = .now
                }
                changed = true
            }

            guard changed else { return }
            item.updatedAt = .now
            try lists.save()
            load()
        } catch {
            problem = "That could not be saved. \(error)"
        }
    }

    func delete(_ item: GroceryItem) {
        do {
            item.list?.items.removeAll { $0.id == item.id }
            lists.deleteItem(item)
            try lists.save()
            load()
        } catch {
            problem = "That item could not be removed. \(error)"
        }
    }

    // MARK: - Private

    private func show(_ list: GroceryList) {
        let all = list.orderedItems
        hasList = true
        remainingCount = all.filter { !$0.isChecked }.count
        completedCount = all.count - remainingCount

        let shown = showsCompleted ? all : all.filter { !$0.isChecked }
        let walk = (try? aisleWalk()) ?? Aisle.allCases

        let grouped = Dictionary(grouping: shown, by: \.aisle)
        sections = walk.compactMap { aisle in
            guard let items = grouped[aisle], !items.isEmpty else { return nil }
            return Section(aisle: aisle, items: items)
        }
        generatedAt = list.generatedAt
    }



    /// The row a hand typed item belongs on, by canonical item when both have
    /// one and by normalized name otherwise. Same test `ListGenerator` uses, so
    /// adding by hand and regenerating agree about what counts as one line.
    private func row(in list: GroceryList, matching id: UUID?, named name: String) -> GroceryItem? {
        list.items.first { row in
            if let mine = id, let theirs = row.canonicalItemID { return mine == theirs }
            return CanonicalMatcher.normalize(row.displayName) == CanonicalMatcher.normalize(name)
        }
    }

    private func currentList() throws -> GroceryList? {
        try lists.all().sorted { $0.generatedAt > $1.generatedAt }.first
    }

    private func householdID() throws -> UUID {
        guard let household = try households.all().first else { throw ListError.notReady }
        return household.id
    }

    private func makeMatcher() throws -> CanonicalMatcher {
        CanonicalMatcher(items: try canonicalItems.all().map(CanonicalCandidate.init))
    }

    private func makeGenerator() throws -> ListGenerator {
        // The pantry does not touch the list.
        //
        // Section 5.3 says the generator drops what the pantry says we have,
        // and the generator still can: the behaviour is intact and tested, and
        // turning it back on is this one argument. The app does not use it.
        //
        // The pantry records what somebody last said rather than what is in
        // the cupboard, and the gap between those two silently removes things
        // from a shopping list. Two dinners produced a list that did not
        // mention spaghetti, because spaghetti is a staple and the pantry
        // believed there was some. Being told to buy salt you already have
        // costs one tap. Not being told to buy the pasta costs the dinner.
        //
        // So every planned ingredient goes on the list and the shopper ticks
        // off what they have, which is the thing they can see and the pantry
        // cannot.
        return ListGenerator(
            matcher: try makeMatcher(),
            aisleOrder: try aisleWalk()
        )
    }

    /// Section 5.3: the store walk order the household set in Settings, or the
    /// built in order when they have not touched it.
    private func aisleWalk() throws -> [Aisle] {
        let saved = try households.all().first?.preferences?.aisleOrder ?? []
        return saved.isEmpty ? Aisle.allCases : saved
    }

    private func planInputs() throws -> [PlannedMealInput] {
        let weekStart = PlanStore.currentWeekStart
        guard let plan = try plans.all().first(where: { Calendar.current.isDate($0.weekStartDate, inSameDayAs: weekStart) }) else {
            return []
        }
        let byID = Dictionary(try recipes.all().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        return plan.orderedEntries.compactMap { meal in
            guard let recipe = byID[meal.recipeID] else { return nil }
            return PlannedMealInput(recipe: input(for: recipe), servings: meal.servings)
        }
    }

    private func input(for recipe: Recipe) -> RecipeInput {
        RecipeInput(
            id: recipe.id,
            title: recipe.title,
            baseServings: recipe.baseServings,
            ingredients: recipe.orderedIngredients.map {
                IngredientInput(
                    name: $0.name,
                    quantity: $0.quantity,
                    unit: $0.unit,
                    isOptional: $0.isOptional,
                    canonicalItemID: $0.canonicalItemID
                )
            }
        )
    }

    private func draft(_ item: GroceryItem) -> GroceryDraftItem {
        GroceryDraftItem(
            canonicalItemID: item.canonicalItemID,
            displayName: item.displayName,
            quantities: item.quantities,
            aisle: item.aisle,
            sourceRecipeIDs: item.sourceRecipeIDs,
            isOptional: false,
            isManual: item.isManual,
            isChecked: item.isChecked,
            needsCategorising: item.canonicalItemID == nil && !item.isManual,
            manualQuantities: item.manualQuantities
        )
    }

    enum ListError: LocalizedError {
        case notReady
        var errorDescription: String? {
            "Mise has not finished setting up. Close the app and open it again."
        }
    }
}
