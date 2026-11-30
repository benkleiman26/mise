import XCTest
@testable import Mise

/// What kind of dish a recipe is. Asked for on 2026-11-02: the imported tags
/// are the owner's own NYT folders and Mealime collections, and "what are we
/// in the mood for" is a different question.
final class DishTypeClassifierTests: XCTestCase {

    private func kinds(_ title: String, ingredients: [String] = [], steps: [String] = []) -> [DishType] {
        DishTypeClassifier.classify(title: title, ingredients: ingredients, steps: steps)
    }

    // MARK: - The title decides

    func testTheObviousOnes() {
        XCTAssertEqual(kinds("Lemon Garlic Butter Pasta"), [.pasta])
        XCTAssertEqual(kinds("Sheet Pan Salmon and Green Beans"), [.sheetPan])
        XCTAssertEqual(kinds("Chicken Noodle Soup"), [.noodles, .soup])
        XCTAssertEqual(kinds("Burrito Bowls"), [.bowl])
        XCTAssertEqual(kinds("Black Bean Quesadillas"), [.taco])
        XCTAssertEqual(kinds("Shakshuka"), [.eggs])
    }

    func testPunctuationAndHyphensDoNotMatter() {
        XCTAssertEqual(kinds("Sheet-Pan Chicken"), [.sheetPan])
        XCTAssertEqual(kinds("One-Pan Orzo"), kinds("One Pan Orzo"))
    }

    func testAWordInsideAnotherWordIsNotAMatch() {
        XCTAssertFalse(kinds("Pastrami Sandwich").contains(.pasta), "pastrami is not pasta")
        XCTAssertFalse(kinds("Eggplant Parmesan").contains(.eggs), "eggplant is not eggs")
    }

    // MARK: - The method counts for less

    func testASuggestionInTheMethodDoesNotDecideTheDish() {
        let result = kinds(
            "Garlic Butter Chicken Thighs",
            steps: ["Serve with pasta if you like."]
        )
        XCTAssertFalse(result.contains(.pasta), "one mention away from the title is a serving suggestion")
    }

    /// The bug that put 59 sheet pan dinners in a library of 357, ahead of
    /// pasta.
    ///
    /// `bodyHits` was the count of matching title words plus the count of
    /// matching supporting phrases, and the two lists overlap: "sheet pan" is
    /// in both. Supporting phrases are also matched as bare substrings, so
    /// "a rimmed baking sheet" matched "rimmed baking sheet" and "baking
    /// sheet" and scored two on its own. One ordinary tray, named once, and
    /// the recipe became a sheet pan dinner.
    func testOneTrayNamedOnceIsNotASheetPanDinner() {
        let result = kinds(
            "Garlic Butter Chicken Thighs",
            steps: ["Roast on a rimmed baking sheet until golden, about 25 minutes."]
        )
        XCTAssertFalse(result.contains(.sheetPan),
                       "one mention of a tray is a tray, not the dish")
    }

    /// The same shape through the other list, so the fix is not just about
    /// one pair of phrases.
    func testAPhraseInBothListsCountsOnce() {
        let result = kinds(
            "Garlic Butter Chicken Thighs",
            steps: ["Transfer everything to a sheet pan."]
        )
        XCTAssertFalse(result.contains(.sheetPan),
                       "\"sheet pan\" is in both the title list and the supporting list, and is one sign")
    }

    /// Two keywords standing next to each other are still two signs.
    ///
    /// The first version of the fix compared the padded match ranges, and the
    /// body separates words with exactly one space, so neighbouring keywords
    /// shared that space, the ranges overlapped, and two signs were counted
    /// as one. This recipe lost its kind entirely, which is a worse bug than
    /// the one being fixed: a wrong label is visible and a missing one is not.
    func testTwoKeywordsSideBySideAreTwoSigns() {
        let result = kinds(
            "Harira",
            ingredients: ["red lentils", "chickpeas", "onion", "cumin", "stock"]
        )
        XCTAssertTrue(result.contains(.beansAndLentils),
                      "lentils and chickpeas are two signs even with nothing between them")
    }

    /// The same shape across a sentence boundary, because normalize turns a
    /// full stop and a space into one space, so the two words end up adjacent
    /// just the same.
    func testTwoKeywordsEitherSideOfAFullStopAreTwoSigns() {
        let result = kinds(
            "Avocado Toast",
            steps: ["Top each toast with a poached egg. Egg yolks should still run."]
        )
        XCTAssertTrue(result.contains(.eggs),
                      "a full stop between two signs is still two signs")
    }

    /// And the bar still clears when two genuinely different things are said,
    /// which is what the rule was always for.
    func testTwoDifferentSignsStillDecideIt() {
        let result = kinds(
            "Salmon and Green Beans",
            steps: ["Line a baking sheet.", "Later, move it all to a sheet pan."]
        )
        XCTAssertTrue(result.contains(.sheetPan),
                      "two separate signs are still two signs")
    }

    func testTheMethodCanDecideWhenItSaysSoTwice() {
        let result = kinds(
            "Salmon and Green Beans",
            steps: ["Heat the oven to 425.", "Spread everything on a rimmed baking sheet.", "Use a sheet pan if you have one."]
        )
        XCTAssertTrue(result.contains(.sheetPan), "the method says what it is even when the title does not")
    }

    // MARK: - More than one, but not many

    func testADishCanBeTwoThings() {
        XCTAssertEqual(kinds("Baked Ziti"), [.pasta])
        let gratin = kinds("Potato and Leek Gratin")
        XCTAssertTrue(gratin.contains(.bake))
    }

    func testAPlainlyOneThingDishDoesNotCollectWeakerLabels() {
        let result = kinds(
            "Spaghetti Bolognese",
            ingredients: ["olive oil", "white beans", "rice vinegar"],
            steps: ["Roast the tomatoes first."]
        )
        XCTAssertEqual(result, [.pasta], "pasta first, and the rest is detail")
    }

    func testThreeLabelsIsTheCeiling() {
        let result = kinds("Grilled Chicken Taco Salad Bowls with Roasted Rice and Beans")
        XCTAssertLessThanOrEqual(result.count, 3, "a description, not a word cloud")
    }

    // MARK: - Saying nothing

    func testNothingFitsRatherThanGuessing() {
        XCTAssertTrue(kinds("Tuesday").isEmpty)
        XCTAssertTrue(kinds("").isEmpty)
        XCTAssertTrue(
            kinds("Something Nice").isEmpty,
            "an empty answer is honest; a wrong facet sends the cook looking in the wrong place"
        )
    }

    // MARK: - Every type is reachable

    func testEveryDishTypeHasAName() {
        for kind in DishType.allCases {
            XCTAssertFalse(kind.displayName.isEmpty, "\(kind.rawValue) has no name")
            XCTAssertFalse(kind.systemImage.isEmpty, "\(kind.rawValue) has no icon")
        }
    }
}
