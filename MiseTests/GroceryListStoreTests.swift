import Foundation
import SwiftData
import XCTest
@testable import Mise

/// The file every bug of the week landed in, and the one that had no tests.
///
/// `ListGenerator` is a pure function tested against the real seed library and
/// it was right every time. What was wrong was the wiring around it: what gets
/// handed in, what gets written back, and what the screen is told when a read
/// fails. So these tests go through the store and the real SwiftData store
/// rather than through the generator.
@MainActor
final class GroceryListStoreTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var lists: SwiftDataGroceryListRepository!
    private var plans: SwiftDataMealPlanRepository!
    private var recipes: SwiftDataRecipeRepository!
    private var canonicalItems: SwiftDataCanonicalItemRepository!
    private var pantry: SwiftDataPantryRepository!
    private var households: SwiftDataHouseholdRepository!
    private var store: GroceryListStore!
    private let householdID = StableID.household()

    override func setUp() async throws {
        try await super.setUp()
        container = try MiseSchema.makeContainer(inMemory: true)
        context = ModelContext(container)
        lists = SwiftDataGroceryListRepository(context: context)
        plans = SwiftDataMealPlanRepository(context: context)
        recipes = SwiftDataRecipeRepository(context: context)
        canonicalItems = SwiftDataCanonicalItemRepository(context: context)
        pantry = SwiftDataPantryRepository(context: context)
        households = SwiftDataHouseholdRepository(context: context)

        households.insert(Household(id: householdID, name: "Test"))
        try households.save()

        store = makeStore()
    }

    override func tearDown() async throws {
        store = nil
        lists = nil
        plans = nil
        recipes = nil
        canonicalItems = nil
        pantry = nil
        households = nil
        context = nil
        container = nil
        try await super.tearDown()
    }

    private func makeStore(lists replacement: (any GroceryListRepository)? = nil) -> GroceryListStore {
        // Written out rather than with `??`, which here would have to unwrap an
        // implicitly unwrapped optional and erase it to an existential in one
        // step. It probably compiles. This definitely does.
        var listRepository: any GroceryListRepository = lists
        if let replacement { listRepository = replacement }
        return GroceryListStore(
            lists: listRepository,
            plans: plans,
            recipes: recipes,
            canonicalItems: canonicalItems,
            pantry: pantry,
            households: households
        )
    }

    // MARK: - Building a world

    @discardableResult
    private func canonical(_ name: String, aisle: Aisle = .produce) -> CanonicalItem {
        if let existing = (try? canonicalItems.all())?.first(where: { $0.name == name }) {
            return existing
        }
        let item = CanonicalItem(householdID: householdID, name: name, aisle: aisle)
        canonicalItems.insert(item)
        try? canonicalItems.save()
        return item
    }

    /// A recipe whose ingredients all resolve, so a short list in a test means
    /// the wiring is wrong rather than the matcher.
    @discardableResult
    /// `Mise.Unit` spelled out, as everywhere else in the tests. XCTest brings
    /// in Foundation, which has a `Unit` of its own, so the bare name is
    /// ambiguous and every `.count` and `.lb` below fails to infer its base.
    private func recipe(_ title: String, ingredients: [(String, Double, Mise.Unit)]) -> Recipe {
        let recipe = Recipe(
            householdID: householdID,
            title: title,
            sourceType: .imported,
            baseServings: 4
        )
        for (position, line) in ingredients.enumerated() {
            let item = canonical(line.0)
            let ingredient = Ingredient(
                householdID: householdID,
                position: position,
                name: line.0,
                canonicalItemID: item.id,
                quantity: line.1,
                unit: line.2
            )
            ingredient.recipe = recipe
            recipe.ingredients.append(ingredient)
        }
        recipes.insert(recipe)
        try? recipes.save()
        return recipe
    }

    /// The week is a parameter rather than a default argument because a default
    /// argument expression is always nonisolated in Swift 5 mode, whatever the
    /// isolation of the thing it is attached to, and `PlanStore` is
    /// `@MainActor`. SE-0411 would let it inherit the enclosing isolation and
    /// is Swift 6 only.
    private func plan(_ meals: [(Recipe, Int)], weekStart: Date? = nil) {
        let weekStart = weekStart ?? PlanStore.currentWeekStart
        let plan = MealPlan(
            id: StableID.mealPlan(householdID: householdID, weekStartDate: weekStart),
            householdID: householdID,
            weekStartDate: weekStart
        )
        plans.insert(plan)
        for (position, meal) in meals.enumerated() {
            let entry = PlannedMeal(
                householdID: householdID,
                position: position,
                recipeID: meal.0.id,
                servings: meal.1
            )
            entry.plan = plan
            plans.insertEntry(entry)
            plan.entries.append(entry)
        }
        try? plans.save()
    }

    private var names: [String] {
        store.sections.flatMap(\.items).map(\.displayName).sorted()
    }

    private var tombstones: [Deletion] {
        (try? context.fetch(FetchDescriptor<Deletion>())) ?? []
    }

    private var groceryTombstones: [Deletion] {
        tombstones.filter { $0.kind == .groceryItem }
    }

    // MARK: - The control

    /// Not an assertion about the generator, which has its own tests. This is
    /// here so that "nothing on the list" in the tests below means something.
    func testAPlannedMealPutsItsIngredientsOnTheList() {
        let dinner = recipe("Lemon pasta", ingredients: [
            ("lemon", 2, .count),
            ("spaghetti", 1, .lb)
        ])
        plan([(dinner, 4)])

        store.regenerate()

        XCTAssertNil(store.problem, "\(store.problem ?? "")")
        XCTAssertEqual(names, ["lemon", "spaghetti"])
        XCTAssertTrue(store.hasList)
        XCTAssertEqual(store.remainingCount, 2)
    }

    // MARK: - An empty week is not an instruction to empty the list

    /// The bug, in one test.
    ///
    /// The plan is keyed to the current week, so on the first day of a new week
    /// every household's plan is empty. Regenerating then produced nothing,
    /// every row fell outside what was kept, and each one went out through
    /// `deleteItem`. One tap on a Monday emptied the list.
    func testRegeneratingWithNothingPlannedLeavesTheListAlone() {
        let dinner = recipe("Lemon pasta", ingredients: [
            ("lemon", 2, .count),
            ("spaghetti", 1, .lb)
        ])
        plan([(dinner, 4)])
        store.regenerate()
        XCTAssertEqual(names, ["lemon", "spaghetti"])

        // A new week, which is to say the same plan with the wrong date on it.
        for existing in (try? plans.all()) ?? [] { plans.delete(existing) }
        try? plans.save()

        store.regenerate()

        XCTAssertEqual(names, ["lemon", "spaghetti"],
                       "An empty week emptied the list")
        XCTAssertEqual(store.remainingCount, 2)
        XCTAssertNotNil(store.problem, "It emptied nothing and said nothing")
    }

    /// Worse than losing the rows on this phone, and the reason the guard is a
    /// guard rather than a tidy-up afterwards.
    ///
    /// A tombstone is not an absence, it is a decision. The other phone reads
    /// one as "this was taken off the list" and deletes its own copy, so a tap
    /// here empties a list somebody else is shopping from.
    func testRegeneratingWithNothingPlannedWritesNoTombstones() {
        let dinner = recipe("Lemon pasta", ingredients: [
            ("lemon", 2, .count),
            ("spaghetti", 1, .lb)
        ])
        plan([(dinner, 4)])
        store.regenerate()

        for existing in (try? plans.all()) ?? [] { plans.delete(existing) }
        try? plans.save()
        let before = groceryTombstones.count

        store.regenerate()

        XCTAssertEqual(groceryTombstones.count, before,
                       "The other phone was told to delete its list")
    }

    /// A hand typed item is the one thing on the list that no plan can put
    /// back, so it is the one with the most to lose.
    func testAnEmptyWeekDoesNotTakeHandTypedItemsOff() {
        store.addManual("dish soap")
        XCTAssertEqual(names, ["dish soap"])

        store.regenerate()

        XCTAssertEqual(names, ["dish soap"])
        XCTAssertTrue(groceryTombstones.isEmpty)
    }

    /// What the two buttons ask before they let themselves be tapped.
    func testNothingPlannedIsVisibleBeforeTheTap() {
        XCTAssertFalse(store.hasPlannedMeals)

        let dinner = recipe("Lemon pasta", ingredients: [("lemon", 2, .count)])
        plan([(dinner, 4)])

        XCTAssertTrue(store.hasPlannedMeals)
    }

    /// Last week's plan is not this week's.
    func testAPlanForAnotherWeekDoesNotCount() {
        let dinner = recipe("Lemon pasta", ingredients: [("lemon", 2, .count)])
        let lastWeek = Calendar.current.date(byAdding: .day, value: -7, to: PlanStore.currentWeekStart)!
        plan([(dinner, 4)], weekStart: lastWeek)

        XCTAssertFalse(store.hasPlannedMeals)
    }

    /// An empty plan record is as empty as no plan record, and this is the
    /// ordinary case: opening the Plan tab creates the week before anything is
    /// on it.
    func testAWeekWithAPlanButNoMealsDoesNotCount() {
        plan([])

        XCTAssertFalse(store.hasPlannedMeals)
        store.regenerate()
        XCTAssertNotNil(store.problem)
    }

    // MARK: - A failed read has to look like one

    /// The mechanism behind a week of bugs.
    ///
    /// The catch used to clear the rows and write a correct error string while
    /// leaving the three counters holding whatever the last good load put
    /// there. The view picks its branch from exactly those counters, so a read
    /// failure rendered "Everything is ticked off. All 23 items, bought." and
    /// the error went into a branch that case can never reach. The screen could
    /// not say it had failed, so the only detector left was arithmetic.
    func testAFailedReadClearsEveryCounterAndNotJustTheRows() {
        let dinner = recipe("Lemon pasta", ingredients: [
            ("lemon", 2, .count),
            ("spaghetti", 1, .lb)
        ])
        plan([(dinner, 4)])
        store.regenerate()
        XCTAssertEqual(store.remainingCount, 2)

        let broken = makeStore(lists: FailingGroceryListRepository(real: lists))
        broken.load()

        XCTAssertNotNil(broken.problem)
        XCTAssertFalse(broken.hasList, "A failed read looked like a list")
        XCTAssertEqual(broken.remainingCount, 0)
        XCTAssertEqual(broken.completedCount, 0)
        XCTAssertTrue(broken.sections.isEmpty)
        XCTAssertTrue(broken.mealsWithoutIngredients.isEmpty)
    }

    /// A database that cannot be read must not look like a week with nothing
    /// planned, or the two buttons disable themselves and the only thing left
    /// that could report the failure is disabled too.
    func testAFailedPlanReadDoesNotDisableTheButtons() {
        let broken = GroceryListStore(
            lists: lists,
            plans: FailingMealPlanRepository(),
            recipes: recipes,
            canonicalItems: canonicalItems,
            pantry: pantry,
            households: households
        )

        XCTAssertTrue(broken.hasPlannedMeals)
        broken.regenerate()
        XCTAssertNotNil(broken.problem, "A failed read passed for an empty week")
    }
}

/// Reads fail, writes are passed through. Enough to get the store into its
/// catch without pretending to be a whole store.
@MainActor
private final class FailingGroceryListRepository: GroceryListRepository {
    private let real: any GroceryListRepository

    init(real: any GroceryListRepository) {
        self.real = real
    }

    struct Unreadable: Error {}

    func all() throws -> [GroceryList] { throw Unreadable() }
    func find(id: UUID) throws -> GroceryList? { throw Unreadable() }
    func existingIDs() throws -> Set<UUID> { throw Unreadable() }
    func count() throws -> Int { throw Unreadable() }
    func insert(_ list: GroceryList) { real.insert(list) }
    func delete(_ list: GroceryList) { real.delete(list) }
    func insertItem(_ item: GroceryItem) { real.insertItem(item) }
    func deleteItem(_ item: GroceryItem) { real.deleteItem(item) }
    func save() throws { try real.save() }
}

/// Nothing can be read. Nothing is written either, because the store gives up
/// before it gets that far.
@MainActor
private final class FailingMealPlanRepository: MealPlanRepository {
    struct Unreadable: Error {}

    func all() throws -> [MealPlan] { throw Unreadable() }
    func find(id: UUID) throws -> MealPlan? { throw Unreadable() }
    func existingIDs() throws -> Set<UUID> { throw Unreadable() }
    func count() throws -> Int { throw Unreadable() }
    func insert(_ plan: MealPlan) {}
    func delete(_ plan: MealPlan) {}
    func insertEntry(_ meal: PlannedMeal) {}
    func deleteEntry(_ meal: PlannedMeal) {}
    func save() throws { throw Unreadable() }
}
