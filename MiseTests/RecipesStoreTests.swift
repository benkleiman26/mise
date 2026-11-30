import XCTest
import SwiftData
@testable import Mise

/// Section 5.1. With 427 recipes the library screen is mostly about narrowing
/// them down, so the narrowing is what gets tested.
@MainActor
final class RecipesStoreTests: XCTestCase {
    private var container: ModelContainer!
    private var repository: SwiftDataRecipeRepository!
    private var store: RecipesStore!
    private let householdID = UUID()

    override func setUp() async throws {
        try await super.setUp()
        container = try MiseSchema.makeContainer(inMemory: true)
        repository = SwiftDataRecipeRepository(context: ModelContext(container))
        store = RecipesStore(recipes: repository)
    }

    override func tearDown() async throws {
        store = nil
        repository = nil
        container = nil
        try await super.tearDown()
    }

    @discardableResult
    private func add(
        _ title: String,
        minutes: Int = 30,
        tags: [String] = [],
        favourite: Bool = false,
        cooked: Int = 0,
        ingredients: [String] = []
    ) -> Recipe {
        let recipe = Recipe(
            householdID: householdID,
            title: title,
            sourceType: .imported,
            cookMinutes: minutes,
            baseServings: 4,
            tags: tags,
            isFavorite: favourite,
            timesCooked: cooked
        )
        for (position, name) in ingredients.enumerated() {
            let ingredient = Ingredient(householdID: householdID, position: position, name: name)
            ingredient.recipe = recipe
            recipe.ingredients.append(ingredient)
        }
        repository.insert(recipe)
        try? repository.save()
        return recipe
    }

    // MARK: - Search

    func testEveryWordTypedHasToAppearSomewhere() {
        add("Lemon Garlic Butter Pasta")
        add("Baked Feta Pasta")
        store.load()

        store.query = "lemon past"
        XCTAssertEqual(store.visible.map(\.title), ["Lemon Garlic Butter Pasta"],
                       "the bug from 2026-11-01: no title contains that run of characters")

        store.query = "pasta lemon"
        XCTAssertEqual(store.visible.count, 1, "order does not matter")
    }

    func testSearchReachesTheIngredients() {
        add("Mystery Dinner", ingredients: ["skinless chicken thighs", "rice"])
        store.load()

        store.query = "chicken"
        XCTAssertEqual(store.visible.count, 1, "what can I make with chicken is a real question")
    }

    // MARK: - Facets

    func testTheTimeFilterLeavesOutRecipesWithNoTimeRecorded() {
        add("Quick", minutes: 15)
        add("Slow", minutes: 90)
        add("Unknown", minutes: 0)
        store.load()

        store.timeLimit = .twenty
        XCTAssertEqual(store.visible.map(\.title), ["Quick"],
                       "159 of the owner's recipes have no time; claiming them would make the filter a lie")
    }

    func testTwoCollectionsNarrowRatherThanWiden() {
        add("Both", tags: ["Weeknights", "Pasta"])
        add("One", tags: ["Weeknights"])
        add("Other", tags: ["Pasta"])
        store.load()

        store.selectedTags = ["Weeknights"]
        XCTAssertEqual(store.visible.count, 2)

        store.selectedTags = ["Weeknights", "Pasta"]
        XCTAssertEqual(store.visible.map(\.title), ["Both"], "a second tap means narrow")
    }

    func testFavouritesAndATagStack() {
        add("Loved and tagged", tags: ["Weeknights"], favourite: true)
        add("Loved only", favourite: true)
        add("Tagged only", tags: ["Weeknights"])
        store.load()

        store.onlyFavourites = true
        store.selectedTags = ["Weeknights"]
        XCTAssertEqual(store.visible.map(\.title), ["Loved and tagged"])
    }

    func testFiltersAndSearchApplyTogether() {
        add("Lemon Pasta", tags: ["Weeknights"])
        add("Lemon Cake", tags: ["Baking"])
        store.load()

        store.query = "lemon"
        store.selectedTags = ["Weeknights"]
        XCTAssertEqual(store.visible.map(\.title), ["Lemon Pasta"])
    }

    func testClearingPutsEverythingBack() {
        add("A", tags: ["x"], favourite: true)
        add("B")
        store.load()

        store.selectedTags = ["x"]
        store.onlyFavourites = true
        store.timeLimit = .twenty
        XCTAssertTrue(store.hasFilters)

        store.clearFilters()
        XCTAssertFalse(store.hasFilters)
        XCTAssertEqual(store.visible.count, 2)
    }

    // MARK: - Collections

    func testCollectionsAreCountedAndMostUsedFirst() {
        add("A", tags: ["Weeknights", "Pasta"])
        add("B", tags: ["Weeknights"])
        add("C", tags: ["Weeknights"])
        store.load()

        // Lowercase, because the list of collections is folded now.
        // DECISIONS.md: "Tags are flat and lowercase per section 5.1".
        XCTAssertEqual(store.tags.first?.name, "weeknights")
        XCTAssertEqual(store.tags.first?.count, 3)
        XCTAssertEqual(store.tags.count, 2)
    }

    func testATagRepeatedOnOneRecipeIsCountedOnce() {
        add("A", tags: ["Pasta", "Pasta"])
        store.load()

        XCTAssertEqual(store.tags.first?.count, 1)
    }

    // MARK: - Sorting

    func testQuickestPutsUnknownTimesLastRatherThanFirst() {
        add("Unknown", minutes: 0)
        add("Slow", minutes: 90)
        add("Quick", minutes: 10)
        store.load()

        store.sort = .quickest
        XCTAssertEqual(store.visible.map(\.title), ["Quick", "Slow", "Unknown"],
                       "zero minutes means not recorded, not instant")
    }

    // MARK: - Standbys first

    /// Five of the twenty standbys are Sunday prep rather than dinners, and
    /// alphabetically they come first: A Pot of Grains, A Pot of White Beans,
    /// A Sheet Pan of Roasted Vegetables. The tier decides the order so that
    /// the top of the app at 6pm is food rather than a pot of beans.
    func testTheStandbyBlockIsOrderedByTierNotTitle() {
        add("A Pot of Grains", tags: ["standby", "prep"])
        add("Zucchini Abendbrot", tags: ["standby", "assemble"])
        add("Middle Pantry Pasta", tags: ["standby", "pantry"])
        store.load()

        let block = store.sections.first
        XCTAssertEqual(block?.title, "Standbys")
        XCTAssertEqual(
            block?.recipes.map(\.title),
            ["Zucchini Abendbrot", "Middle Pantry Pasta", "A Pot of Grains"],
            "assemble, then pantry, then prep, whatever the titles say"
        )
    }

    func testEverythingElseFollowsTheStandbys() {
        add("Standby One", tags: ["standby", "assemble"])
        add("Ordinary Recipe")
        store.load()

        XCTAssertEqual(store.sections.map(\.title), ["Standbys", "Everything else"])
        XCTAssertEqual(store.sections.last?.recipes.map(\.title), ["Ordinary Recipe"])
    }

    /// The new code runs in one state. Search or filter and the screen is
    /// exactly what it was.
    func testSearchingCollapsesToOneUnnamedSection() {
        add("Standby One", tags: ["standby", "assemble"])
        add("Ordinary Recipe")
        store.load()

        store.query = "recipe"
        XCTAssertEqual(store.sections.count, 1)
        XCTAssertNil(store.sections.first?.title)
        XCTAssertEqual(store.sections.first?.recipes.map(\.title), ["Ordinary Recipe"])
    }

    func testALibraryWithNoStandbysGetsNoHeadings() {
        add("Alpha")
        add("Beta")
        store.load()

        XCTAssertEqual(store.sections.count, 1)
        XCTAssertNil(store.sections.first?.title)
    }

    func testTaggingAStandbyMovesItToTheTop() throws {
        let recipe = add("Late Addition")
        add("Already There", tags: ["standby", "pantry"])
        store.load()
        XCTAssertEqual(store.sections.first?.recipes.map(\.title), ["Already There"])

        store.toggleStandby(recipe)
        XCTAssertTrue(try XCTUnwrap(repository.find(id: recipe.id)).tags.contains("standby"))
        XCTAssertEqual(
            store.sections.first?.recipes.map(\.title).sorted(),
            ["Already There", "Late Addition"]
        )

        store.toggleStandby(recipe)
        XCTAssertFalse(try XCTUnwrap(repository.find(id: recipe.id)).tags.contains("standby"))
    }

    // MARK: - Favouriting

    func testFavouritingSticks() throws {
        let recipe = add("A")
        store.load()

        store.toggleFavourite(recipe)
        XCTAssertTrue(try XCTUnwrap(repository.find(id: recipe.id)).isFavorite)

        store.toggleFavourite(recipe)
        XCTAssertFalse(try XCTUnwrap(repository.find(id: recipe.id)).isFavorite)
    }

    // MARK: - Correcting what a recipe makes

    /// Mealime leaves the serving count empty on a recipe you typed in, and
    /// 159 of the owner's 213 arrived that way and were given four. Everything
    /// downstream scales off that number, so a wrong one scales the error.
    func testCorrectingTheServingCountLeavesTheAmountsAlone() throws {
        let recipe = add("Soup for two, labelled four")
        let ingredient = Ingredient(householdID: householdID, position: 0, name: "stock", quantity: 2, unit: .cup)
        ingredient.recipe = recipe
        recipe.ingredients.append(ingredient)
        try repository.save()

        let detail = RecipeDetailStore(recipes: repository)
        detail.setBaseServings(2, on: recipe)

        let saved = try XCTUnwrap(repository.find(id: recipe.id))
        XCTAssertEqual(saved.baseServings, 2)
        XCTAssertEqual(saved.orderedIngredients.first?.quantity, 2,
                       "the recipe still says two cups; only what that feeds has changed")
    }

    func testANonsenseServingCountIsRefused() throws {
        let recipe = add("A")
        let detail = RecipeDetailStore(recipes: repository)

        detail.setBaseServings(0, on: recipe)
        XCTAssertEqual(try XCTUnwrap(repository.find(id: recipe.id)).baseServings, 4,
                       "dividing by zero servings would take the grocery list with it")

        detail.setBaseServings(-3, on: recipe)
        XCTAssertEqual(try XCTUnwrap(repository.find(id: recipe.id)).baseServings, 4)
    }

    /// The whole point of correcting it: the plan scales from this number, and
    /// the grocery list scales from the plan.
    func testCorrectingTheBaseChangesWhatTheListAsksFor() throws {
        let recipe = add("Stew")
        let ingredient = Ingredient(householdID: householdID, position: 0, name: "beef", quantity: 2, unit: .lb)
        ingredient.recipe = recipe
        recipe.ingredients.append(ingredient)
        try repository.save()

        func poundsFor(_ servings: Int) -> Double {
            let input = RecipeInput(
                id: recipe.id,
                title: recipe.title,
                baseServings: recipe.baseServings,
                ingredients: [IngredientInput(name: "beef", quantity: 2, unit: Mise.Unit.lb)]
            )
            let generated = ListGenerator(matcher: CanonicalMatcher(items: []))
                .generate(plan: [PlannedMealInput(recipe: input, servings: servings)])
            return generated.items.first?.quantities.first?.quantity ?? 0
        }

        // Labelled four, cooking for four: as written.
        XCTAssertEqual(poundsFor(4), 2, accuracy: 0.001)

        // It actually only feeds two, so cooking for four needs double.
        RecipeDetailStore(recipes: repository).setBaseServings(2, on: recipe)
        XCTAssertEqual(poundsFor(4), 4, accuracy: 0.001)
    }

    // MARK: - The collections list, culled

    /// DECISIONS.md ruled on this and the import path never honoured it:
    /// "Some folder names describe a status rather than a topic: Cooked
    /// Recipes, Recipe Box, Saved. Those become the `cooked` flag or nothing
    /// at all, never a tag." The live library carries "Saved Recipes" on 168
    /// recipes, "Main Course" on 145, "Dinner" on 139 and "Recipes" on 43, so
    /// the four commonest answers to how this household thinks about its
    /// recipes were no answer at all.
    func testAFolderThatSaysWhereItWasFiledIsNotACollection() {
        add("A", tags: ["Saved Recipes", "Main Course", "Dinner", "Pastas"])
        add("B", tags: ["Recipes", "Side Dish", "Pastas"])
        store.load()

        XCTAssertEqual(store.tags.map(\.name), ["pastas"],
                       "the junk outnumbered the one real collection")
    }

    /// The other half of the same decision: "Filler words are dropped too, so
    /// 'Easy Kid-Friendly Recipes' becomes 'kid friendly'". The library holds
    /// both spellings, on 76 recipes and on 70, as two rows for one thing.
    func testTwoSpellingsOfOneCollectionAreOneRow() {
        add("A", tags: ["Kid-Friendly"])
        add("B", tags: ["Easy Kid-Friendly Recipes"])
        add("C", tags: ["kid friendly"])
        store.load()

        XCTAssertEqual(store.tags.map(\.name), ["kid friendly"])
        XCTAssertEqual(store.tags.first?.count, 3)
    }

    /// "recipe" is a filler word, so stripping filler first turned
    /// "Recipe Box" into "box" and it sailed past a deny-list that names it.
    /// Recipe Box is one of exactly three names DECISIONS.md spells out.
    func testAFolderNameIsCheckedBeforeFillerIsStripped() {
        add("A", tags: ["Recipe Box", "Pastas"])
        store.load()

        XCTAssertEqual(store.tags.map(\.name), ["pastas"])
    }

    /// Filler around a real name still goes, which is the other half of the
    /// same decision.
    func testFillerAroundARealNameIsDropped() {
        XCTAssertEqual(RecipesStore.collection(from: "Best Pasta Recipes"), "pasta")
        XCTAssertNil(RecipesStore.collection(from: "!!!"))
        XCTAssertNil(RecipesStore.collection(from: "Recipes"))
    }

    /// And a recipe wearing both spellings is one recipe, not two.
    func testARecipeWearingBothSpellingsIsCountedOnce() {
        add("A", tags: ["Kid-Friendly", "Easy Kid-Friendly Recipes"])
        store.load()

        XCTAssertEqual(store.tags.first?.count, 1)
    }

    /// The filter has to agree with the list it is built from, or tapping a
    /// row empties the screen.
    func testPickingACollectionFindsEverySpellingOfIt() {
        add("A", tags: ["Kid-Friendly"])
        add("B", tags: ["Easy Kid-Friendly Recipes"])
        add("C", tags: ["Pastas"])
        store.load()

        store.selectedTags = ["kid friendly"]
        XCTAssertEqual(store.visible.map(\.title).sorted(), ["A", "B"])
    }

    /// The shelves read `tags` directly and must not be folded away. The four
    /// tier tags and the standby tag are the whole 6pm screen.
    func testTheStandbyTagsAreUntouchedByTheCull() {
        add("A", tags: ["standby", "assemble"])
        store.load()

        XCTAssertTrue(RecipesStore.isStandby(store.items[0]))
        XCTAssertEqual(RecipesStore.tier(of: store.items[0]), "assemble")
    }
}
