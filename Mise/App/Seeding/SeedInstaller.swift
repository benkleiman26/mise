import Foundation

/// Puts the contents of `SeedCatalog` into the store on first launch, and does
/// nothing at all on every launch after that.
///
/// Idempotency comes from `StableID`: every seeded record's id is derived from a
/// stable key, so "have I already added this" is a set membership test rather
/// than a flag someone can forget to set. That matters because this runs on
/// every launch, dozens of times a day in the simulator, and because a device
/// that seeds before it ever syncs must not create a second copy of the table.
///
/// It lives in `App/Seeding` rather than `Domain/Services` because it writes
/// models, and `Domain/Services` is kept free of SwiftData so the list math can
/// move to a package later without untangling anything. See DECISIONS.md.
@MainActor
struct SeedInstaller {
    let households: any HouseholdRepository
    let users: any UserRepository
    let canonicalItems: any CanonicalItemRepository
    let recipes: any RecipeRepository
    let pantry: any PantryRepository

    /// Where the record of which staples have already been offered lives.
    ///
    /// Injectable so a test gets its own, because this is the one piece of
    /// seeding that remembers something outside the store, and two tests
    /// sharing `.standard` would have the second one find the first one's
    /// answers already there.
    var defaults: UserDefaults = .standard

    static let householdName = "My Kitchen"
    static let firstUserName = "You"

    @discardableResult
    func install(_ catalog: SeedCatalog) throws -> SeedReport {
        var report = SeedReport()

        let household = try installHousehold(catalog: catalog, report: &report)
        let itemsByName = try installCanonicalItems(catalog, household: household, report: &report)
        try installRecipes(catalog, household: household, itemsByName: itemsByName, report: &report)
        try installStaplePantryEntries(catalog, household: household, itemsByName: itemsByName, report: &report)
        try withdrawStaplesNobodyWanted(catalog, itemsByName: itemsByName, report: &report)
        try classifyRecipes(report: &report)

        try households.save()
        return report
    }

    /// Gives a dish type to anything that has none.
    ///
    /// It runs on every launch and does nothing on almost all of them, which is
    /// the point: 427 recipes were already imported before the classifier
    /// existed and reimporting them to pick it up would have been a poor trade
    /// for the owner. A recipe classified once is skipped from then on.
    private func classifyRecipes(report: inout SeedReport) throws {
        // Read again, per recipe, when the rules are newer than the answer.
        //
        // The skip-what-is-answered rule is right on an ordinary launch and
        // wrong the once. A recipe keeps the first answer it was ever given,
        // so a rule that was wrong stays wrong forever: fixing the double
        // counted sheet pan signs would have left all 59 of them filed as
        // sheet pan dinners and spared only recipes imported afterwards. The
        // screen about to be built on these labels would have been built on
        // the old ones.
        //
        // The marker is on the recipe rather than on the device, for two
        // reasons. A device key is a one way door: write it on a launch that
        // saw a library of 65 because the first sync has not landed, and the
        // 292 that arrive a minute later are never read. And `externalIDs`
        // travels (SyncMapper.swift:178 and :605), so a recipe arriving from
        // the other phone brings the version that classified it and is not
        // read again for nothing.
        //
        // `updatedAt` is deliberately NOT stamped. The rules changing is not
        // somebody editing a recipe, and claiming it is costs two things.
        // Every relabelled recipe would go over the wire, and worse, the
        // tombstone rule at SyncMapper.swift:733 keeps a recipe whose
        // `updatedAt` is newer than the deletion, so a machine made relabel
        // would resurrect recipes the other phone had deleted. There is
        // nothing to send anyway: both phones run these rules and reach the
        // same answer.
        for recipe in try recipes.all() {
            let seen = Int(recipe.externalIDs[Self.classifierVersionField] ?? "") ?? 0
            guard seen < Self.classifierVersion || recipe.dishTypes.isEmpty else { continue }

            let kinds = DishTypeClassifier.classify(recipe).map(\.rawValue)
            recipe.externalIDs[Self.classifierVersionField] = String(Self.classifierVersion)

            // Including to nothing. A label the rules no longer stand behind
            // is the thing being fixed, so leaving it would be keeping the
            // bug and paying for the pass.
            guard kinds != recipe.dishTypes else { continue }
            recipe.dishTypes = kinds
            report.recipeKindsRewritten += 1
        }
    }

    /// What a seeded record claims for `updatedAt`.
    ///
    /// Sync settles a conflict by taking the newer `updatedAt`, so a record
    /// stamped with the moment it was seeded is asserting that somebody edited
    /// it just then, and nobody did. A phone joining an existing household
    /// seeds its own defaults minutes before its first sync, and minutes ago
    /// beats anything the household actually changed last week. The joining
    /// phone would quietly overwrite the household with its own factory
    /// settings.
    ///
    /// A seeded default has to make the weakest claim there is, so it makes
    /// the weakest one available. Anything anybody has ever actually done
    /// beats it.
    static let seededAt = Date(timeIntervalSince1970: 0)

    // MARK: - Household

    private func installHousehold(catalog: SeedCatalog, report: inout SeedReport) throws -> Household {
        let householdID = StableID.household()

        if let existing = try households.find(id: householdID) {
            return existing
        }

        // Section 4 names the first household's settings exactly: pescetarian,
        // no restrictions, dislikes olives, 4 servings, US units.
        let household = Household(
            id: householdID, name: Self.householdName,
            createdAt: Self.seededAt, updatedAt: Self.seededAt
        )
        let preferences = HouseholdPreferences(
            id: StableID.preferences(householdID: householdID),
            householdID: householdID,
            menuType: .pescetarian,
            restrictions: [],
            dislikedIngredients: ["olives"],
            defaultServings: 4,
            units: .us,
            aisleOrder: catalog.aisleOrder,
            createdAt: Self.seededAt,
            updatedAt: Self.seededAt
        )
        household.preferences = preferences

        households.insert(household)
        report.householdsInserted += 1
        report.preferencesInserted += 1

        // One member, so the household is never memberless and Phase 5 has
        // somewhere to attach an Apple id. There is no sign-in in v1.
        let userID = StableID.user(key: "owner")
        let existingUser = try users.find(id: userID)
        if existingUser == nil {
            let user = User(
                id: userID, householdID: householdID, displayName: Self.firstUserName,
                createdAt: Self.seededAt, updatedAt: Self.seededAt
            )
            users.insert(user)
            household.memberUserIDs = [userID]
            report.usersInserted += 1
        }

        return household
    }

    // MARK: - Canonical items

    private func installCanonicalItems(
        _ catalog: SeedCatalog,
        household: Household,
        report: inout SeedReport
    ) throws -> [String: CanonicalItem] {
        var byName: [String: CanonicalItem] = [:]
        // By id as well as by name, because the loop below looks up every one
        // of 395 seeds and `find(id:)` fetches the whole table and scans it.
        // That is 395 full reads on every launch, for a table that was already
        // read once right here.
        var byID: [UUID: CanonicalItem] = [:]

        for item in try canonicalItems.all() {
            byName[SeedCatalog.key(item.name)] = item
            byID[item.id] = item
        }
        let existing = Set(byID.keys)

        for seed in catalog.canonicalItems {
            let id = StableID.canonicalItem(name: seed.name)

            // An item that is already here still has to be brought up to date.
            //
            // Skipping it outright was the original rule, and it meant every
            // alias added to an existing item after first launch was never
            // written. 126 aliases from the owner's real import sat in the
            // resource file doing nothing, because the matcher reads the store
            // and the store was two versions behind. The table is going to
            // keep growing every time an import finds a gap in it, so the
            // refresh matters more than the saving.
            if existing.contains(id) {
                guard let item = byID[id] else { continue }
                if item.aliases != seed.aliases
                    || item.aisle != seed.aisle
                    || item.isStaple != seed.isStaple
                    || item.defaultUnit != seed.defaultUnit {
                    item.aliases = seed.aliases
                    item.aisle = seed.aisle
                    item.isStaple = seed.isStaple
                    item.defaultUnit = seed.defaultUnit
                    // Deliberately not restamping `updatedAt`. This is the
                    // app's own shipped data being brought up to date on this
                    // device, not anybody editing anything, and claiming
                    // otherwise would have each phone push its bundle over the
                    // other's every time the two were on different versions.
                    report.canonicalItemsUpdated += 1
                }
                byName[SeedCatalog.key(seed.name)] = item
                continue
            }

            let item = CanonicalItem(
                id: id,
                householdID: household.id,
                name: seed.name,
                aliases: seed.aliases,
                aisle: seed.aisle,
                isStaple: seed.isStaple,
                defaultUnit: seed.defaultUnit,
                createdAt: Self.seededAt,
                updatedAt: Self.seededAt
            )
            canonicalItems.insert(item)
            byName[SeedCatalog.key(seed.name)] = item
            byID[item.id] = item
            report.canonicalItemsInserted += 1
        }

        return byName
    }

    // MARK: - Recipes

    private func installRecipes(
        _ catalog: SeedCatalog,
        household: Household,
        itemsByName: [String: CanonicalItem],
        report: inout SeedReport
    ) throws {
        let existing = try recipes.existingIDs()

        for seed in catalog.recipes {
            let recipeID = StableID.recipe(seedID: seed.id)
            if existing.contains(recipeID) { continue }

            let recipe = Recipe(
                id: recipeID,
                householdID: household.id,
                title: seed.title,
                summary: seed.summary,
                sourceType: seed.sourceType,
                prepMinutes: seed.prepMinutes,
                cookMinutes: seed.cookMinutes,
                baseServings: seed.baseServings,
                tags: seed.tags,
                cookware: seed.cookware,
                externalIDs: ["seedID": seed.id]
            )

            // Position is what makes the order survive a round trip through
            // SwiftData, which does not promise one for a relationship.
            var ingredientIDsByKey: [String: UUID] = [:]
            var ingredients: [Ingredient] = []

            for (position, line) in seed.ingredients.enumerated() {
                let ingredientID = StableID.ingredient(recipeSeedID: seed.id, position: position)
                let canonical = catalog.canonicalName(for: line.canonicalKey)
                    .flatMap { itemsByName[SeedCatalog.key($0)] }

                if canonical == nil {
                    // Section 5.1 says this cannot happen in the seed set, and
                    // tools/resource-lint refuses a file where it does. Record
                    // it rather than crashing, so a bad resource is visible in
                    // Settings instead of taking the app down on launch.
                    report.unresolvedIngredients.append("\(seed.id): \(line.canonicalKey)")
                }

                let ingredient = Ingredient(
                    id: ingredientID,
                    householdID: household.id,
                    position: position,
                    name: line.name,
                    canonicalItemID: canonical?.id,
                    quantity: line.quantity,
                    unit: line.unit ?? canonical?.defaultUnit,
                    preparation: line.preparation,
                    isOptional: line.isOptional,
                    aisle: canonical?.aisle ?? .other
                )
                ingredients.append(ingredient)
                ingredientIDsByKey[SeedCatalog.key(line.canonicalKey)] = ingredientID
                report.ingredientsInserted += 1
            }

            var steps: [RecipeStep] = []
            for (position, line) in seed.steps.enumerated() {
                let refs = line.ingredientRefs.compactMap { ingredientIDsByKey[SeedCatalog.key($0)] }
                if refs.count != line.ingredientRefs.count {
                    report.unresolvedStepReferences.append("\(seed.id): step \(position + 1)")
                }

                steps.append(
                    RecipeStep(
                        id: StableID.step(recipeSeedID: seed.id, position: position),
                        householdID: household.id,
                        position: position,
                        text: line.text,
                        timerSeconds: line.timerSeconds,
                        ingredientRefs: refs
                    )
                )
                report.stepsInserted += 1
            }

            recipe.ingredients = ingredients
            recipe.steps = steps
            recipes.insert(recipe)
            report.recipesInserted += 1
        }
    }

    // MARK: - Pantry

    /// A shelf stable staple defaults to `have`, which is the whole reason salt
    /// and olive oil stay off the list. Section 1a calls that out as one of
    /// Mealime's misses.
    ///
    /// A perishable staple does not. Eggs, milk, butter, onions and garlic are
    /// staples in the sense that every kitchen has them, and also the things a
    /// household runs out of weekly. Starting them at `have` means Mise quietly
    /// drops them from the list and the shopper comes home without eggs, which
    /// is a worse failure than one extra row to untick. They start at `low`,
    /// which section 4 includes on the list.
    private func installStaplePantryEntries(
        _ catalog: SeedCatalog,
        household: Household,
        itemsByName: [String: CanonicalItem],
        report: inout SeedReport
    ) throws {
        let existing = try pantry.existingIDs()

        // Which staples this device has already offered.
        //
        // Without it, untracking a staple lasts until the next launch and then
        // comes back, because the only test was whether the entry is here and
        // an untracked item is precisely one that is not. Seeding would argue
        // with the user forever, and they would lose. Recording what was
        // offered rather than what is present separates "never seeded" from
        // "seeded and then deliberately removed", which is the distinction the
        // whole thing turns on.
        //
        // Per device, like the rest of seeding. A staple added to the catalog
        // in a later version is still offered once.
        let alreadyOffered = Set(defaults.stringArray(forKey: Self.offeredStaplesKey) ?? [])
        var offered = alreadyOffered

        for seed in catalog.canonicalItems where seed.isStaple {
            guard let item = itemsByName[SeedCatalog.key(seed.name)] else { continue }
            let entryID = StableID.pantryEntry(householdID: household.id, canonicalItemID: item.id)
            offered.insert(entryID.uuidString)

            if existing.contains(entryID) { continue }
            if alreadyOffered.contains(entryID.uuidString) { continue }

            pantry.insert(
                PantryEntry(
                    id: entryID,
                    householdID: household.id,
                    canonicalItemID: item.id,
                    status: Self.startingStatus(for: item.aisle),
                    createdAt: Self.seededAt,
                    updatedAt: Self.seededAt
                )
            )
            report.pantryEntriesInserted += 1
        }

        defaults.set(offered.sorted(), forKey: Self.offeredStaplesKey)
    }

    /// Takes back a staple this app offered and has since thought better of.
    ///
    /// Seeding only ever added. A version that marked thirty-five things
    /// staples put thirty-five rows in everybody's pantry, and unmarking them
    /// in the catalogue stops new ones being offered while leaving every row
    /// already created exactly where it was. On a phone that means the mistake
    /// is permanent, and on two phones it means the other one keeps pushing it
    /// back.
    ///
    /// Only entries nobody has touched. A seeded entry still carries
    /// `seededAt`, so an `updatedAt` of anything else is somebody having said
    /// something about that item, and this has no business undoing it.
    ///
    /// Deleted through the repository rather than quietly, so the tombstone
    /// reaches the other phone and the row goes there too.
    private func withdrawStaplesNobodyWanted(
        _ catalog: SeedCatalog,
        itemsByName: [String: CanonicalItem],
        report: inout SeedReport
    ) throws {
        let staples = Set(
            catalog.canonicalItems
                .filter(\.isStaple)
                .compactMap { itemsByName[SeedCatalog.key($0.name)]?.id }
        )
        var offered = Set(defaults.stringArray(forKey: Self.offeredStaplesKey) ?? [])
        guard !offered.isEmpty else { return }

        for entry in try pantry.all() {
            guard offered.contains(entry.id.uuidString) else { continue }
            guard !staples.contains(entry.canonicalItemID) else { continue }
            guard entry.updatedAt == Self.seededAt else { continue }
            pantry.delete(entry)
            offered.remove(entry.id.uuidString)
            report.pantryEntriesWithdrawn += 1
        }
        defaults.set(offered.sorted(), forKey: Self.offeredStaplesKey)
    }

    static let offeredStaplesKey = "mise.seed.offeredStaples"

    /// Where a recipe records which version of the rules gave it its kinds.
    /// A key in `externalIDs`, which is already a free form bag on the model
    /// and already travels between phones.
    static let classifierVersionField = "kindsVersion"

    /// Raised when `DishTypeClassifier`'s rules change in a way that should
    /// revisit recipes that already carry an answer.
    ///
    /// 2: separate supporting signs are counted as distinct stretches of the
    /// method rather than summed across two overlapping lists. One mention of
    /// a rimmed baking sheet no longer makes a sheet pan dinner.
    ///
    /// When hand correction arrives, a corrected recipe needs a marker this
    /// pass respects, or the next raise will overwrite the correction. There
    /// is nothing to lose today because there is no way to correct one yet.
    static let classifierVersion = 2

    /// Perishable aisles are the ones whose contents have to be rebought.
    static func startingStatus(for aisle: Aisle) -> PantryStatus {
        switch aisle {
        case .produce, .meat, .seafood, .deliAndCheese, .dairyAndEggs, .bakery, .frozen:
            return .low
        default:
            return .have
        }
    }
}

/// What a seed run did. Shown in Settings so the phase is verifiable by looking
/// at the app, and asserted on in the tests.
struct SeedReport: Sendable, Equatable {
    /// Grocery items that were already here and have been brought up to date
    /// with the resource file. Non-zero after an update that widened the
    /// table, zero on every launch after that.
    var canonicalItemsUpdated = 0
    /// Pantry rows a previous version seeded and this one has withdrawn,
    /// because the item is no longer a staple and nobody had touched the row.
    var pantryEntriesWithdrawn = 0
    /// Recipes that had no dish types and have been given them. Non-zero on
    /// the launch after the classifier lands or after an import, zero after.
    /// Recipes whose dish types the rules changed, including to none and
    /// including a label replaced rather than added. It was `recipesClassified`
    /// and counted only first answers, which stopped being true when the pass
    /// learned to revisit and to remove.
    var recipeKindsRewritten = 0
    var householdsInserted = 0
    var usersInserted = 0
    var preferencesInserted = 0
    var canonicalItemsInserted = 0
    var recipesInserted = 0
    var ingredientsInserted = 0
    var stepsInserted = 0
    var pantryEntriesInserted = 0

    /// Empty in a healthy build. Anything here means a resource file and the
    /// canonical item table disagree.
    var unresolvedIngredients: [String] = []
    var unresolvedStepReferences: [String] = []

    var insertedAnything: Bool {
        householdsInserted > 0
            || usersInserted > 0
            || preferencesInserted > 0
            || canonicalItemsInserted > 0
            || recipesInserted > 0
            || pantryEntriesInserted > 0
    }

    var isClean: Bool {
        unresolvedIngredients.isEmpty && unresolvedStepReferences.isEmpty
    }
}
