import Foundation
import SwiftData
import XCTest
@testable import Mise

/// Seeding runs on every launch, so "it does nothing the second time" is the
/// property that matters most here.
@MainActor
final class SeedInstallerTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var catalog: SeedCatalog!

    private var households: SwiftDataHouseholdRepository!
    private var users: SwiftDataUserRepository!
    private var canonicalItems: SwiftDataCanonicalItemRepository!
    private var recipes: SwiftDataRecipeRepository!
    private var pantry: SwiftDataPantryRepository!

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = try MiseSchema.makeContainer(inMemory: true)
        context = ModelContext(container)
        catalog = try SeedCatalog.load()

        households = SwiftDataHouseholdRepository(context: context)
        users = SwiftDataUserRepository(context: context)
        canonicalItems = SwiftDataCanonicalItemRepository(context: context)
        recipes = SwiftDataRecipeRepository(context: context)
        pantry = SwiftDataPantryRepository(context: context)
    }

    override func tearDown() {
        households = nil
        users = nil
        canonicalItems = nil
        recipes = nil
        pantry = nil
        context = nil
        container = nil
        catalog = nil
        super.tearDown()
    }

    /// Its own, so one test never finds another's answers already recorded.
    private func freshDefaults() -> UserDefaults {
        let name = "mise.tests.\(UUID().uuidString)"
        UserDefaults.standard.removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name) ?? .standard
    }

    private func makeInstaller(defaults: UserDefaults? = nil) -> SeedInstaller {
        SeedInstaller(
            households: households,
            users: users,
            canonicalItems: canonicalItems,
            recipes: recipes,
            pantry: pantry,
            defaults: defaults ?? freshDefaults()
        )
    }

    func testFirstRunSeedsOneHouseholdAndTheWholeLibrary() throws {
        let report = try makeInstaller().install(catalog)

        XCTAssertEqual(report.householdsInserted, 1)
        XCTAssertEqual(report.usersInserted, 1)
        XCTAssertEqual(report.canonicalItemsInserted, catalog.canonicalItems.count)
        XCTAssertEqual(report.recipesInserted, catalog.recipes.count)
        XCTAssertEqual(report.pantryEntriesInserted, catalog.canonicalItems.filter(\.isStaple).count)
        XCTAssertTrue(report.isClean, "Unresolved: \(report.unresolvedIngredients) \(report.unresolvedStepReferences)")

        // Tied to the catalog rather than to today's numbers. The invariant is
        // that everything in the file reached the store, which stays true when
        // the library grows; a literal count only says what it was on the day.
        XCTAssertEqual(try households.count(), 1)
        XCTAssertEqual(try canonicalItems.count(), catalog.canonicalItems.count)
        XCTAssertEqual(try recipes.count(), catalog.recipes.count)
        XCTAssertEqual(try pantry.count(), catalog.canonicalItems.filter(\.isStaple).count)
    }

    /// The whole point of deriving ids from stable keys.
    func testSecondRunChangesNothing() throws {
        let first = try makeInstaller().install(catalog)
        XCTAssertTrue(first.insertedAnything)

        let counts = (
            households: try households.count(),
            users: try users.count(),
            items: try canonicalItems.count(),
            recipes: try recipes.count(),
            pantry: try pantry.count()
        )

        let second = try makeInstaller().install(catalog)

        XCTAssertFalse(second.insertedAnything)
        XCTAssertEqual(second, SeedReport())
        XCTAssertEqual(try households.count(), counts.households)
        XCTAssertEqual(try users.count(), counts.users)
        XCTAssertEqual(try canonicalItems.count(), counts.items)
        XCTAssertEqual(try recipes.count(), counts.recipes)
        XCTAssertEqual(try pantry.count(), counts.pantry)
    }

    /// A third run, to catch anything that is idempotent only once.
    func testAThirdRunAlsoChangesNothing() throws {
        let installer = makeInstaller()
        try installer.install(catalog)
        try installer.install(catalog)
        let third = try installer.install(catalog)
        XCTAssertFalse(third.insertedAnything)
        XCTAssertEqual(try recipes.count(), catalog.recipes.count)
        XCTAssertEqual(try canonicalItems.count(), catalog.canonicalItems.count)
    }

    /// Section 5.1 again, this time on what actually reached the store rather
    /// than on what was in the file.
    func testEverySeededIngredientResolvedToACanonicalItem() throws {
        try makeInstaller().install(catalog)

        let knownIDs = try Set(canonicalItems.all().map(\.id))
        var checked = 0

        for recipe in try recipes.all() {
            XCTAssertFalse(recipe.ingredients.isEmpty, "\(recipe.title) has no ingredients")
            for ingredient in recipe.orderedIngredients {
                guard let canonicalItemID = ingredient.canonicalItemID else {
                    XCTFail("\(recipe.title): \"\(ingredient.name)\" did not resolve to a canonical item")
                    continue
                }
                XCTAssertTrue(
                    knownIDs.contains(canonicalItemID),
                    "\(recipe.title): \"\(ingredient.name)\" points at an item that is not in the table"
                )
                checked += 1
            }
        }

        let expected = catalog.recipes.reduce(0) { $0 + $1.ingredients.count }
        XCTAssertEqual(checked, expected, "every ingredient line in the catalog should have reached the store")
    }

    /// Cook mode reads these, so a ref that points at nothing is a blank line on
    /// the step. Section 5.5.
    func testEveryStepReferencePointsAtAnIngredientOfTheSameRecipe() throws {
        try makeInstaller().install(catalog)

        var referencesChecked = 0
        for recipe in try recipes.all() {
            let own = Set(recipe.ingredients.map(\.id))
            for step in recipe.orderedSteps {
                for reference in step.ingredientRefs {
                    XCTAssertTrue(own.contains(reference), "\(recipe.title) step \(step.position + 1) points outside itself")
                    referencesChecked += 1
                }
            }
        }
        XCTAssertGreaterThan(referencesChecked, 0)
    }

    func testIngredientsAndStepsKeepTheirWrittenOrder() throws {
        try makeInstaller().install(catalog)

        let seed = try XCTUnwrap(catalog.recipes.first { $0.id == "seed-sheet-pan-salmon" })
        let recipe = try XCTUnwrap(recipes.find(id: StableID.recipe(seedID: seed.id)))

        XCTAssertEqual(recipe.orderedIngredients.map(\.name), seed.ingredients.map(\.name))
        XCTAssertEqual(recipe.orderedSteps.map(\.text), seed.steps.map(\.text))
        XCTAssertEqual(recipe.orderedIngredients.map(\.position), Array(0..<seed.ingredients.count))
    }

    /// Section 1a: this is what keeps salt and olive oil off every list, and
    /// what keeps eggs on it.
    func testStaplesArePreSeededByHowPerishableTheyAre() throws {
        try makeInstaller().install(catalog)

        let itemsByID = try Dictionary(uniqueKeysWithValues: canonicalItems.all().map { ($0.id, $0) })
        let entries = try pantry.all()

        // Tied to the table rather than to a number that was true once. The
        // table grew from 297 items to 389 on 2026-11-02 when the owner's real
        // library turned up 344 names it did not know.
        XCTAssertEqual(entries.count, catalog.canonicalItems.filter(\.isStaple).count)

        for entry in entries {
            let item = try XCTUnwrap(itemsByID[entry.canonicalItemID])
            XCTAssertEqual(
                entry.status,
                SeedInstaller.startingStatus(for: item.aisle),
                "\(item.name) in \(item.aisle.rawValue) started as \(entry.status.rawValue)"
            )
        }

        // The point of the rule: a shelf stable staple is hidden and a
        // perishable one is not.
        let byName = try Dictionary(uniqueKeysWithValues: canonicalItems.all().map { ($0.name, $0) })
        let statusByItemID = Dictionary(uniqueKeysWithValues: entries.map { ($0.canonicalItemID, $0.status) })

        for name in ["kosher salt", "olive oil", "soy sauce"] {
            let item = try XCTUnwrap(byName[name], "\(name) is not in the table")
            XCTAssertEqual(statusByItemID[item.id], .have, "\(name) should be hidden from the list")
        }
        for name in ["eggs", "milk", "butter", "yellow onion", "garlic"] {
            let item = try XCTUnwrap(byName[name], "\(name) is not in the table")
            XCTAssertEqual(statusByItemID[item.id], .low, "\(name) should still reach the list")
        }

        for entry in entries {
            let item = try XCTUnwrap(itemsByID[entry.canonicalItemID])
            XCTAssertTrue(item.isStaple, "\(item.name) is in the pantry but is not a staple")
        }

        let staples = try Set(canonicalItems.all().filter(\.isStaple).map(\.id))
        XCTAssertEqual(Set(entries.map(\.canonicalItemID)), staples)
    }

    /// Section 4 names the first household's settings exactly.
    func testTheFirstHouseholdHasThePreferencesTheSpecAsksFor() throws {
        try makeInstaller().install(catalog)

        let household = try XCTUnwrap(households.all().first)
        XCTAssertEqual(household.id, StableID.household())
        XCTAssertEqual(household.householdID, household.id)
        XCTAssertEqual(household.memberUserIDs.count, 1)

        let preferences = try XCTUnwrap(household.preferences)
        XCTAssertEqual(preferences.menuType, .pescetarian)
        XCTAssertEqual(preferences.restrictions, [])
        XCTAssertEqual(preferences.dislikedIngredients, ["olives"])
        XCTAssertEqual(preferences.defaultServings, 4)
        XCTAssertEqual(preferences.units, .us)
        XCTAssertEqual(preferences.aisleOrder, catalog.aisleOrder)
    }

    /// Phase 5 keys row level security on this, so nothing may be seeded without
    /// it. Section 2.
    func testEverySeededRecordBelongsToTheHousehold() throws {
        try makeInstaller().install(catalog)

        let householdID = StableID.household()
        XCTAssertTrue(try canonicalItems.all().allSatisfy { $0.householdID == householdID })
        XCTAssertTrue(try pantry.all().allSatisfy { $0.householdID == householdID })
        XCTAssertTrue(try users.all().allSatisfy { $0.householdID == householdID })

        for recipe in try recipes.all() {
            XCTAssertEqual(recipe.householdID, householdID)
            XCTAssertTrue(recipe.ingredients.allSatisfy { $0.householdID == householdID })
            XCTAssertTrue(recipe.steps.allSatisfy { $0.householdID == householdID })
        }
    }

    /// Two devices that seed before they ever sync must not produce two copies.
    func testASecondStoreSeedsTheSameIdentifiers() throws {
        try makeInstaller().install(catalog)
        let firstIDs = try Set(recipes.all().map(\.id))

        let otherContainer = try MiseSchema.makeContainer(inMemory: true)
        let otherContext = ModelContext(otherContainer)
        let other = SeedInstaller(
            households: SwiftDataHouseholdRepository(context: otherContext),
            users: SwiftDataUserRepository(context: otherContext),
            canonicalItems: SwiftDataCanonicalItemRepository(context: otherContext),
            recipes: SwiftDataRecipeRepository(context: otherContext),
            pantry: SwiftDataPantryRepository(context: otherContext),
            defaults: freshDefaults()
        )
        try other.install(catalog)

        let secondIDs = try Set(SwiftDataRecipeRepository(context: otherContext).all().map(\.id))
        XCTAssertEqual(firstIDs, secondIDs)
    }

    /// The bug that cost three rounds of alias work: an item that already
    /// exists was skipped outright, so every alias added to the table after
    /// first launch was written to the resource file and never to the store.
    /// The matcher reads the store.
    func testAnExistingItemIsBroughtUpToDateRatherThanSkipped() throws {
        try makeInstaller().install(catalog)

        // An item that has something to be behind on, rather than whichever
        // one happens to be first. The catalog's first entry is "bagels",
        // which has no aliases and is not a staple, so blanking those fields
        // changed nothing, nothing was counted as refreshed, and the test
        // passed by asserting that empty equals empty. It went quiet the day
        // the catalog was reordered and stayed quiet.
        let seed = try XCTUnwrap(catalog.canonicalItems.first { !$0.aliases.isEmpty })
        let id = StableID.canonicalItem(name: seed.name)
        let item = try XCTUnwrap(canonicalItems.find(id: id))
        XCTAssertFalse(seed.aliases.isEmpty, "the fixture has to have something to restore")

        // Something the user's store is now behind on.
        item.aliases = []
        item.isStaple = false
        try canonicalItems.save()

        let second = try makeInstaller().install(catalog)

        let refreshed = try XCTUnwrap(canonicalItems.find(id: id))
        XCTAssertEqual(refreshed.aliases, seed.aliases)
        XCTAssertEqual(refreshed.isStaple, seed.isStaple)
        XCTAssertGreaterThan(second.canonicalItemsUpdated, 0)
        XCTAssertEqual(second.canonicalItemsInserted, 0, "nothing new was added, only refreshed")
    }

    /// Refreshing must stay quiet when there is nothing to refresh, or every
    /// launch writes to the store for no reason.
    func testASecondInstallWithNothingChangedUpdatesNothing() throws {
        try makeInstaller().install(catalog)
        let second = try makeInstaller().install(catalog)

        XCTAssertEqual(second.canonicalItemsInserted, 0)
        XCTAssertEqual(second.canonicalItemsUpdated, 0)
    }

    /// Seeding owns `aliases` and must never own `learnedAliases`. If it did,
    /// every refresh of the resource file would throw away what the cook
    /// taught the app, which is section 5.3 rule 2's whole point.
    func testRefreshingAnItemLeavesWhatTheUserTaughtAlone() throws {
        try makeInstaller().install(catalog)

        let name = try XCTUnwrap(catalog.canonicalItems.first?.name)
        let id = StableID.canonicalItem(name: name)
        let item = try XCTUnwrap(canonicalItems.find(id: id))

        item.learnedAliases = ["whatever he calls it"]
        item.aliases = []
        try canonicalItems.save()

        _ = try makeInstaller().install(catalog)

        let refreshed = try XCTUnwrap(canonicalItems.find(id: id))
        XCTAssertEqual(refreshed.aliases, catalog.canonicalItems[0].aliases, "the shipped spellings come back")
        XCTAssertEqual(refreshed.learnedAliases, ["whatever he calls it"], "what he taught stays")
    }

    // MARK: - What seeding claims, and what it stops claiming

    /// Sync settles a conflict by taking the newer `updatedAt`. A record
    /// stamped with the moment it was seeded asserts somebody edited it just
    /// then, and a phone joining an established household seeds minutes before
    /// its first sync.
    func testSeededRecordsMakeTheWeakestClaimTheyCan() throws {
        try makeInstaller().install(catalog)

        let item = try XCTUnwrap(canonicalItems.all().first)
        XCTAssertEqual(item.updatedAt, SeedInstaller.seededAt)

        let entry = try XCTUnwrap(pantry.all().first)
        XCTAssertEqual(entry.updatedAt, SeedInstaller.seededAt,
                       "otherwise the joining phone overwrites the pantry with its own defaults")
    }

    /// The old test was whether the entry is here, and an untracked item is
    /// precisely one that is not, so seeding put it back on every launch and
    /// the user could never win.
    func testAStapleTakenOutOfThePantryStaysOut() throws {
        let shared = freshDefaults()
        func installer() -> SeedInstaller {
            SeedInstaller(
                households: households, users: users, canonicalItems: canonicalItems,
                recipes: recipes, pantry: pantry, defaults: shared
            )
        }

        try installer().install(catalog)
        let entry = try XCTUnwrap(pantry.all().first)
        pantry.delete(entry)
        try pantry.save()
        let remaining = try pantry.count()

        try installer().install(catalog)

        XCTAssertEqual(try pantry.count(), remaining,
                       "putting it back every launch is the app arguing with the user")
    }

    /// Seeding only ever has an opinion about what is in the catalog, so an
    /// item somebody added by hand is left alone however it is marked.
    func testSeedingHasNoOpinionAboutAnItemAddedByHand() throws {
        let shared = freshDefaults()
        func installer() -> SeedInstaller {
            SeedInstaller(
                households: households, users: users, canonicalItems: canonicalItems,
                recipes: recipes, pantry: pantry, defaults: shared
            )
        }

        try installer().install(catalog)
        let before = try pantry.count()

        // Nothing recorded for this one, so it is new to this device.
        let newcomer = CanonicalItem(
            id: StableID.canonicalItem(name: "gochujang"),
            householdID: StableID.household(),
            name: "gochujang",
            aisle: .international,
            isStaple: true
        )
        canonicalItems.insert(newcomer)
        try canonicalItems.save()

        try installer().install(catalog)

        XCTAssertEqual(try pantry.count(), before,
                       "it is not in the catalog, so seeding has no opinion about it")
    }

    // MARK: - Rules that change after the answers were given

    /// An ordinary launch leaves a settled answer alone, which is the whole
    /// reason 427 recipes were not reclassified when the classifier arrived.
    func testAnOrdinaryLaunchDoesNotRevisitAnAnswer() throws {
        try makeInstaller().install(catalog)

        let recipe = try XCTUnwrap(try recipes.all().first { !$0.dishTypes.isEmpty })
        recipe.dishTypes = ["somethingNobodyComputes"]
        try recipes.save()

        try makeInstaller().install(catalog)

        XCTAssertEqual(recipe.dishTypes, ["somethingNobodyComputes"],
                       "a settled answer was read again for no reason")
    }

    /// And a recipe whose answer predates these rules is read again. Without
    /// this the sheet pan fix would have reached only recipes imported after
    /// it shipped, and the 59 already filed wrongly would have stayed wrong.
    func testAnAnswerFromOlderRulesIsReadAgain() throws {
        try makeInstaller().install(catalog)

        let recipe = try XCTUnwrap(try recipes.all().first { !$0.dishTypes.isEmpty })
        let right = recipe.dishTypes
        recipe.dishTypes = ["somethingNobodyComputes"]
        recipe.externalIDs[SeedInstaller.classifierVersionField] = "1"
        try recipes.save()

        let after = try makeInstaller().install(catalog)

        XCTAssertEqual(recipe.dishTypes, right, "the stale answer survived the pass")
        XCTAssertGreaterThan(after.recipeKindsRewritten, 0)
    }

    /// The marker is on the recipe, not on the device, so a recipe that
    /// arrives after the pass has already run is still read once. A device
    /// key would have been a one way door: a phone that seeds before its
    /// first sync sees 65 recipes, records that it is done, and never looks
    /// at the 292 that land a minute later.
    func testARecipeThatArrivesLaterIsStillRead() throws {
        try makeInstaller().install(catalog)

        let late = Recipe(
            householdID: try XCTUnwrap(try households.all().first).id,
            title: "Lemon Garlic Butter Pasta",
            sourceType: .imported,
            baseServings: 4
        )
        recipes.insert(late)
        try recipes.save()

        try makeInstaller().install(catalog)

        XCTAssertEqual(late.dishTypes, ["pasta"], "a recipe that arrived after the pass was never read")
    }

    /// The pass has to be able to take a label away, not only add one. A
    /// recipe the rules no longer stand behind is exactly what is being
    /// fixed, so leaving its label would be keeping the bug and paying for
    /// the pass.
    func testThePassCanTakeAKindAway() throws {
        try makeInstaller().install(catalog)

        let recipe = Recipe(
            householdID: try XCTUnwrap(try households.all().first).id,
            title: "Zzz",
            sourceType: .manual,
            baseServings: 2
        )
        recipe.dishTypes = ["pasta"]
        recipes.insert(recipe)
        try recipes.save()
        XCTAssertTrue(DishTypeClassifier.classify(recipe).isEmpty,
                      "this test needs a recipe the rules say nothing about")

        try makeInstaller().install(catalog)

        XCTAssertTrue(recipe.dishTypes.isEmpty, "a label the rules do not stand behind survived")
    }

    /// The rules changing is not somebody editing a recipe, and saying it is
    /// costs more than bandwidth. SyncMapper keeps a recipe whose `updatedAt`
    /// is newer than a deletion, so a machine made relabel that claimed an
    /// edit would resurrect recipes the other phone had deleted.
    func testRelabellingDoesNotClaimAnEdit() throws {
        try makeInstaller().install(catalog)

        let recipe = try XCTUnwrap(try recipes.all().first { !$0.dishTypes.isEmpty })
        recipe.dishTypes = ["somethingNobodyComputes"]
        recipe.externalIDs[SeedInstaller.classifierVersionField] = "1"
        try recipes.save()
        let before = recipe.updatedAt

        try makeInstaller().install(catalog)

        XCTAssertNotEqual(recipe.dishTypes, ["somethingNobodyComputes"], "the pass did not run")
        XCTAssertEqual(recipe.updatedAt, before,
                       "the pass claimed an edit, which outranks the other phone's tombstone")
    }
}
