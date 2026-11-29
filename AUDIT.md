# Audit, 2026-11-29

Seven auditors went through the app screen by screen, five personas tried to
use it, and a synthesis ranked what came back. Everything here is a
recommendation. Nothing in it has been built except where this file says so.

## Where it stands

The loop works. Pick recipes, press one button, get one line per thing with a
real number on it, grouped by aisle: that part is the best thing in the app
and the merge engine behind it is genuinely well built. What has gone wrong is
not the loop, it is that the app can no longer tell you when the loop is
wrong. Three separate blindfolds are on at once. The test suite describes a
different app: four of the five golden fixtures for the hero screen run with
every staple suppressed by a rule that was switched off two weeks ago, and I
recomputed them with your own tools - the flagship scenario asserts a 4-item
list where the shipped app produces 14. The one store that keeps breaking,
GroceryListStore, has no tests at all, while Categorise, Pantry and Recipes
do. And the screens cannot report their own failures: on the List tab a read
failure clears the rows but leaves the counters, so the screen renders
"Everything is ticked off. All 23 items, bought." and the error string it just
wrote is rendered inside a branch that case can never reach. That is why four
bugs in a week were found by noticing a wrong number: arithmetic in a
supermarket is the only detector still connected. Two things are also actively
wrong right now and neither is on anybody's list. Pressing "Make the list"
with nothing planned, which is the state of the app every Monday morning,
deletes every row and writes a sync tombstone per row to your wife's phone.
And your standby week shops in fractions of things shelves do not sell: she is
reading "2/3 can canned diced tomatoes" and rounding in her head, every week,
silently, because the number is arithmetically correct so nobody will ever
report it. Beyond that, the app is carrying a lot of furniture that looks like
behaviour: a whole tab nothing reads, both halves of a dead rule with seven
tests and a second implementation keeping them warm, ten read-only Settings
rows showing your household's facts to the household you lent it to, and four
model fields that make the dedupe key degenerate. Nothing below is a new
feature. The two additions are a Bool and a sentence.

## The pattern behind the bugs

Four bugs in one screen in one week, every one found by arithmetic, is not
four accidents. It is one structural fact: on the List screen, the data and
the picture are no longer connected to each other in either direction, so
there is no path by which a wrong state can become a visible state. Three
independent breaks produce that, and I verified each. First, the suite is
testing a different app. Four of the five golden fixtures for the hero feature
run with pantryHave set to allStaples, which suppresses all 89 staples - a
rule the app switched off two weeks ago and no longer passes at all. I
recomputed every scenario with your own resource-lint generator: the flagship
asserts a 4-item list where the shipped app produces 14, 'two taco nights'
asserts 6 against 13, 'cooking for eight' asserts 3 against 7. Nine
expectAbsent entries assert that items the app always shows are absent, and
SeedInstallerTests asserts in plain words that kosher salt is hidden and eggs
reach the list. Both false. Both green. Seven more tests exercise
pantryRestock, which no caller passes, cross-checked by a second
implementation of the same dead rule in resource-lint with six tests of its
own. So the dead rule is now specified twice, verified against itself, and
unreachable - which means a green suite is positive evidence of nothing about
the screen you ship. Second, the layer where the bugs actually live has no
tests at all. MiseTests holds sixteen files covering the pure services, the
seed, sync, the pantry store and the recipes store, and there is no
GroceryListStoreTests and no PlanStoreTests. Git shows the week's fixes
landing almost entirely in GroceryListStore.swift and GroceryListView.swift:
3608c9a touched only those two, 0249326 only the view. Every bug was in the
gap between a well-tested pure function and an untested store, and that gap is
where quantities, ids, ticks and deletes are decided. Third, and worst, the
screen cannot report its own failures. GroceryListStore.load()'s catch clears
sections and writes a correct error string but leaves hasList, remainingCount
and completedCount stale, and the view picks its branch from exactly those -
so a read failure renders 'Everything is ticked off. All 23 items, bought.'
and the error is rendered inside a branch that case can never reach. toggle()
calls load() on every tick, so that runs 20 to 40 times a shop. Five screens
share that shape, two more error channels are entirely dead, and 29 error
strings paste a raw SwiftData dump while the only two messages written for a
human are thrown from the one path guaranteed never to display them. Put those
three together and the app is built so that it cannot tell you anything is
wrong. Noticing a wrong number is not how you happened to find these bugs; it
is the only channel left open. Which is also why they were the kind of bug
they were: not crashes, not blank screens, but wrong quantities and rows that
should not be there - precisely the class that only arithmetic detects. What
would catch the fifth is three things, in this order, and none of them is a
feature. Make a failure look like a failure: reset the three counters in the
catch and hoist the problem render above the empty-versus-populated branch,
five files, one edit each. Re-baseline the fixtures to pantryHave [] and let
resource-lint recompute the expected lists, so the suite starts describing the
app that ships - and in doing so write down, row by row, for the first time,
what a planned week actually yields. Then add the five GroceryListStoreTests:
regenerate twice and count the rows; tick one and regenerate and check the
tick; add by hand then regenerate and check the amount once; open the detail
sheet, save unchanged, check the amount; regenerate with no plan and check
what survives. Those five cover four of this week's bugs plus three findings
in this report, want nothing new, and SeedInstallerTests already builds the
container. One more thing worth saying plainly, because it is the real pattern
and not just the mechanism: every one of the four bugs arrived inside a
feature that was added, and the added features were all built on the same bet
- that the app could know something about the household that nobody had told
it. The standing order bet that a seeded staple flag knew what you keep in.
Rule 4 bet that a PantryEntry status knew what was in the cupboard. The three-
group list bet that the list should answer three questions. Each bet was wrong
in the same direction: it put something on the list, or took something off it,
that the week had not asked for. The parts of this app that have never broken
are the parts that only do arithmetic on what you explicitly said - the merge,
the unit families, the update-in-place write keyed by StableID. That is the
line. Everything on the safe side of it is addition and subtraction of numbers
you entered; everything on the broken side is the app guessing.

## Remove

Ranked by the synthesis as worth more than any addition. A thing that exists
and does nothing is not free: it is read as behaviour, tested as behaviour,
and reached for by anybody new.

**1.** Both halves of the pantry rule in ListGenerator: pantryHave, pantryRestock,
the rule-4 skip, the restocking loop, their 7 tests, the pantryHave field in
the fixture and its harness, and the duplicate implementation in
tools/resource-lint/src/list.mjs. No caller passes either one. Leaving them is
not free: it is exactly why the fixtures assert a 4-item list where the app
makes 14, and it is 45 lines of comment in the hero service arguing for
behaviour the app rejected. TODO.md already asks for this twice. Move the
paragraph at GroceryListStore.swift:379-394 into DECISIONS.md so deleting the
code does not delete the lesson.

**2.** The Pantry tab, and the 89 pantry rows seeding creates on first launch. Every
control on it writes a row nothing will ever read; the only reader anywhere in
the app is a count label in Settings. A lent household opens it to 89 rows of
spices they never entered, 8 of them pre-coloured orange as if they need
attention. Clearing it is 178 taps and changes nothing. Move the New item half
of the add sheet into Settings > Categorize first, because PantryStore.addItem
is the only way in the whole app to add an item to the grocery table. Keep
PantryEntry in MiseSchema and .pantryEntry on the sync wire with a comment
saying why, so no phone has to migrate.

**3.** The pantry clause in the grocery list's empty state
(GroceryListView.swift:45), in PantryView.swift:103, in TESTERS.md:153 and in
README.md:6. It is the first thing a new household reads about the hero
screen, it sets the expectation 'things I have will not be listed', and it is
the exact belief that cost the spaghetti. It is now the only place in the app
still claiming the behaviour.

**4.** The Household and Preferences sections of Settings (SettingsView.swift:30-48),
and the stored properties behind them: menuType, restrictions,
dislikedIngredients, units, maxWeeknightMinutes, weekStartsOn. Six of the
eight fields are read by nothing but the label that prints them. Keep
defaultServings, which PlanStore actually uses. The strongest argument is not
that they are dead: it is that they are seeded with your household's answers
into every copy, so the phone you lent out tells its owner that she is
pescetarian and dislikes olives, with a footer promising to let her change it.
A displayed, ignored dietary preference is worse for a household with a real
restriction than a blank screen. 'Members: Just you' goes with them; both
phones seed the same StableID.user(key: "owner"), so a count could never say
anything else.

**5.** PlannedMeal.date and PlannedMeal.slot. Never written by anything; every meal
is date nil, slot dinner forever. They are also the entire content of
DuplicateReconciler's dedupe key (recipeID|slot|date), so with both constant
that key degenerates to recipeID, which means a merge pass collapses two
deliberate copies of the same dinner - directly contradicting
PlanStore.swift:62-63, 'adding the same dinner twice is a real thing people
do, so this does not dedupe.' Deleting them forces that key into the open.
Cheap on the wire: mise_records stores a generic jsonb bag and the apply side
already tolerates missing keys.

**6.** timesCooked, lastCookedAt, PlannedMeal.isCooked, RecipeStep.timerSeconds and
RecipeStep.ingredientRefs. Nothing writes the first three and nothing reads
the last two. timerSeconds and ingredientRefs are carried on 110 and 324 of
the 347 seed steps, documented in RECIPES.md for authors, validated by
resource-lint and mapped onto the sync wire, all for a cook mode nobody in the
household has asked for. A field with no reader is an invitation: every
persona who visits reaches for exactly these. Strike the two promises that
keep them looking alive, RecipeDetailView.swift:4 and PlanView.swift:6-7.

**7.** GroceryDraftItem.needsCategorising and the two tests for it. Computed
carefully and dropped on the floor, because GroceryItem has no such field and
the Categorise screen reaches unmatched ingredients by another route. Note: do
NOT delete isOptional with it - that one has a real reader waiting, see
fixNext.

**8.** RecipesStore.toggleStandby, isStandby and standbyTag - the duplicate copy.
Both toggleStandby implementations are the same work; only RecipeDetailStore's
is wired to a control. The RecipesStore copy is reachable from nothing in the
app and only from two tests, so testTaggingAStandbyMovesItToTheTop is testing
a function no screen can call. Point the tests at the one the app runs.

**9.** The Sort.recentlyAdded case. Nothing preserves a recipe's real age:
RecipeImporter sets no createdAt, so all 356 imports carry a timestamp within
seconds of each other and re-running the converter restamps them, and the 65
seed recipes carry the install time of whichever build added them. One of four
sort options cannot answer the question it is named after.

**10.** The three hand-authored time tags in seed_recipes.json: 'under 20', 'under
30', 'under 60', and the line in RECIPES.md:107 telling authors to write them.
Recipe.totalMinutes already computes this correctly and the Time filter uses
it. The tags disagree: 'under 30' is tagged on 38 recipes and true of 50,
dropping Abendbrot (15 min), Meze Plate (18) and Black Bean Quesadillas (15);
'under 20' is tagged on 6 and true of 21. Two controls in one sheet answer one
question, one right by construction and one right only if somebody remembered.
This is the cheapest removal in the app and it deletes a whole class of future
wrong answer.

**11.** The leading swipe that favourites a recipe. RecipeDetailStore.swift:48-53 says
the detail-screen heart was added precisely because the only way to favourite
was 'a gesture with no sign it exists, performed on a row rather than on the
recipe you are actually reading'. The button landed and the swipe stayed, so
one 56-point row now carries two invisible gestures on opposite edges doing
two unrelated writes, one of which is the loop.

**12.** The 'Write one down, paste a link, or bring over the recipes you already have'
empty state in RecipesView.swift:21. There is no way to write a recipe down,
and DECISIONS.md:379-388 already establishes the branch is unreachable because
seeding installs 65 recipes before the first paint. Unseeable copy advertising
an unbuilt feature.

**13.** 'cooking spray' as a staple in canonical_items.json. Flagged isStaple and
appears in 0 of the 65 recipes.

## Fix, in order


### 1. Refuse to regenerate from an empty plan. One early return in GroceryListStore.regenerate() before the delete loop, plus .disabled on the two buttons that reach it.

Today, pressing the one button the app exists for with nothing planned deletes
every row on the list, including hand-added ones, and each delete goes through
lists.deleteItem which writes a sync tombstone. A tombstone is not an absence,
it is a decision, so her phone reads it as 'this was taken off the list' and
removes her copy. Two ordinary routes reach it: any Monday morning, because
planInputs() returns empty whenever no plan matches this week's Monday; and
right after 'Clear the week', whose own confirmation dialog promises 'The
grocery list stays as it is until you make it again.' The Plan tab's button
sits in a safeAreaInset with no .disabled, and the List tab's empty-state
button calls regenerate() directly. One guard covers both entry points and
closes the junk-empty-list item already in TODO.md. Verified: there is no
empty-plan check anywhere on that path.

*one evening. Serves: Your wife, who shops from the list and did not press the button. She has no way to know why it emptied.*

**Built, 2026-11-29.** The guard is in `regenerate()` ahead of the delete
loop, both buttons carry `.disabled(!store.hasPlannedMeals)`, and the List
tab's footer says why. Covered by `GroceryListStoreTests`, including a test
that counts tombstones rather than rows, because the rows are the smaller
half of the loss.

### 2. Make a failure look like a failure on the List screen. Reset hasList, remainingCount and completedCount in load()'s catch alongside sections, and move the `problem` render out of list(store) and into the enclosing Group.

This is the mechanism behind the week you have just had, and it is in the hero
screen. load()'s catch clears sections and writes a correct error string, but
leaves the three counters holding whatever the last good load set.
GroceryListView then picks its branch from exactly those stale values, so a
read failure renders 'Everything is ticked off. All 23 items, bought.' and the
error is rendered at line 140 inside a builder that branch never reaches.
toggle() calls load() on every tick, so this path runs 20 to 40 times per
shop. The same shape is in four more screens - Plan, Pantry, Recipes,
Categorise - and hoisting the render is the same one-line edit in each. Of the
app's eleven user-facing error channels, seven cannot reach the user today.
Fixing this adds no feature and touches no logic; it turns the next list bug
into something the screen reports instead of something you catch by arithmetic
in a supermarket.

*one evening. Serves: You, next time. It is the difference between finding the fifth bug on the screen and finding it in the shop.*

**Built on the List screen, 2026-11-29.** The catch clears all four pieces of
state, and the error renders ahead of the two empty states, with a visible
banner above the rows when there is still a list to shop from. Plan, Pantry,
Recipes and Categorise are untouched and still have the same shape.

### 3. Cut the pantry clause from the four places that still promise it: GroceryListView.swift:45, PantryView.swift:103, TESTERS.md:153, README.md:6. Fix the doc comments in PantryStore and PantryView in the same pass.

The empty state of the hero screen currently tells a brand-new household
'leaves out what is already in your pantry', which is the exact belief that
produced a pasta dinner with no pasta. Somebody who reads it and trusts it
under-buys on purpose. TESTERS.md is the document you hand the lent household,
so the predictable outcome is a tester seeing kosher salt on their list,
reporting a bug that is not one, and costing you an evening. These are wrong
right now, they cost nothing to correct, and they are correct to fix whatever
you decide about the pantry.

*one evening. Serves: The lent household, and you, by not fielding the bug report.*

**Built, 2026-11-29.** All four places say what the pantry does, which is
nothing to the list. The doc comments in `PantryStore` are still wrong.

### 4. Make the fixtures describe the app that ships, and put five tests on GroceryListStore. Set every scenario's pantryHave to [], delete the expectAbsent entries that name staples, let resource-lint recompute the expected lists, then add GroceryListStoreTests over an in-memory container.

I recomputed all five scenarios with your own generator. 'Two salmon dinners
in one week' expects 4 items; the app produces 14. 'Two taco nights' expects
6; the app makes 13. 'Cooking for eight' expects 3; the app makes 7. Only 'a
household that has nothing in yet' matches. Nine expectAbsent entries assert
that items the app always shows are missing, and SeedInstallerTests asserts in
words that kosher salt is hidden from the list and eggs reach it - both false,
both passing. Underneath that, every one of this week's bugs lived in the
layer with no tests: MiseTests has store tests for Categorise, Pantry and
Recipes, and none for GroceryListStore, which is where the fixes landed. The
five tests want nothing new and SeedInstallerTests already builds the
container: regenerate twice and count the rows; tick one and regenerate and
check the tick; add by hand then regenerate and check the amount once; open
the detail sheet, save it unchanged, check the amount; regenerate with no plan
and check what survives. Those five would have caught items 1, 5, 6 and the
amount bugs below. The re-baselining is the valuable half: it is the first
time anybody writes down, row by row, what a planned week actually yields.

*a weekend. Serves: Future you. This is the one that stops the sixth bug rather than finding the fifth.*

**Half built, 2026-11-29.** `GroceryListStoreTests` exists with eight tests,
covering the two fixes above. The fixtures still describe an app with the
pantry rule switched on, so the re-baselining, which is the valuable half, is
still to do.

### 5. Stop shopping in fractions of things a shelf does not sell. Round up to the next whole unit on the grocery list only, for count, can, package, bunch and head. Leave the recipe screen exactly as it is.

Nobody in the audit owns this and it is on your list every week. I ran your
own five standbys (Red Lentil Dal, Pasta Aglio e Olio, Make-Ahead Shakshuka,
Grain Bowl, A Pot of Grains) at serves 4 through resource-lint: 43 rows, 18
fractional, and six of them in units nobody can buy a fraction of - 'red onion
1/2', 'scallions 1 1/3', 'yellow onion 1 2/3', 'naan 2/3 package', 'canned
diced tomatoes 2/3 can', 'parsley 1/2 bunch + 1/2 cup'. The cause is
structural and it got worse last week: ten of the twenty standbys are
baseServings 6 or 8, so scaling to 4 gives factors of 2/3 and 1/2, and since
6037366 the Recipes tab opens on the standby block. The more you use the thing
you just built, the more of her list reads '2/3 can'. The comment at
RecipeDetailView.swift:199-201 treats one shared formatter as a feature, and
that is the wrong invariant: cooking wants 2/3 can, buying wants 1 can. Note
the honest collision - DECISIONS.md:457-460 takes the lower bound of a range
because buying too much is waste. That rule is about ranges inside one recipe,
not about what a shelf sells, so this is the same shopper-first principle one
step further, not a reversal. This is the same failure as the four bugs, with
one difference that makes it harder: the number is arithmetically correct, so
she will round in her head forever and never report it.

*one evening. Serves: Your wife, standing in front of the tinned tomatoes.*

### 6. Clear the ticks when the week changes, not when everything happened to be ticked. Write GroceryList.mealPlanID in regenerate() and clear every tick when the stored plan id differs.

ListGenerator carries last week's check marks onto the new list unless the
previous list was 100 percent ticked. One row left unticked - one thing out of
stock - and `previous` is handed through intact and every repeated ingredient
arrives already crossed off. There is nothing in the comparison about which
week it is; there is one GroceryList per household, updated in place forever,
so 'the previous list' means 'whatever was on screen before'. Your own comment
at ListGenerator.swift:160-178 describes this exact failure and the guard
written to stop it only fires on an all-ticked list. The two existing tests
cover both extremes and leave the ordinary case between them untested. It
bites hard because ticked rows are hidden by default, so the result is a short
list that reads as the answer under a line of small grey type. mealPlanID
already exists on the model and the app never writes it - only sync round-
trips it - so this is one assignment and one comparison, and both existing
tests keep passing.

*one evening. Serves: Both of you, on the second Sunday.*

### 7. Fix the two ways the detail sheet changes an amount you did not change. Compare what was typed against the prefilled string before parsing and skip the write when it is untouched; and make a typed amount replace the group's quantity rather than add to it.

Opening a row, changing nothing and tapping Done can change its amount. The
sheet prefills with item.formatted and update() re-parses that string, and the
round trip is not lossless: 129 of 625 seed ingredient lines carry unit
'count', which formats as '2', parses back as a nil unit, compares unequal,
and writes both quantities and manualQuantities - so the next regenerate adds
the typed amount on top of the plan's and the row reads '2 + 2'. A multi-
quantity row is worse: '1/2 bunch + 1/4 cup' prefills whole, the parser reads
only the leading quantity, and the second half is silently dropped on save.
And a deliberate edit compounds: recipe wants 2 cups, shopper types 4 because
that is how it is sold, next regenerate says 6. The comment claims the manual
half is what survives; what actually survives is plan plus manual. Related and
same root: IngredientParser has no spelling that produces Unit.count, so
anything a person types parses to a nil unit and never merges with the 21
percent of rows that carry count - a hand-added '2 lemons' on a row that
already wants 1 lemon reads '1 + 2'. Normalising count and nil at one boundary
fixes that half.

*a weekend. Serves: Whoever edits a row, which is whoever is in the shop.*

### 8. Show 'optional' on the grocery row. One Bool on GroceryItem, one line in regenerate(), grey markup the recipe screen already ships.

This is the one dropped field with a real reader waiting, and it is about your
actual table: two of four eat fish but not meat. Your seed library is built,
deliberately and well, as a vegetarian base plus optional meat - and I
checked, all seven recipes with optional meat or fish are standbys: Frittata
(salami), White Bean and Kale Soup and Baked Ziti (italian sausage), Make-
Ahead Shakshuka (chorizo), Abendbrot (salami and deli ham), Meze Plate
(sardines and salami), Grain Bowl (rotisserie chicken). So they sit at the top
of the Recipes tab at 6pm. ListGenerator computes everyUseOptional carefully,
with a good comment about a hand-added row counting as needed whatever the
recipe said, and then regenerate() copies nine fields onto the row and that is
not one of them. So 'italian sausage 1/2 lb' sits in the Meat aisle looking
exactly like 'penne 1 lb'. The one screen where the distinction is actionable
is the one screen that drops it, and you are the only person who knows, and
you are not in the shop. The grocery-list audit recommends deleting isOptional
as dead weight; for this household that is backwards.

*one evening. Serves: Your wife and the two people who do not eat the meat.*

### 9. Settle the PlanStore.add question with one test, then fix or correct the comment. Add a meal through a real PlanStore against an in-memory container and assert plan.orderedEntries.count == 1 immediately after add returns.

PlanStore.add sets both sides of the relationship (meal.plan = plan;
plan.entries.append(meal)) and never calls plans.insertEntry.
DuplicateReconciler.swift:95-100 does the opposite and says why, in a comment
written after a real debugging session: 'The inverse maintains itself, and
setting both sides by hand puts the same meal in the plan twice.' And
Repositories.swift:101-104 says a caller-built meal has to be registered
before it is saved or 'the store crashes partway through the save rather than
refusing it, which costs an afternoon to read.' If the reconciler's comment is
right, a freshly added meal is in plan.entries twice,
GroceryListStore.planInputs() reads the same orderedEntries, and that recipe's
contribution to every merged quantity is doubled. That is precisely the
failure shape you have been hitting: a wrong number, found by noticing the
number. The both-sides pattern is in six places, two of them in the grocery
list store. I cannot run Swift here so I am reporting this unresolved rather
than confirmed - and that is the point: one test resolves it, and the answer
is worth more than the fix. Add plans.insertEntry(meal) regardless, since your
own repository docs say the save can crash without it and it costs one line.

*one evening. Serves: You. Either it is a live doubling bug on the quantity path, or a comment is lying to the next reader.*

### 10. Do not shop for water. Skip a small named set, resolved once from the matcher, in ListGenerator.generate.

'water' is a canonical item with eight aliases and rule 4 used to hide it.
With rule 4 off, three of the 65 recipes put it on the list - A Pot of Grains
(water, 4 l), Grain Bowl and Tahini Lemon Sauce (ice water) - and I verified
all three are standbys, so they are among the most likely things to be planned
at 6pm. Plan the last two together and they merge into 'water 3/4 cup' under a
heading that says Other. Two lines, testable without a simulator. Editing the
three recipes is cheaper and wrong: '4 l water' is a real cooking instruction,
and the recipe text is the one thing in a rescued recipe known to be right.

*one evening. Serves: Anyone reading the list and wondering what else it got wrong.*

### 11. Fire the confetti from the tick, not from the count. Set a one-shot flag in GroceryListStore.toggle when it is the toggle that takes remainingCount to zero, and have the view watch that.

The trigger watches remainingCount crossing to zero and nothing else, and your
own comment above it says 'The last item, not an empty list: a week with
nothing on it has not been shopped for' - which the guard does not
distinguish. So deleting the last remaining row sets off 70 falling
rectangles; so does pressing 'Make the list' with nothing planned, which lands
you on the List tab for three seconds of celebration over 'No grocery list
yet'; and a sync receive calls load(), so her last tick celebrates on your
phone on the kitchen counter. Only one of the four paths that reach zero is
somebody finishing a shop. Low stakes, but it is a state nobody designed and
it is the cheapest kind to get right. The Confetti view itself is 71 lines,
self-contained, hit-testing disabled and reduce-motion aware, and is worth
keeping.

*one evening. Serves: You, the first time it goes off over an empty list.*

### 12. Make the short-list warning a property of the list rather than of the session that made it. Either persist mealsWithoutIngredients on GroceryList during regenerate, or recompute it in load().

mealsWithoutIngredients is set only inside regenerate() and never by load().
The Plan tab builds its own GroceryListStore and regenerates on that instance,
then switches you to the List tab, where a different store calls load() -
which never populates the field. So the 'No ingredients recorded' section,
added precisely so that 'three recipes planned become one recipe's worth of
shopping' would not be silent, does not show on the primary route. It shows
only if you press 'Make the list again' from the bottom of the List screen.
Her phone only ever calls load(), so she never sees it at all, and she is the
one shopping. On your phone it vanishes on relaunch while the short list
remains. Your comment says it is 'said out loud, because the alternative is a
short list and no reason for it'; today it is a property of whichever store
instance happened to press the button.

*one evening. Serves: Her, mostly. It is the only account the app gives of why a list is short.*

### 13. Reorder the seeded aisleOrder in canonical_items.json to the way a shop actually walks, instead of the Aisle declaration order.

The shipped order is byte-for-byte the Aisle enum's declaration order, so the
household preference, its sync field and the generator's parameter all
currently resolve to the same hard-coded spec default. That puts dairy fifth
and frozen seventh of eighteen: on the salmon week she collects the frozen
peas and then walks eleven more aisles of dry goods with them melting. It is a
one-line reordering of an array in a seed file, it costs nothing, and it is
the only change in this area the person using the list would notice
immediately. Do not build the reorder screen yet - that is a settings feature
for one household and it can wait. Note that seeding is idempotent, so an
existing install keeps the old order unless the seed refresh is handled.

*one evening. Serves: Her, every single shop.*

### 14. Add one destructive swipe on the recipe row, confirmed, going through recipes.delete.

A recipe cannot be deleted from inside the app. RecipeRepository.delete exists
and no screen calls it for a recipe; the Recipes tab has two swipes and two
toolbar buttons and no destructive action anywhere. So undoing one bad import
meant writing and running five hand-written SQL files against the live
Supabase project, each hand-writing tombstones before rows because a row
deleted without one comes back on the next push - logic
SwiftDataRepository.delete already implements correctly. The app knows how to
do this safely and offers no button. And a shell recipe cannot be repaired
instead, because editing a recipe is limited to its serving count. This is the
one addition I would argue for, because it is what makes knowing about a bad
import actionable without opening Postgres.

*one evening. Serves: You, the next time an import goes wrong.*

### 15. Use recipes.replace(existing) in AddByLinkStore instead of delete-then-insert, and carry tags, isFavorite, baseServings and notes over from the row being replaced.

Re-pasting a link deletes the recipe, every ingredient and every step through
methods that each record a tombstone, then re-inserts the same derived ids.
replace() was added on 6 November for exactly this and ImportStore uses it;
AddByLinkStore was never changed. Its doc comment states the consequence in
your own words: 'That is how 26 recipes ended up existing on one phone,
missing on the other, and rejected by the server in between.' Today the re-
paste survives on a timing accident of a few milliseconds, while writing
roughly 14 to 23 permanent false rows into mise_deletions per re-paste, a
table that is never pruned and is re-evaluated by a correlated subquery on
every later push. Two losses are certain rather than conditional: the rebuild
sets tags, isFavorite and baseServings from the page, so the standby flag, the
heart and a corrected serving count - the only three things a user can edit on
a recipe - are silently reset; and the delete commits before the replacement
is built, so a failure after that point leaves the library one recipe short
while a PlannedMeal still holds its id. One line, plus four carried fields.

*one evening. Serves: You, and the tombstone table.*

### 16. Count and name the recipes that arrive with no ingredients. One field on RecipeImporter.Report, one row in the import section, and change the guard from OR to 'has ingredients' in all three places it lives.

Nothing on the import path counts a recipe that came in with no ingredient
lines. The Report has nine counters, one of which guards a photo path neither
of your converters can emit, and none of which is the failure that happened 55
times. On 6 November the screen said 'Added: 55' and that was true. It cost 22
days, three SQL files run against the live database, and a 6pm grocery list
with one recipe's worth of shopping for three planned dinners, and it only
surfaced because you noticed a wrong number. The guard that should have
stopped it is an OR - ingredients or steps - in RecipeWebImporter and in both
converters, and the shells had steps. The Mealime converter computes and
prints withoutIngredients; the NYT one does not compute it at all. Worse,
testMissingFieldsFallBackRatherThanFailing feeds in a recipe with an empty
ingredientLines array, asserts six things about the result, and never asserts
anything is wrong with it: the shape of the 55, written down as expected
behaviour.

*one evening. Serves: You, next import. Ranked here rather than higher only because item 14 is what makes the number actionable.*

### 17. Show, in the paste-a-link preview, what the parser read rather than the words it read it from. Render each line's parsed quantity, unit and matched canonical item, and mark unmatched lines 'will not merge with anything'.

The preview lists ingredientLines as plain text, which is the one part of a
line that cannot be wrong. What can be wrong is what IngredientParser read and
what CanonicalMatcher resolved it to, and the screen shows neither - although
AddByLinkStore already builds a RecipeImporter.Report, hands it to build(),
and never reads a field of it before the sheet dismisses. The error rate is
not hypothetical: your own parser fixture rates 20 of 66 real lines below high
confidence, the matcher fixture has 4 of 40 resolving to nothing, and
CategoriseStore records that the library still holds 52 names resolving to
nothing. An unmatched line lands in aisle 'other' and does not merge, so two
recipes wanting the same thing become two rows with un-added quantities.
Settings already displays both of those report fields for a file import, with
a link into Categorise; the link path, which is the one you use most, displays
neither. This is the cheapest place left in the app to make a wrong number
visible before it reaches the list.

*one evening. Serves: You, at the moment a recipe enters the library.*

### 18. Stop PlanStore.setServings from calling load(), and stop the detail sheet from fetching the library on every keystroke.

setServings calls load() on every change, and load() does two unpredicated
full-table fetches including recipes.all() over 428 photo-carrying recipes on
the main actor. A SwiftUI Stepper auto-repeats while held, so nudging one meal
from 4 to 8 is four saves and eight full-library fetches - on the single
control that decides every quantity on the grocery list. The @Model object is
already the one the view is bound to, so saving is enough. Separately,
GroceryItemDetail calls store.meals(for:) inline in its body, which calls
recipes.all(), so every keystroke in the Item or Amount field fetches all 428
recipes, filters and sorts them; computing the titles once in the onAppear
that already reads name, amount and aisle fixes it. The repository's own
comment says the in-memory approach was sized for 297 canonical items and
points at TODO.md to revisit when the library grows. It grew. This is the
narrow version, not a rewrite of the repository layer.

*one evening. Serves: You, on the laggiest tap in the app.*

### 19. Report a failed add on the Recipes tab, and surface a stale sync on the List tab. Two small reads of state the app already computes.

RecipesView shows the toast '<title> added to this week' unconditionally;
PlanStore.add swallows every failure into self.problem and returns normally,
and RecipesView never reads it. That is the only way to add a meal in the app
- PlanView's own 'Add a meal' is a tab switch - so the one write that starts
the loop reports success it has not checked. Same class, other end: sync state
is rendered in exactly one place, inside the Settings sheet behind the gear on
Plan, which the person who shops never opens. The app computes a failure
message up to 120 times an hour and discards it, and container.dataVersion is
bumped only on success, so on all four tabs 'sync has been refused for three
days' and 'nothing changed on the other phone' are byte-for-byte identical.
One line on the List screen only, shown only when it is bad news: when
lastSyncedAt is over an hour old or there is a problem, print 'Last synced 3
days ago' under the title. Nothing when healthy. Your own rule is already
written down in RootView.swift:79-86 - 'an app that has lost its data has to
say so on the screen it opens on' - it was just never applied to sync.

*one evening. Serves: Her, mid-shop, when the ticks are not reaching your phone.*

### 20. Replace the four-field hand-written comparison in SeedInstaller.installCanonicalItems with one derived projection or a hash of the seed fields.

This is the only item here about a feature you do not have, and it is the one
thing that makes several futures cheap instead of expensive. An existing
catalogue item is refreshed only when one of aliases, aisle, isStaple or
defaultUnit differs from the bundle. A field added to the resource file and
not added to those four lines lands on a fresh install and never updates on
any phone that has already run the app. That has already happened once for the
same reason, and the code carries the confession: 126 aliases from your real
import sat in the resource file doing nothing because the matcher reads the
store and the store was two versions behind. The fix turned a skip into a
four-field comparison, which is the same trap one field narrower. Every
plausible future catalogue field goes through here: a per-item macro, a price,
a density, a yield, an allergen flag. Doing it now, while the list is four
long and nothing depends on it, removes the trap instead of documenting it a
third time. While you are at it: Nutrition carries five per-serving numbers
and no record of the serving count they were divided by, and your best
decision - the serving correction - changes exactly that number. Adding
servingsBasis: Int? while every value is nil is one line; adding it after both
phones ship is a wire migration. Do not build macros. Just do not make them
expensive.

*one evening. Serves: Future you, on whatever the next catalogue field turns out to be.*

## Do not build

Do not turn the pantry back on in a smarter form. This is the single most
tempting recommendation across the whole audit and it is the one most likely
to hand you another bad week. Two independent auditors measured the same
seasoning-only variant - pass pantryHave the ids of items that are isStaple
and in bakingAndSpices or oilsAndCondiments - and got the same encouraging
number from two directions: a median four-dinner week drops from 30 rows to
22, a five-dinner kid-friendly week from 37 to 28. The measurement is sound.
It is one argument at GroceryListStore.makeGenerator. The existing code path
and its tests already cover it. Everything about it looks safe, and that is
exactly the problem: it is the third time in two weeks that a rule which
removes rows from the grocery list has looked safe before being written. The
standing order looked safe. Rule 4 looked safe, and it was defensible right up
until two dinners produced a list with no spaghetti on it. The failure mode is
not the staleness of PantryEntry.status - a catalogue flag genuinely cannot go
stale - it is that a suppression rule is invisible by construction. When it
removes the wrong row, nothing on the screen says a row was removed, so the
only detector is you noticing something missing in the shop, which is the
worst detector you have and the one you are tired of using. Note also that
isStaple as it stands cannot be the key: of the 89 flagged items, 59 are in
the two seasoning aisles and the other 30 include spaghetti, penne, white
rice, eggs, butter, milk, parmesan, canned chickpeas, canned crushed tomatoes,
vegetable broth and coconut milk. The aisle narrowing is what makes it safe,
and it is also one editorial decision away from unsafe the first time somebody
files a staple into a different aisle. A long list is not a wrong list. That
distinction is the whole reason this week was recoverable and last week was
not. If the list length genuinely starts costing you something, the honest
fixes are the ones that make the list shorter without removing anything from
it: the fractions fix (item 5), the aisle walk order (item 13), and dropping
water and cooking spray (item 10). Wait until you ask for it, not until an
audit measures it. By the same reasoning, do not build macros, cost per meal,
leftover planning, per-member dietary profiles, swap suggestions, a cook mode,
a mark-as-cooked, a 'fill my week', an ingredient-overlap suggester, or an
onboarding flow. Five personas wanted those and none of them lives in your
house. The best property this app has is that it asks nobody a question and
gets a borrowed phone to a correct aisle-sorted grocery list in under five
minutes, and almost every one of those features ends in a setup screen.

## Questions only the owner can answer


- The pantry: delete the tab, or give it the one job nothing else can do?
  Nothing reads it, 89 of its rows were seeded rather than entered, and it has
  no quantities and no dates so a row says what somebody last said rather than
  what is there. Two of the five personas most wanted a pantry and it failed
  both of them in both directions. If you delete it, move the New item sheet
  into Settings > Categorize first, because PantryStore.addItem is the only way
  in the entire app to add an item to the grocery table. If you keep it, what
  reads it, and what question does it answer that ticking a row off the list
  does not?

- The week: is 'this week' earning its keep, or should the plan be keyed on the
  household alone the way the grocery list already is? The plan's identity is
  the Monday of whatever week the clock is in, which means Sunday-evening
  planning - the likeliest planning moment there is - goes into a week that ends
  in six hours, and at Monday 00:00 the Plan tab becomes indistinguishable from
  a first launch with no notice and no route back. One MealPlan row accumulates
  per week forever, unreachable, and DECISIONS.md has nothing on the week
  boundary, so this was inherited from the spec and never examined. Dropping it
  deletes currentWeekStart, weekStartsOn, the duplicated date predicate in two
  files and the Monday disappearance all at once. The honest costs: the derived
  plan id changes, so both phones must ship it together and
  DuplicateReconciler.mergePlans needs a one-time pass, and any future per-week
  rollup needs weeks to be addressable. Worth deciding, not worth rushing - the
  empty-plan guard protects you either way.

- The detail sheet's name field: should a shopper be able to rename a row at
  all? Today it cannot work. For a row with a canonical match, regenerate
  overwrites the rename from the canonical table, so the edit is silently
  discarded after being synced to the other phone. For a row without one - which
  is exactly the parser-got-it-wrong case the field was added for - the id is
  derived from the name, so renaming changes the key and the next regenerate
  produces two rows for one ingredient with the amounts counted twice. Either
  drop the field, or make the rename teach the grocery table the way the aisle
  change already writes through to canonicalItems.

- Is there a repair path for a wrong match, or only for no match? Categorize
  surfaces uncategorisedIngredients() only, so you got 344 unmatched names down
  to 52 by hand - the visible half. The invisible half is every line that
  resolved to the wrong item, and no screen reaches it. Concretely, for your
  table: 'chicken or vegetable broth' resolves to chicken broth on purpose, and
  chicken broth owns the bare aliases 'broth' and 'stock', so a pescetarian
  household gets chicken on the list deterministically, with the recipe screen
  still showing the original words. Your matcher's own header says a wrong hit
  is worse than a flag. Do you want those two aliases moved, or is this the kind
  of thing you would rather just know about?

- Does the aisle order deserve a screen, or is one better default enough? The
  seeded order is the Aisle enum's declaration order, so the preference, its
  sync field and the generator's parameter are all currently no-ops, and TODO.md
  records this in your own words. Reordering the seed array costs nothing and
  your wife would notice immediately; a reorder screen with onMove is a weekend
  and a Settings surface for one household. Which of the two, and does she have
  an opinion about her store?

- Should Recipe.notes be shown? The Mealime converter rescued your own recipe
  notes, RecipeImporter stores them, SyncMapper carries them to the other phone
  in both directions, and no screen displays a character of them. Mealime shut
  down on 2026-10-21 and data/mealime/ is the last copy. This is not a feature
  request, it is a discrepancy: the app is carrying your words to her phone and
  showing them to nobody. One read-only Section when non-empty. Do you want it,
  or should notes go the way of the other unread fields?

- What is the lent household actually for, and should their copy be the same
  build as yours? Settings opens for them on an import they can never use, the
  first prose they read tells them to put a Mise import file in a folder, and
  the Categorize row that is the one thing they will need is four sections down
  with no count. TESTERS.md promises them pantry subtraction and says the
  library holds 45 recipes when it holds 65. And the standing rule you wrote for
  yourself - that anyone invited is told their data lands in your Supabase
  project, in those words - is kept in two markdown files in a public git
  repository and said nowhere on a phone. That last one is a one-sentence footer
  and it is the only item in this whole report that discharges an obligation
  rather than improving an experience.

## What each persona found


### Dana, the Overloaded Parent. 38, two kids (6 and 10), both parents work, suburban. Needs dinner on the table on a weeknight without thinking about it at 5pm. Wants kid-friendly filters, meals under 30 minutes, an aisle-sorted grocery list, and ingredients reused across the week. Will not sit through onboarding longer than two minutes and churns if week one does not save her time. ,  serves them with friction

Four things, and three of them are removals.
**1. The seeded time tags are a second, wrong answer to a question the app
already computes correctly. Delete them.** This is the finding nobody has made
and it is the cheapest removal in the app. Recipe.totalMinutes is prepMinutes
+ cookMinutes and the Time filter uses it. The seed also hand-authors "under
20", "under 30" and "under 60" as Collections tags, and they are wrong on 12
of 65 recipes: tapping "under 30" in Collections drops Abendbrot, Meze Plate
and Black Bean Quesadillas, all under 18 minutes. "under 20" is tagged on 6
recipes and true of 21. He is the man opening this at 6pm, tired, and he has
two controls in one sheet where one is right by construction and the other is
right by somebody having remembered. Removing the three time tags from
/home/user/mise/Mise/Resources/seed_recipes.json removes an entire class of
future wrong answer and shortens the Collections list he scrolls.
RECIPES.md:107 instructs authors to write them, so that line goes too.
**2. His Collections sheet is almost certainly showing two rows that mean "kid
friendly", and the function that would have merged them already exists on the
wrong side of his own pipeline.** `folderToTag` in /home/user/mise/tools/nyt-
export/src/convert.mjs:33 correctly turns "Easy Kid-Friendly Recipes" into
"kid friendly", drops status folders, and has tests. But the tool that
produces the file the app imports, /home/user/mise/tools/nyt-
import/src/convert.mjs:119-127, reads `entry.folders` and pushes each name
verbatim. TODO.md:149 records his real folders: "Easy Kid-Friendly Recipes"
(70 recipes) and "Recipes" (44, which folderToTag would have dropped as too
generic). So his filter sheet likely holds "Easy Kid-Friendly Recipes" 70,
"kid friendly" 65, and "Recipes" 44, three rows, two meaning the same thing,
neither containing the other's recipes, plus one pure noise row.
DECISIONS.md:168-177 states the rule the app is breaking. One tap on the
Filters pill confirms it; the fix is calling a function he already wrote.
**3. The 42-row list is Dana's complaint and his, from opposite sides, and the
measurement says where the line is.** He went from a 28-row list with 27
unwanted rows to a 37-row list with 18 cupboard rows. Measured on five-dinner
kid-friendly weeks: 36.6 rows now, 27.7 if the 59 staples in bakingAndSpices
and oilsAndCondiments were suppressed, a 24% cut. That matches the pantry
auditor's independent number on four-dinner weeks and it cannot remove
anything a meal is built out of, because a catalogue flag plus an aisle cannot
go stale the way a PantryEntry status did. It is one argument at
GroceryListStore.makeGenerator. It is still not worth building until he asks,
because a long list is not a wrong list, but the number is now measured twice
from two directions and it is the same number.
**4. The five dead Preferences rows are not merely dead, they are wrong on two
of the three phones running this app.** The strongest argument for deleting
them is not that nothing reads menuType, restrictions, dislikedIngredients,
units and maxWeeknightMinutes. It is that they are his household's facts,
seeded into every copy, so a borrowed phone states that its household is
pescetarian and dislikes olives. "Weeknight cap 40 min" is the thing a
borrower most wants and the app reads it nowhere. Deleting the section is also
the thing that protects the app's best property, which no persona finding
should be allowed to erode: Mise has no onboarding, and a borrowed copy is at
a correct grocery list in under five minutes because nobody is ever asked a
question. Every "Dana would want a diet filter" argument ends in a setup
screen, and a setup screen is the one change that would lose her.
The one thing she wants that this app should not try to give her is help
choosing recipes that share ingredients. That is a planner, not a plan
recorder, and his own answer to the same problem is written down in
STANDBYS.md as three layers of stocked cupboard rather than a clever week.
Mise is the right app for his household and the wrong app for that feature,
and the correct move is to say so and not build it.

### Marcus, 29, trains 4-5 days a week, meal preps Sundays, hits protein and calorie targets. Must-haves: macros per serving, batch scaling, Apple Health or MyFitnessPal, favouriting and repeating meals. Success metric: weeks in a row on plan. Price-sensitive, switches apps for better data integrations. ,  is the wrong app for them

Five things, and only the first two are really about Marcus.
**1. Marcus makes the week bug certain instead of possible, and that is an
argument for deleting the week.** Marcus plans on Sunday because that is when
he preps. The owner opens the app at 6pm, tired, to decide what to eat, and a
Sunday at 6pm is the single most likely planning moment any household has.
PlanStore.swift:33-38 puts those meals in a week with six hours left, and at
Monday 00:00 the Plan tab is byte-for-byte indistinguishable from a first
launch. Marcus's own success metric, weeks in a row on plan, is a question the
app cannot answer about itself: one unreachable MealPlan row per week piling
up forever, read by nothing. That is not a reason to build a history screen.
It is the clearest possible evidence that the week is costing storage, costing
sync traffic, costing the Monday-morning disappearance and the Sunday-evening
trap, and returning nothing. Key the plan on the household alone, the way
StableID.groceryList already is, and all of it goes at once. Marcus is a
removal argument, not a feature request.
**2. The one thing he wants that the owner should act on is a line of capture,
not a screen.** Do not build macros. But tools/mealime-
export/src/normalize.mjs:103 rescued nutrition for the owner's own 213 Mealime
recipes into data/mealime/, Mealime shut down on 2026-10-21, and that
directory is the last copy of that data in existence. Neither tools/mealime-
import nor tools/nyt-import mentions nutrition at all (grep: zero hits), so
the import boundary throws it away every time the converter is re-run.
Separately, Nutrition has no servingsBasis, and the serving correction, which
is the best decision in this codebase, silently invalidates any per-serving
figure the moment it is used. Carrying nutrition through the two converters
and adding one optional Int to a struct where every value is currently nil is
an evening, displays nothing, changes no screen, and is the difference between
macros being a feature later and macros being a feature plus a browser session
plus a wire migration plus 213 recipes that can never be recovered. That is
exactly the "flag what makes it expensive later" the brief asked for, and it
is the only Marcus-shaped work worth doing now.
**3. Marcus is the reason to delete the Preferences rows, and the reason is
about this household's actual kitchen.** He reads "Menu type", "Restrictions",
"Dislikes" and "Weeknight cap" as filters, because in every app he has used
they are. They are read by nothing but their own labels. Now apply that to the
household that exists: two of four eat fish but not meat, and
SettingsView.swift:37-38 displays that split and acts on it in zero places. A
displayed, ignored dietary preference is worse for a household with a real
dietary constraint than a blank screen, because it is the app telling them it
is accommodating them when it is not. Delete the five rows, keep Servings, and
delete the stored properties and their four lines in SyncMapper. This is the
same class as the standing order: furniture that looks like behaviour.
**4. Batch scaling is already right, and the persona who stresses it exposes
the cost of the owner's own commonest tap.** Marcus holding the stepper from 4
to 10 is twelve full fetches of 428 photo-carrying recipes on the main actor.
The owner nudging a Tuesday dinner from 4 to 6 for guests pays the same per
tap, on the one control that decides every quantity on the grocery list.
Dropping the load() call from setServings is a one-line fix and Marcus is the
use case that makes it worth the evening.
**5. The things Marcus wants that nobody should build are the things already
half-built on the model.** timesCooked, lastCookedAt, isCooked, and the four
decorative preference fields are all speculative accommodation of a user like
him. He does not exist in this household, and the fields have sat unwritten
long enough to prove it. The cheapest honest move is to delete them in the
same sweep rather than leave the model describing an app for a man who trains
five days a week.

### Priya, 26, budget-conscious young professional. Lives with a roommate, cooks 3 to 4 nights a week for herself. Wants to eat well without the grocery bill creeping or throwing half a bag of spinach away. Needs: cooking for 1 to 2, cost per meal, a pantry-first mode, somewhere to plan leftovers. ,  serves them with friction

**The fractions are his bug, today, and they are worst on the screen the app
now opens on.**
This is the one finding here that is not about Priya at all. I ran his own
week through the project's generator: the five standbys from the brief (Red
Lentil Dal, Pasta Aglio e Olio, Make-Ahead Shakshuka, Grain Bowl, A Pot of
Grains) at Serves 4, pantry off as it ships.
43 rows, 18 fractional, and **6 of those are in units nobody can buy a
fraction of**:
    parsley                1/2 bunch + 1/2 cup
    red onion              1/2
    scallions              1 1/3
    yellow onion           1 2/3
    naan                   2/3 package
    canned diced tomatoes  2/3 can
At Serves 6, which is the week with guests, it is 9, including "1 1/2 cans
canned chickpeas", "1 1/2 cans canned crushed tomatoes" and "4 1/4 lemons".
The cause is not Priya's cause. His household is 4 and most of the library is
baseServings 4, so the ordinary week is clean. But the standbys are the base-6
and base-8 recipes: dal 6, chana masala 6, white bean and kale soup 6, baked
ziti 6, and all five prep recipes 8. Since commit 6037366 the Recipes tab
opens on the standby block. So the part of the library the app now puts first
is exactly the part whose scaling factor is 2/3 or 1/2, and the more he uses
the feature that was just built, the more of his list is numbers like "2/3
package naan".
**His wife shops from "2/3 can".** That is the same failure as the four bugs
of last week, with one difference that makes it harder, not easier: the number
is arithmetically correct, so nobody will report it, and noticing a wrong
number is the only detector he has left. She will stand in front of the tinned
tomatoes and do the rounding in her head, every week, silently, and he will
never hear about it.
The fix is small and it is a removal of a conflation, not an addition: the
list and the recipe screen should stop sharing one formatter. Cooking wants
2/3 can. Buying wants 1 can. The comment at RecipeDetailView.swift:199-201
treats their agreement as a feature, and it is the wrong invariant.
**The one control the auditors praised is right and its default is wrong, and
the fix is already half-built.**
Per-meal servings is correctly the best thing on the Plan tab. But it starts
at 4 on the swipe-add path and at `recipe.baseServings` on the detail path,
and neither is a number anyone chose. For Priya that is eight taps a week. For
him it is the same eight taps whenever he cooks a base-6 standby for 4, plus
sixteen 428-row main-actor fetches, on the one control that feeds the hero
feature. `defaultServings` already exists, already syncs, and is the single
field in the whole Preferences section that any code reads
(PlanStore.swift:149) ,  the Settings auditor's recommendation is to delete the
other five rows and keep this one. Keeping it is only worth it if it becomes a
Stepper, and if the detail screen starts at it rather than at the recipe's
base. That is a removal of nine dead rows plus one working control, which is a
smaller Settings screen than today.
**She answers his open question about the pantry, and the answer is delete.**
"What is the pantry for now is an open question" (TODO.md). Priya is the user
who most wants a pantry, and the pantry fails her in both directions: it is
full of 89 rows she never entered, and it cannot hold the one thing that would
help her, which is "half a can". A pantry earns its place only if it carries
amounts and something reads them. His carries neither. She is a second vote
for deleting the tab, not a reason to revive it. The honest cheap version of
pantry-first already exists in his data and needs no code: the `pantry`
collection tag, 8 of the 65 seeded recipes, meaning "built from the fire
shelf" ,  buried in a Collections sheet of 30 rows with no search.
**The anti-findings, stated plainly, because this persona exists to generate
exactly the features he has said twice he does not want.**
Do not build cost per meal. Do not build leftover planning. Both are second
features, both need data nobody will maintain, and neither is in service of
the loop.
But flag one thing, because it is the same trap already flagged for nutrition
and fixing it once covers all of them. If a price, a yield, or a per-item
macro ever lands on the catalogue, it goes in `canonical_items.json` and on
`CanonicalItem` ,  and `installCanonicalItems` refreshes an existing item only
when one of exactly four hand-listed fields differs
(SeedInstaller.swift:164-172). A fifth field added there and not added to
those four lines arrives on a fresh install and never reaches any phone that
has already run the app. That has already happened once, for the 126 aliases,
and the code carries the confession at lines 153-161. Replacing that
comparison with one derived projection or a hash, now, while the list is four
long and nothing depends on it, is the cheapest version of every future
catalogue field: macros, cost, density, yield. It is the only thing in this
whole evaluation that is about a feature he does not have and should still do.

### Ellen, 52, the Diet-Restricted Household Manager. One vegetarian and one gluten-free at a table she cooks one dinner for. She needs restriction profiles per member, ingredient tagging she can trust, swap suggestions, and a shared plan. Success is the day she stops reading labels. ,  is the wrong app for them

Two of his four eat fish but not meat. That is the same constraint as Ellen's,
one notch softer, and three of her six failures are his.
**1. The optional flag is the one dropped field with a real reader waiting,
and the audit recommends deleting it.** His seed library is built,
deliberately and well, as vegetarian base plus optional meat. Six of the 65
confirm it: White Bean and Kale Soup and Baked Ziti carry `italian sausage ...
isOptional: true`, Make-Ahead Shakshuka chorizo, Abendbrot salami and deli
ham, Meze Plate sardines and salami, Grain Bowl rotisserie chicken. Five of
those six are standbys, so they are top of his Recipes tab at 6pm. The recipe
screen says "optional". The list does not. So on a Tuesday he plans Baked
Ziti, presses Make the list, and his wife shops a row reading "italian sausage
1/2 lb" with nothing saying it is the half two of his four people do not eat.
He is the only person who knows, and he is not in the shop. The grocery-list
audit's recommendation is to delete `GroceryDraftItem.isOptional` and its two
tests as dead weight. For this household that is backwards: it is one Bool on
`GroceryItem`, one line in `regenerate()`, and a grey "optional" on the row,
which is markup the recipe screen already ships. Keep `needsCategorising` on
the delete list; take `isOptional` off it.
**2. "chicken or vegetable broth" becomes chicken broth, and he has 356 NYT
and Mealime recipes.** The seed uses zero "or" lines, so this never shows in
the fixtures, but it is the standard NYT phrasing and his library is mostly
NYT. `chicken broth` also owns the bare aliases "broth" and "stock". A
pescetarian household gets chicken on the list, deterministically, with the
recipe screen still showing the original words. This is exactly the failure
mode he is tired of: a wrong thing on the list that only arithmetic-level
attention catches, and the suite is green because the matcher is doing what
its comment says. Two candidates, both small: move "broth" and "stock" off
`chicken broth` so a bare line flags instead of guessing, and have
`alternatives()` prefer the reading that does not cross an aisle boundary. The
aisle table already carries the signal: 20 items in `meat`, 13 in `seafood`,
and `anchovies`, `chicken broth`, `beef broth`, `deli ham`, `salami`,
`pepperoni`, `sliced turkey`, `fish sauce`, `oyster sauce`, `worcestershire
sauce`, `frozen shrimp` filed elsewhere. No new model, no new screen.
**3. A wrong match is unfixable, and only a no-match is offered for repair.**
`CategoriseStore` surfaces `uncategorisedIngredients()` only. He got 344
unmatched names down to 52 by hand, which is the visible half of the problem.
The invisible half is every line that resolved to the wrong item, and there is
no route to it from any screen. That is the structural version of his
complaint: the app has a repair surface for the error it can see and none for
the error it cannot.
**4. Delete the dietary profile, do not finish it.** `Restriction` (11 cases),
`MenuType` (8 cases), `dislikedIngredients`, `maxWeeknightMinutes`: all read
by exactly one label each in SettingsView.swift:37-42, all on the sync wire,
all seeded with his own answers onto every lent household. Ellen is the proof
of what they cost. A read-only row saying "Restrictions: gluten" would make a
stranger trust the list, and nothing in the app would have earned it. The
audit already recommends deleting those rows; this is the reason to actually
do it rather than leave them as honest placeholders. They are not honest.
Delete the rows, the stored properties, and their four lines in SyncMapper's
encode and apply.
**One thing to flag rather than build.** If diet or allergen data is ever
wanted, it belongs on `CanonicalItem` beside `isStaple`, which means new keys
in canonical_items.json. `SeedInstaller.installCanonicalItems` refreshes an
existing item only when one of four named fields differs
(SeedInstaller.swift:162-181), so a fifth field would land on a fresh install
and never update on his phone or his wife's. That is the same trap that
already cost 126 aliases a release, and it is the same trap the nutrition
audit flagged. One hashed projection fixes it for both futures at once, and it
is cheapest now while the field list is four long.
**What Ellen does not justify.** Per-member profiles, swap suggestions,
allergen tagging, a "safe for everyone" view. All second features, all against
what he has said twice. The useful residue of this persona is two small fixes
and one deletion, and the deletion is the biggest of the three.

### Jordan, 34, the Aspirational Home Cook. Saves recipes from Instagram, NYT Cooking and blogs and never makes them. Wants: URL/screenshot import, a weekly board, a hands-free cooking mode, notes per recipe. Judges the app by the share of saved recipes he actually cooks. Most likely to evangelise, most demanding on polish. ,  is the wrong app for them

Jordan's visit earns three removals and exactly one addition, and the addition
is a Section, not a feature.
1. The cook-mode fields should go, and Jordan is the proof. timerSeconds and
ingredientRefs are carried on 110 and 324 of the 347 seed steps, documented
for authors in RECIPES.md, validated by tools/resource-lint, mapped onto the
sync wire, and read by no screen. They exist for a cook mode, and the only
person in this brief who wants a cook mode is a persona who does not live in
the house. The owner cooks from the recipe he chose at 6pm and has never asked
for a timer. Delete both fields from the model, the seed file, the lint and
the wire, and strike the two promises that keep them looking alive:
RecipeDetailView.swift:4 ("Cook mode and full editing are later phases") and
PlanView.swift:6-7 ("The calendar strip and 'Fill my week' are still to
come"). Same sweep as timesCooked, lastCookedAt and isCooked: Jordan is the
shape of request that will reach for those fields every time somebody has an
idea, and a field with no reader is an invitation.
2. Notes is the one addition and it is not Jordan's. He wants to write notes,
which is a text editor and a second feature. But the owner's notes already
exist: tools/mealime-import/src/convert.mjs:150 brought his own writing across
from Mealime, RecipeImporter.swift:157 stores it, SyncMapper puts it on the
wire in both directions, and no screen in the app shows a character of it.
Mealime shut down on 2026-10-21 and data/mealime/ is the last copy of those
notes in existence. This is not a feature request, it is a discrepancy: the
app is carrying his words to the other phone and showing them to nobody. One
Section in RecipeDetailView when recipe.notes is non-empty. Read-only. Done.
3. The polish complaint is a household bug wearing a persona's clothes. Jordan
notices the blank 200-point band on a recipe whose photo has not arrived. That
is not an edge case for him, it is the normal state of the wife's phone: the
sync wire does not send pictures, so every recipe she opens that was imported
on his phone has an imageURL and no bytes, and RecipeDetailView falls to
Color.clear for both loading and failure while RecipeThumbnail two files away
already solves it correctly. The fix is reusing the placeholder that exists.
4. The paste-a-link preview is the household's problem, not Jordan's. He would
hit the raw-text preview on recipe one and distrust the app. The owner hit the
same blindness on 55 recipes and it cost 22 days, three SQL files run against
the live database, and a 6pm grocery list with one dinner's worth of shopping
on it for three planned meals. The report that would say what parsed is
already built in AddByLinkStore.swift:78-79 and thrown away. Showing what the
parser read, rather than the words it read them from, is the cheapest place
left in the app to catch a wrong number before the shop, and it is the same
class as the four list bugs: the screen said one thing and the data said
another, and the only detector was a man doing arithmetic in a supermarket.
5. And the thing Jordan cannot be allowed to cause. He wants a board, a cooked
log, OCR, a share extension, filters, tiers, badges. The last week of this app
was damaged by exactly that kind of addition. The correct response to nine
tenths of this evaluation is to write nothing. The honest finding from
spending five minutes as Jordan is that Mise's recipe screen should get
smaller, not larger: delete the two dead step fields, delete the swipe that
favourites, delete the "recently added" sort that cannot be an order, delete
the "Write one down" copy on an unreachable empty state, show the notes that
are already there, and add one swipe to delete a recipe so the next bad import
is fixed with a thumb instead of Postgres.

## Per screen


### The grocery list: /home/user/mise/Mise/Features/GroceryList/ (GroceryListView.swift, GroceryListStore.swift, Confetti.swift) and /home/user/mise/Mise/Domain/Services/ListGenerator.swift

Works well: Three things are genuinely right and should not be touched.
The merge itself. `ListGenerator.Group` plus `UnitConverter.combine` is the
hero of the hero screen and it works: one line per canonical item, summed
inside a unit family, both kept across families, optional only when every
recipe says so, and the aisle taken from the table rather than guessed. 625
seed ingredient lines across 65 recipes all resolve, and `tools/resource-lint`
recomputes the arithmetic from the real data rather than trusting a hand-
written number. That is the part worth defending.
The update-in-place write in `GroceryListStore.regenerate()`
(/home/user/mise/Mise/Features/GroceryList/GroceryListStore.swift:124-182).
Keying each row by `StableID.groceryItem` instead of clearing and rebuilding
is the difference between two phones agreeing on one "2 lemons" and both
inventing their own, and the comment at lines 116-123 explains exactly why.
`StableID.groceryItem`'s `tieBreak` argument, and the reason it cannot be
smuggled into the name
(/home/user/mise/Mise/Domain/Services/StableID.swift:71-75), is the kind of
detail that only gets written after it bites once.
The split row (GroceryListView.swift:204-249). Left half ticks, right strip of
at least 72 points opens. That replaced a long press that was invisible and
misfired into a tick, and the fix is correct and is the right size.
Also: nothing in this area touches `nutritionPerServing`, `timesCooked` or
`isCooked`, and nothing here makes macros more expensive to add later. The
list is per grocery item; macros belong to the recipe and the plan. No finding
below is about them.

Biggest thing: Make the fixtures describe the app that ships, and put tests on
GroceryListStore.
The hero screen broke four times in a week and the suite stayed green, because
the suite is testing a different app. Four of the five scenarios in
MiseTests/Fixtures/list_generation.json run with every staple suppressed by a
pantry rule that was switched off two weeks ago: the flagship scenario asserts
a 4-item list where the shipped app produces 14, and nine `expectAbsent`
entries assert that items the app always shows are missing. Seven more tests
exercise `pantryRestock`, which has no caller. That is 9 of 21 ListGenerator
tests describing behaviour the app does not have, cross-checked by a second
implementation of the same dead rule in tools/resource-lint.
Underneath that, every one of this week's bugs lived in the layer with no
tests at all. MiseTests has store tests for Categorise, Pantry and Recipes,
and none for GroceryListStore, and git shows the week's fixes landing almost
entirely in GroceryListStore.swift and GroceryListView.swift. The five tests
that would have caught most of the findings above are small and want nothing
new: regenerate twice and count the rows, tick and regenerate and check the
tick, add by hand and regenerate and check the amount, open the detail sheet
and save it unchanged and check the amount, regenerate with no plan and check
what survives. SeedInstallerTests already builds the in-memory container they
need.
Do that first. It is the difference between finding the next wrong number
before the shop and finding it in the shop.

- **Last week's ticks arrive on this week's list, and one leftover row is enough to cause it** _[breaks the loop / fix / one evening]_
  `ListGenerator.generate` carries the previous list's check marks onto the
  new one whenever the previous list was not 100% ticked.
  /home/user/mise/Mise/Domain/Services/ListGenerator.swift:182 decides this
  with `previousNeedsClearing`, defined at :285-287 as `!previous.isEmpty &&
  previous.allSatisfy(\.isChecked)`. If a single row is left unticked,
  `previous` is handed through intact, and `Group.item(checkedIn:)` at
  :387-390 copies `isChecked` onto any new row whose canonical id matches and
  whose `formatted` string is identical. There is nothing in the comparison
  about which week it is. There is one `GroceryList` per household, updated in
  place forever (StableID.groceryList, :61-63), so "the previous list" means
  "whatever was on screen before", a week ago or a minute ago.
  Evidence: The comment at ListGenerator.swift:160-178 describes this exact
  failure ("plan two dinners, make the list, and every repeated ingredient
  arrives already crossed off. The bread you ran out of reads as bought") and
  the guard written to stop it fires only on an all-ticked list. The test that
  covers it, `testAFinishedListDoesNotCarryItsTicksIntoTheNextShop`
  (/home/user/mise/MiseTests/ListGeneratorTests.swift:350), ticks every row.
  The test immediately after, `testAListStillBeingShoppedKeepsItsTicks`
  (:421), asserts the carry-over is correct. So the suite asserts both halves
  and the real case between them, a shop where one thing was out of stock, is
  untested. Measured: across the five fixture scenarios the shipped app
  produces 41 rows, 25 of them staples (61%), so the list routinely has rows
  nobody will tick. One of them defeats the guard. And because ticked rows are
  hidden by default, the result is a short list that reads as the answer: the
  footer at GroceryListView.swift:267-271 says "11 ticked off, not shown" in
  small grey type under a list of three.
  Fix: Stop inferring "same shop" from the tick state and read it off the
  list. `GroceryList.mealPlanID` already exists
  (/home/user/mise/Mise/Domain/Models/GroceryList.swift:13) and the app never
  writes it: it is only round-tripped by sync (SyncMapper.swift:251, :478).
  Set it in `regenerate()` to the plan being generated from, and clear every
  tick when the plan id differs from the one stored. `generatedAt` is a weaker
  second option. Either way the rule becomes "a new week's plan means a new
  shop" rather than "everything was ticked", and the two existing tests keep
  passing.

- **The suite asserts a 4-item list where the app makes 14, and the one store that keeps breaking has no tests** _[breaks the loop / change / a weekend]_
  Four of the five scenarios in
  /home/user/mise/MiseTests/Fixtures/list_generation.json run with
  `"pantryHave": "allStaples"`, which suppresses all 89 staples. The app
  passes no pantry at all (GroceryListStore.makeGenerator,
  /home/user/mise/Mise/Features/GroceryList/GroceryListStore.swift:395-398).
  So the expected lists in the fixture were computed under a rule that was
  switched off two weeks ago, and the scenarios' `expectAbsent` arrays assert
  the opposite of what ships.
  Evidence: Recomputed both ways with the project's own generator
  (tools/resource-lint/src/list.mjs): "two salmon dinners in one week" expects
  4 items; the shipped app produces 14. "two taco nights" expects 6; the app
  produces 13. "cooking for eight" expects 3; the app produces 7. Only "a
  household that has nothing in yet" (pantryHave []) matches what ships. The
  fixture's `expectAbsent` names 9 items across the scenarios (olive oil,
  garlic, kosher salt, soy sauce, white rice, mayonnaise, panko, eggs, olive
  oil) that the app always puts on the list. The fixture's own note calls this
  "the strongest of the fixture checks" and "where that claim is checked".
  Counting: of 21 tests in ListGeneratorTests.swift, 6 exercise
  `pantryRestock` (:466-533) which has no caller, 1 exercises `pantryHave`
  directly (:505), and the 2 fixture-driven tests (:146, :440) run 4 of 5
  scenarios under the dead configuration. Meanwhile MiseTests holds
  CategoriseStoreTests, PantryStoreTests and RecipesStoreTests and no
  GroceryListStoreTests, so the layer where this week's bugs lived
  (GroceryListStore.swift and GroceryListView.swift, per git: 3608c9a touched
  only those two, 0249326 only the view) has zero tests. The green suite is
  why four bugs were found by noticing a wrong number.
  Fix: Set every scenario's `pantryHave` to `[]`, delete the `expectAbsent`
  entries that name staples, and let `tools/resource-lint` recompute the
  expected lists so the fixture states the list the owner actually gets. Then
  add a GroceryListStoreTests over an in-memory container (SeedInstallerTests
  already builds one) covering the five things that have broken: regenerate
  twice and assert the row count does not change, tick one row and regenerate
  and assert the tick state, add by hand then regenerate and assert the amount
  once, open-and-save the detail sheet unchanged and assert the amount is
  unchanged, regenerate with no plan and assert what happens to the rows.

- **"Make the list" with nothing planned deletes the whole list, on both phones, with no warning** _[breaks the loop / fix / one evening]_
  `GroceryListStore.regenerate()` deletes every row the generator did not
  produce
  (/home/user/mise/Mise/Features/GroceryList/GroceryListStore.swift:180-182),
  and each delete goes through `lists.deleteItem` which writes a sync
  tombstone (SwiftDataRepository.swift:161-164). `planInputs()` returns `[]`
  whenever there is no `MealPlan` whose `weekStartDate` is today's Monday
  (:408-412). The "Make the list" button at
  /home/user/mise/Mise/Features/Plan/PlanView.swift:148-151 has no `.disabled`
  and sits in a `safeAreaInset` at the bottom of the Plan screen, prominent,
  whatever the week holds.
  Evidence: Two routes reach it. First the week boundary:
  `PlanStore.currentWeekStart` is the Monday of the current week
  (PlanStore.swift:33-38) and plans are per week, so from Monday morning the
  previous week's plan no longer matches and `planInputs()` is empty until
  something is planned. Pressing the one button the app exists for on a Monday
  before planning empties the list. Second, directly below "Clear the week":
  its confirmation dialog promises "The grocery list stays as it is until you
  make it again" (PlanView.swift:169) and the Make the list button is the next
  thing under it. Either way every row is deleted, including hand-added items,
  and a tombstone per row syncs the deletion to the wife's phone, where she
  may be standing in the shop. Then the confetti fires over it (see the
  separate finding).
  Fix: Refuse to regenerate from an empty plan rather than emptying the list:
  if `planInputs()` is empty and the list has rows, leave the rows alone and
  say so. Disable the Plan button at 0 meals for the same reason. This also
  closes the junk-empty-list item already in TODO.md.

- **A hand-added "2 lemons" on a row that already has 2 lemons reads "2 + 2"** _[costs the user something / fix / one evening]_
  `IngredientParser` has no spelling that produces `Unit.count`: the table at
  /home/user/mise/Mise/Domain/Services/IngredientParser.swift:47-66 has no
  "count" entry, and grep finds no `unit: .count` assignment anywhere in Mise/
  outside UnitConverter. So anything typed by a person parses to a nil unit.
  The seed recipes carry `"unit": "count"`. `UnitConverter.BucketKey`
  (/home/user/mise/Mise/Domain/Services/UnitConverter.swift:175-189) puts nil
  in its own bucket (family nil, discreteUnit nil) and `.count` in another
  (family .discrete, discreteUnit .count), so `combine` never adds them.
  `format` renders both with no unit name (:158), so the two are
  indistinguishable on screen and still refuse to merge.
  Evidence: 129 of the 625 seed ingredient lines (21%) use `unit: "count"`,
  including lemon, lime and corn tortillas. The Add sheet's own placeholder
  text is "Dish soap, 2 lemons" (GroceryListView.swift:87). Typing it when a
  planned recipe already wants 1 lemon runs `addManual`
  (GroceryListStore.swift:233-234), which does `combine(existing.quantities +
  hand)` = combine([1 count, 2 nil]) = two buckets, and the row reads "1 + 2"
  instead of "3". Same split across sources: all 65 seed recipes use `count`,
  while every imported recipe goes through `IngredientParser.parse`
  (RecipeImporter.swift:162) and gets nil, so one seed recipe and one NYT
  recipe both wanting a lemon in the same week produce "1 + 1".
  Fix: Pick one spelling and normalize at the boundary. Treating `.count` as
  nil in `Quantity`'s initializer, or having `IngredientParser` emit `.count`
  when it read a bare number, collapses both buckets. One of the two, with a
  UnitConverter test asserting combine([1 count, 2 nil]) is a single 3.

- **Opening an item, changing nothing and tapping Done changes its amount** _[costs the user something / fix / a weekend]_
  `GroceryItemDetail.onAppear` prefills the amount field with `item.formatted`
  (/home/user/mise/Mise/Features/GroceryList/GroceryListView.swift:374).
  `GroceryListStore.update` re-parses that string with
  `IngredientParser.parse` and compares (:285-299). The round trip is not
  lossless in two ways, and when it differs the code writes both `quantities`
  and `manualQuantities` (:296-298), so the next regenerate adds the typed
  amount on top of the plan's.
  Evidence: Case one, the 21% of rows carrying `count`: `Quantity(2, .count)`
  formats as "2", parses back as `Quantity(2, nil)`, and `[Quantity(2,nil)] !=
  [Quantity(2,.count)]` so `changed` is true. quantities and manualQuantities
  both become [2 nil]. On the next regenerate the manual-carryover loop at
  ListGenerator.swift:252-258 sees a non-empty `manualQuantities` and calls
  `addManual([2 nil])` onto a group that already holds [2 count], and the row
  reads "2 + 2". Case two, multi-quantity rows: `format` joins with " + "
  (UnitConverter.swift:153), so a row reading "1/2 bunch + 1/4 cup" prefills
  that whole string; `parse` reads a leading quantity and unit only
  (IngredientParser.swift:147-161), returns 0.5 bunch, and the "+ 1/4 cup"
  half is dropped on save. Case three, a deliberate edit: the recipe wants 2
  cups, the shopper types 4 because that is how it is sold, so
  manualQuantities becomes [4 cup]; the next regenerate combines the plan's [2
  cup] with the manual [4 cup] and the row says 6 cups. The comment at
  :296-298 claims the manual half is "what survives the next regeneration";
  what actually survives is plan plus manual.
  Fix: Two separate changes. Stop treating a typed amount as an addition to
  the plan's amount: when `update` writes an amount, that is the shopper
  overriding the row, so the generator should replace the group's quantities
  with it rather than adding to them (an `override` field, or
  `manualQuantities` meaning "instead of" when the row is not manual). And
  make the no-op safe: compare what the user typed against the prefilled
  string before parsing, and skip the write when it has not been edited.

- **Renaming an item either reverts on the next regenerate or splits into two rows** _[costs the user something / fix / one evening]_
  The detail sheet exists partly to fix "a name the parser got wrong"
  (GroceryListView.swift:281-283) and offers a name field at :308.
  `StableID.groceryItem` keys on the canonical item id alone when there is one
  and ignores the name entirely
  (/home/user/mise/Mise/Domain/Services/StableID.swift:76-83).
  Evidence: For a row with a canonical item: the id does not change, so
  `regenerate` finds the row by id and line 153 does `row.displayName =
  item.displayName`, overwriting the rename with the canonical table's name.
  The edit is silently thrown away, after having been synced to the other
  phone. For a row with no canonical item, which is exactly the parser-got-it-
  wrong case the field was added for, the id is derived from the lowercased
  name, so renaming it changes the key. On the next regenerate the recipe's
  group keys on `.unresolved(normalize("dragonfruit powder"))` while the
  carried row keys on `.unresolved(normalize("dragon fruit powder"))`
  (ListGenerator.swift:254-255); `CanonicalMatcher.normalize` only folds case,
  accents and punctuation (CanonicalMatcher.swift:342-348) so the two do not
  collapse. The renamed row falls into `standaloneManual` and the original
  comes back from the recipe: two rows for one ingredient, and the amounts
  counted twice.
  Fix: Either drop the name field from the detail sheet, since an item with a
  canonical match cannot keep a rename and an item without one duplicates, or
  make the rename real: teach the alias to the grocery table the way the aisle
  change already writes through to `canonicalItems`
  (GroceryListStore.swift:306-310), and keep the row keyed on something the
  rename does not move.

- **The warning that explains a short list never appears on the path that makes the list** _[costs the user something / fix / one evening]_
  `mealsWithoutIngredients` is set only inside `regenerate()`
  (/home/user/mise/Mise/Features/GroceryList/GroceryListStore.swift:107) and
  never by `load()` (:80-96). The Plan screen builds its own
  `GroceryListStore` (PlanView.swift:68-77) and calls `regenerate()` on that
  instance (:150); the List screen builds a separate instance
  (GroceryListView.swift:118-125) and renders `store.mealsWithoutIngredients`
  from its own copy (:150-160).
  Evidence: Pressing "Make the list" on the Plan tab regenerates on PlanView's
  store and then switches to the List tab (RootView.swift:32), where a
  different store calls `load()`, which never populates the field. So the "No
  ingredients recorded" section, added on 2026-11-19 in eb0317e precisely so
  that "three recipes planned become one recipe's worth of shopping" would not
  be silent, does not show on the primary route. It shows only if you press
  "Make the list again" from the bottom of the List screen itself. The comment
  at GroceryListStore.swift:45-48 says it is "said out loud, because the
  alternative is a short list and no reason for it". It also survives
  unrelated `load()` calls and vanishes on app relaunch, so when it does show
  its lifetime is arbitrary.
  Fix: Derive it in `load()` rather than remembering it from the last
  regenerate: `load()` already has access to the plan and the recipes, so
  computing "meals on this week's plan whose recipe has no ingredients" there
  makes it correct on every screen, on both stores, and after a relaunch. That
  also removes the only reason the two stores have to share state.

- **The empty-state copy tells the user the pantry removes items from the list** _[costs the user something / fix / one evening]_
  /home/user/mise/Mise/Features/GroceryList/GroceryListView.swift:45: "Plan
  some meals, then tap Make the list. Mise merges what the recipes share,
  leaves out what is already in your pantry, and sorts the rest by aisle."
  Evidence: The pantry has not touched the list in either direction since
  1094d6f (2026-11-19). `makeGenerator()` passes neither `pantryHave` nor
  `pantryRestock` (GroceryListStore.swift:395-398) and the comment immediately
  above it, lines 379-394, says so in detail, naming the pasta dinner that
  came out with no spaghetti on it. This is the first screen a new household
  sees, it is the sentence that sets the expectation "things I have will not
  be listed", and it is the exact belief that cost the dinner. It is also the
  only place in the app that still claims the behaviour.
  Fix: Cut the clause. "Plan some meals, then tap Make the list. Mise merges
  what the recipes share and sorts it by aisle." Also remove the pantry
  mention from the aisle picker footer's sibling copy if it reappears; nothing
  else in the GroceryList folder makes a pantry claim.

- **Both halves of the pantry rule are dead code with 7 tests, 4 fixtures and a second implementation keeping them alive** _[friction / remove / one evening]_
  `ListGenerator.pantryHave` and `ListGenerator.pantryRestock` have no caller
  in the app. The declarations and their long justifications occupy
  /home/user/mise/Mise/Domain/Services/ListGenerator.swift:131-154, the rule-4
  skip is at :198-199, and the restocking loop is at :219-243.
  `GroceryListStore` is still handed a `PantryRepository` it never reads (:22,
  :56, :63), and PlanView passes one too (PlanView.swift:74).
  Evidence: 6 tests exercise `pantryRestock`
  (ListGeneratorTests.swift:456-533, 86 lines) against a parameter nothing
  passes, and `testHavingItBeatsRestockingIt` (:505) exercises both. The
  fixture harness threads `pantryHave` into every scenario (:58-141) and four
  of the five scenarios set it, which is what makes the fixture describe a
  4-item list where the app makes 14. There is a second, independent
  implementation of the same dead rule in tools/resource-
  lint/src/list.mjs:27-32 with six of its own tests using 'allStaples'
  (test/list.test.mjs:66-98). So the suppression rule is now specified twice,
  cross-checked against itself, green, and unreachable. TODO.md already asks
  for this ("both halves should be deleted rather than left looking like
  behaviour"). Leaving it is not free: it is why the fixture lies, and it is
  45 lines of comment in the hero service arguing for behaviour the app
  rejected.
  Fix: Delete the two parameters, the skip, the restocking loop, the 7 tests,
  the `pantryHave` field in the fixture and its harness, and the `have` set in
  list.mjs. Drop the `pantry` dependency from `GroceryListStore`'s initializer
  and from PlanView's construction of it. Keep the reasoning: move the
  paragraph at GroceryListStore.swift:379-394 into DECISIONS.md as the record
  of why rule 4 is off, so deleting the code does not delete the lesson. If
  the pantry is later wanted on the list it will be a different rule written
  against a different question, not this one switched back on.

- **Three more fields the generator computes and nothing can read** _[friction / remove / one evening]_
  `GroceryDraftItem.needsCategorising` and `GroceryDraftItem.isOptional` are
  computed carefully and then dropped on the floor, because `GroceryItem` has
  neither field (/home/user/mise/Mise/Domain/Models/GroceryItem.swift:9-30)
  and `regenerate()` does not try to write them
  (GroceryListStore.swift:150-177). The aisle-walk indirection is similarly
  inert: nothing in Mise/Features writes `preferences.aisleOrder`.
  Evidence: grep for `needsCategorising` finds 14 hits, all inside
  ListGenerator plus two tests; nothing in Mise/Features reads it, so rule 2's
  "flagged for the user to categorise once" is invisible on the list (the
  Categorise screen reaches unmatched ingredients by another route).
  `isOptional` is computed by `Group.everyUseOptional`
  (ListGenerator.swift:348, :377) and tested at :218 and :231, and no grocery
  row ever shows it, so rule 4's "optional ingredients stay, and are marked"
  is half done. For the aisle order: `aisleWalk()`
  (GroceryListStore.swift:403-406) falls back to `Aisle.allCases`, and the
  seeded `aisleOrder` in Mise/Resources/canonical_items.json is byte-for-byte
  the same 18 values in the same order as `Aisle.allCases`, so the preference,
  its sync mapping (SyncMapper.swift:125, :386) and the generator's
  `aisleOrder` parameter all resolve to the declaration order and always will
  until a Settings screen can write it. `mealPlanID` on GroceryList is the
  fourth: never written by the app, only round-tripped by sync.
  Fix: Delete `needsCategorising` and `isOptional` from `GroceryDraftItem` and
  `Group`, and the two tests that assert them, unless a flag on the row is
  wanted now. Leave `aisleOrder` and `mealPlanID` in place but note them as
  the hooks they are: `mealPlanID` is the right fix for the tick carry-over
  above, and `aisleOrder` is the right fix for the next finding. Flagging them
  beats deleting them, because both have a caller waiting.

- **The confetti fires when the list is emptied or the last row is deleted, not only when the shop is finished** _[friction / fix / one evening]_
  /home/user/mise/Mise/Features/GroceryList/GroceryListView.swift:108-115
  triggers on `remainingCount` going from above zero to zero, and nothing
  else. `remainingCount` is recomputed in `show()` as the count of unticked
  rows (GroceryListStore.swift:339), so it reaches zero three ways: the last
  row is ticked, the last unticked row is deleted, or every row is deleted.
  Evidence: The comment at :105-107 says "The last item, not an empty list: a
  week with nothing on it has not been shopped for", and the guard does not
  distinguish them. Swiping away the single remaining row (the `.onDelete` at
  :167-170, or "Remove from the list" in the detail sheet at :347-352) sets
  off 70 falling rectangles. So does pressing "Make the list" with nothing
  planned, which deletes every row (see that finding) and then lands the user
  on the List tab: three seconds of confetti over "No grocery list yet". A
  sync arriving from the other phone also runs `load()` through `onChange(of:
  container.dataVersion)` at :132, so her last tick celebrates on his phone.
  Fix: Trigger on the tick, not on the count. `GroceryListStore.toggle` is the
  only place a shop can finish; have it set a one-shot flag when it just
  ticked the last unticked row, and let the view watch that. Deletes and
  regenerates then cannot reach it. The Confetti view itself is 71 lines,
  self-contained, hit-testing disabled and reduce-motion aware, and is worth
  keeping.

- **The default aisle walk order puts Frozen seventh of eighteen and cannot be changed** _[friction / change / one evening]_
  The order shipped in Mise/Resources/canonical_items.json is produce, meat,
  seafood, deliAndCheese, dairyAndEggs, bakery, frozen, nutButtersAndJams,
  bakingAndSpices, riceGrainsBeans, cannedAndJarred, pastaAndSauces,
  oilsAndCondiments, international, snacks, beverages, household, other. Both
  `ListGenerator.sectioned` (:399-412) and `GroceryListStore.show` (:345-349)
  group by it. Nothing can edit it: SettingsView only reads preferences
  (SettingsView.swift:35-42).
  Evidence: The seeded order is identical to the `Aisle` declaration order in
  Enums.swift:11-28, so the household preference, its sync field and the
  generator's parameter are all no-ops and the walk order is a hard-coded spec
  default, as TODO.md records twice. Measured against the shipped list it is
  also actively wrong for the wife, who is the one shopping: on the salmon
  scenario she walks produce, meat, seafood, deli, dairy, bakery, then
  collects frozen, then walks eleven more aisles of dry goods with it melting.
  Dairy and eggs at fifth and frozen at seventh are the two that matter, and
  both are backwards for a single pass through any supermarket.
  Fix: Do not build a reorder screen yet; that is a settings feature for one
  household and it can wait. Change the seeded default so it walks the way a
  shop walks: produce, bakery, deli and cheese,
  canned/dry/baking/pasta/rice/international/oils/snacks/beverages/nut
  butters, meat, seafood, dairy and eggs, frozen, household, other. It is a
  one-line reordering of the `aisleOrder` array in the seed file, costs
  nothing, and is the only change in this area that the person using the list
  would notice immediately. Note that seeding is idempotent (DECISIONS.md), so
  an existing install keeps the old order unless the seed refresh is handled.

- **The detail sheet fetches all 428 recipes on every keystroke** _[polish / fix / one evening]_
  `GroceryItemDetail` calls `store.meals(for: item)` inline in its body
  (/home/user/mise/Mise/Features/GroceryList/GroceryListView.swift:331), and
  `GroceryListStore.meals(for:)` calls `recipes.all()`
  (GroceryListStore.swift:74), which is an unbounded
  `context.fetch(FetchDescriptor<Recipe>())`
  (SwiftDataRepository.swift:21-23).
  Evidence: Every edit to the Item or Amount TextField re-evaluates the
  sheet's body, so each keystroke fetches every Recipe row, filters it and
  sorts it. The library is 428 recipes carrying photos under
  `.externalStorage`. The repository's own comment (:8-12) says the in-memory
  approach was a Phase 0b choice sized for "297 canonical items" and points at
  TODO.md to revisit it when the library grows; it has grown.
  Fix: Compute the titles once when the sheet appears, in the same `onAppear`
  that already reads name, amount and aisle behind the `hasRead` guard
  (:368-376), and hold them in `@State`. The row's source recipe ids do not
  change while the sheet is open.

- **A list that fails to load presents as "no list yet", under a button that overwrites it** _[polish / fix / one evening]_
  `GroceryListStore.load()`'s catch sets `sections = []` and a `problem`
  string
  (/home/user/mise/Mise/Features/GroceryList/GroceryListStore.swift:92-95) but
  leaves `hasList`, `remainingCount` and `completedCount` at whatever they
  were. `problem` is only rendered inside `list(_:)`
  (GroceryListView.swift:140-144), which is the branch that requires non-empty
  sections.
  Evidence: So on a failed read the view falls through to the "No grocery list
  yet" state at :42-49, the error text is never shown, and the only action
  offered is "Make the list", which regenerates and deletes rows the store
  could not read. The nil-list branch of `load()` (:82-89) also returns
  without clearing `problem` or `mealsWithoutIngredients`, so a stale error or
  a stale "No ingredients recorded" warning can outlive the condition that
  produced it.
  Fix: Render `problem` above the Group rather than inside `list(_:)`, and
  have the catch and the nil-list branch reset the same set of fields so the
  three states (no list, empty list, could not read) cannot be confused for
  one another. Suppress the "Make the list" button while `problem` is set.

### The Plan tab (/home/user/mise/Mise/Features/Plan/): adding and removing meals, per-meal servings, "Make the list", clearing the week, and what "the week" is

Works well: Three things here are genuinely right and should not be touched.
**Per-meal servings.** `PlannedMeal.servings` with a per-row Stepper
(PlanView.swift:117-125) instead of one household number is the correct call,
is explicitly the Mealime complaint it was built to answer, and is the only
input the grocery list actually needs from the Plan tab. The 1...12 range
covers a household of four with guests and never needs a keyboard.
**No day, no slot, no calendar grid.** A week of 3-5 unscheduled dinners is
the honest model of how this household eats, and the Plan tab is one
scrollable list of pictures with a stepper and a button. At 6pm, tired, that
is exactly the right amount of screen. The brief's question "does anybody ever
know which day a meal is for" has an answer and the answer is "no, and that is
fine" - the gap is the *week*, not the day (finding 5).
**The thumbnail-per-row decision.** The comment at PlanView.swift:101-103
("five titles in a column are five titles; five pictures are a week") is right
and the screen reads at a glance because of it.
**`StableID.mealPlan` and the two closures in RootView.** Deriving the plan id
so two phones compute the same one (StableID.swift:49-57) and landing the user
on the List tab after "Make the list" (RootView.swift:31-32) are both load-
bearing and both correct.
Also: `remove`'s snapshot-before-mutate at PlanView.swift:130-135 and the
"does not dedupe" choice at PlanStore.swift:62-63 are both deliberate and both
right.

Biggest thing: Delete the week. The plan's identity is "the Monday of the week
the clock is in" (PlanStore.swift:33-38), and that single fact is the root of
findings 1, 2, 5 and 6. The grocery list already has no week -
`StableID.groceryList(householdID:)` is keyed on the household alone - and
nobody has ever complained about it. Make the plan the same shape: one plan
per household, which holds what you are eating next, and clears when you clear
it. That is a removal, not an addition: it deletes `currentWeekStart`, deletes
the `weekStartDate` lookup from two files, deletes `weekStartsOn`, and deletes
the Monday-morning disappearance, the Sunday-evening trap and the list-wipe
all at once, without adding a date picker, a calendar strip or a week
navigator.

- **The plan disappears at Monday 00:00, and Sunday evening planning goes into the week that is ending** _[breaks the loop / change / a weekend]_
  `PlanStore.currentWeekStart` (PlanStore.swift:33-38) returns the Monday of
  whatever week the clock is in right now. `currentPlan()`
  (PlanStore.swift:125-139) looks for a plan whose `weekStartDate` is that
  same day and, finding none, silently creates a new empty one. So the plan's
  identity is a function of the current instant, and at Monday 00:00 the Plan
  tab goes from five dinners to the "No meals planned" empty state with no
  notice, no record and no way back: there is no UI anywhere in the app that
  can reach a past week's plan, edit it, or delete it. The meals are still in
  SwiftData and still syncing, just unreachable.
  The worse case is the ordinary one. The owner opens the app at 6pm to decide
  what to eat. If he does that on a Sunday evening - the single most likely
  evening to plan a week - the meals attach to the week that started six days
  ago and ends in six hours. Monday morning the week is empty. He plans twice
  and the grocery list he made on Sunday now corresponds to a plan the app
  says does not exist.
  Evidence: `calendar.firstWeekday = 2` is hardcoded at PlanStore.swift:35.
  `HouseholdPreferences.weekStartsOn` exists (HouseholdPreferences.swift:21),
  defaults to 2, is pushed and pulled by sync (SyncMapper.swift:124 and :385)
  and is read by nothing: `grep -rn weekStartsOn --include=*.swift` returns 3
  hits, all in the model and the mapper. The model comment at
  MealPlan.swift:14 says "The household can move the start day" and that is
  false - there is no control for it in SettingsView and no reader for it
  anywhere. Meanwhile `units` defaults to `.us` (SeedInstaller.swift:102), and
  a US phone's `Calendar.current.firstWeekday` is 1, Sunday - so the app's
  week and the owner's own calendar disagree about which week Sunday evening
  is in.
  Nothing cleans up: `plans.delete(_:)` is called in exactly one place in the
  whole app, DuplicateReconciler.swift:113, and only for stray duplicates. So
  one MealPlan row accumulates per week forever, locally and in
  `mise_records`. At ~11 weeks of use that is ~11 rows; `plans.all()` is a
  full-table fetch with an in-memory filter (SwiftDataRepository.swift:21-23)
  and it is the hottest query in the app.
  And this was never decided. DECISIONS.md is 1,363 lines; `grep -in week
  DECISIONS.md` returns 5 hits and not one is about the week boundary or
  rollover. The Monday default came from the spec's section 4 and has never
  been examined against the way the app is actually used.
  Fix: Drop the week. Key the plan on the household alone, exactly as the
  grocery list already is (`StableID.groceryList(householdID:)`,
  StableID.swift:61-63): one plan, which holds what you are eating next and
  clears when you clear it or when you decide it is done. That deletes
  `currentWeekStart`, the duplicated `isDate(inSameDayAs:)` predicate in both
  PlanStore.swift:127 and GroceryListStore.swift:410, `weekStartsOn`, and the
  Monday disappearance.
  Two costs to state honestly. (a) The derived plan id changes, which
  CLAUDE.md warns is exactly the thing that changes which rows two phones
  agree about - so both phones must ship this together, and
  `DuplicateReconciler.mergePlans` (which currently groups by week,
  DuplicateReconciler.swift:55) needs a one-time pass that moves the meals of
  every existing plan into the household plan. The machinery for that already
  exists in that function. (b) Any future per-week rollup, macros included,
  needs weeks to be addressable. Today they are not addressable either, they
  are just silently lost, so this is not a regression - but if weeks are
  wanted later, the thing to add then is a plan the user can name or archive,
  not a clock.
  If the week stays, the minimum fix is: never show an empty plan when a
  recent non-empty one exists, and roll forward rather than reset - within
  some days of the week's end, plan the next week. That is more machinery for
  a worse answer.

- **"Make the list again" with no current plan empties the list and tombstones the rows to the other phone** _[costs the user something / fix / one evening]_
  `GroceryListView.swift:176-181` shows "Make the list again" unconditionally
  whenever a list exists, with no confirmation. It calls
  `GroceryListStore.regenerate()` (GroceryListStore.swift:100), which calls
  `planInputs()` (GroceryListStore.swift:408-412). `planInputs` returns `[]`
  when no plan matches the current week - which, per finding 1, is the state
  of the app every Monday morning until somebody re-plans.
  With an empty plan, `ListGenerator.generate` carries over only the manual
  items (ListGenerator.swift:252-266) and every recipe-derived row falls out
  of `kept`. GroceryListStore.swift:180-182 then deletes all of them through
  `lists.deleteItem`, which writes a Deletion tombstone per row
  (SwiftDataRepository.swift:41-43, :55+). A tombstone is not an absence, it
  is a decision: the wife's phone reads it as "this was taken off the list"
  and removes her copy. She shops from the list and does not plan, so she has
  no way to know why the list emptied.
  Evidence: The whole chain is unguarded. `regenerate()` has no check for an
  empty plan; it is also reachable from the empty-state button at
  GroceryListView.swift:47. The only place the app refuses to offer a
  regenerate is the finished-shop state (GroceryListView.swift:27-30), whose
  comment shows the author already understood this class of harm: "offering
  'Make the list' to somebody who has just finished the shop would throw away
  what they did." The same reasoning applies here and was not applied.
  The Plan tab's own "Make the list" button cannot reach this state - it only
  renders inside `week(store)`, which only renders when
  `!store.entries.isEmpty` (PlanView.swift:21). So the dangerous path is the
  List tab's, which is the tab the non-planning shopper lives in.
  This is also the fifth bug in the list screen in a week that is invisible on
  the screen: nothing about the button, the footer or the rows says the plan
  is empty.
  Fix: Refuse the regenerate instead of performing it: if the plan has no
  meals, do not wipe. Either hide "Make the list again" when the plan is
  empty, or have `regenerate()` return early with a sentence saying "There are
  no meals planned, so there is nothing to make the list from. The list is
  unchanged." One early return in `regenerate()` before the delete loop covers
  both entry points. This is worth doing whatever happens to finding 1,
  because an empty plan is also just "I cleared the week" - and clearing the
  week says, in its own confirmation dialog (PlanView.swift:170), "The grocery
  list stays as it is until you make it again," which this path contradicts.

- **`PlanStore.add` attaches a meal on both sides and never registers it, both of which the codebase's own comments say are bugs** _[costs the user something / fix / one evening]_
  PlanStore.swift:64-73 builds a `PlannedMeal`, then does two things the rest
  of the codebase documents as wrong:
  ```swift
  meal.plan = plan
  plan.entries.append(meal)
  ```
  It sets both sides of the relationship, and it never calls
  `plans.insertEntry(meal)`.
  `DuplicateReconciler.swift:95-100`, written after an actual debugging
  session, does the opposite and says why: "Registered before it is attached,
  and attached on one side only. The inverse maintains itself, and setting
  both sides by hand puts the same meal in the plan twice." And
  `Repositories.swift:101-104` says of `insertEntry`: "A meal built by a
  caller rather than by a fetch has to be registered before it is saved.
  Attaching it to a plan is not enough: the store crashes partway through the
  save rather than refusing it, which costs an afternoon to read."
  If the reconciler's comment is right, a freshly added meal is in
  `plan.entries` twice until the relationship is reconciled. `load()` runs
  immediately after `save()` in the same runloop (PlanStore.swift:73-74) and
  reads `plan.orderedEntries` (MealPlan.swift:35), so the Plan tab would show
  the meal twice and the footer would say "2 meals". Worse,
  `GroceryListStore.planInputs()` reads the same `plan.orderedEntries`
  (GroceryListStore.swift:415) - so a doubled entry doubles that recipe's
  contribution to every merged quantity on the grocery list. That is precisely
  the failure shape the owner has been hitting: a wrong number, found by
  noticing the number and not by looking at the screen.
  Evidence: `grep -rn "insertEntry" --include=*.swift` returns 5 hits. The
  only caller is DuplicateReconciler.swift:99. `PlanStore.add`, the one place
  in the app where a user creates a meal, is not among them.
  The both-sides pattern is in six places (SyncMapper.swift:469-470 and
  :528-529, RecipeImporter.swift:183-184, GroceryListStore.swift:175-176 and
  :258-259, PlanStore.swift:70-71) and the one-side pattern in one
  (DuplicateReconciler.swift:100). Two of the six are in the grocery list
  screen, which is where the four bugs of the past week were. So either the
  reconciler's comment is wrong and should be corrected, or there are latent
  doubled rows on the quantity path in two features. Nobody has resolved
  which, and nothing would catch it: there is no `PlanStoreTests.swift` and no
  `GroceryListStoreTests.swift`. `ls MiseTests/` shows 16 test files covering
  the pure services, the seed, sync, the pantry store and the recipes store.
  The Plan tab - the entry point of the whole loop - has zero tests, and so
  does the list store.
  I cannot run this (no Swift toolchain in a cloud session, per CLAUDE.md), so
  I am reporting it as unresolved rather than confirmed. Resolving it is one
  test.
  Fix: Write the one test first, because the answer is worth more than the
  fix: add a meal through a real `PlanStore` against an in-memory container
  and assert `plan.orderedEntries.count == 1` and `store.entries.count == 1`
  immediately after `add` returns. Then either (a) if it is 2, drop
  `plan.entries.append(meal)` from PlanStore.swift:71 and audit the other five
  sites the same way, or (b) if it is 1, correct the comment at
  DuplicateReconciler.swift:95-98 so the next reader is not misled. Either way
  add `plans.insertEntry(meal)` before line 70, since the repository's own
  documentation says the save can crash without it and it costs one line.
  While that file is open it is the natural place to add the three tests the
  Plan tab has never had: add, remove, and "the servings I set are the
  servings the list scales by."

- **The Recipes tab says "added to this week" whether or not the add worked** _[costs the user something / fix / one evening]_
  RecipesView.swift:382-390:
  ```swift
  plan?.add(recipe, servings: servings)
  justAdded = recipe.title
  ```
  `PlanStore.add` swallows every failure into `self.problem`
  (PlanStore.swift:75-77) and returns normally. `RecipesView` never reads
  `plan?.problem` - `grep -n problem Mise/Features/Recipes/RecipesView.swift`
  finds nothing from that store. So the toast "<title> added to this week" at
  RecipesView.swift:129-137 fires unconditionally, two seconds of confirmation
  for something that may not have happened.
  This is the only way to add a meal in the app: PlanView's own "Add a meal"
  button is a tab switch (PlanView.swift:44-49, `onBrowseRecipes`), not an
  add. So the one write that starts the loop reports success it has not
  checked.
  Evidence: `PlanStore.add` has exactly one failure mode today,
  `PlanError.noHousehold` (PlanStore.swift:141-146, :152-156), whose message
  is "Mise has not finished setting up. Close the app and open it again" - a
  message the user would need to see and never will. It also cannot show a
  save failure, which is the realistic one: if the documented crash-or-refuse
  in finding 3 ever becomes a thrown error rather than a crash, the user is
  told the meal was added and the week is unchanged.
  Note also that `RecipesView` builds a second `PlanStore`
  (RecipesView.swift:49-53) and never calls `load()` on it, so its `entries`
  and `problem` are permanently empty and nothing on that screen could display
  them.
  Fix: Make `add` report. Return a `Bool`, or have the caller check
  `plan?.problem`, and only set `justAdded` on success; show the problem
  otherwise. Four lines. This is the same class as the four list bugs: the
  screen said one thing and the data said another, and the only detector was
  the owner noticing.

- **The Plan tab never says which week it is planning** _[friction / add / one evening]_
  The screen is titled "This week" (PlanView.swift:34) and that is the only
  temporal information anywhere on it. No dates, no range, no "week of". The
  empty state (PlanView.swift:24-31) says "No meals planned" and offers
  "Browse recipes."
  So on Monday morning, in the exact state finding 1 produces, the screen is
  indistinguishable from a first launch. There is nothing for the owner to
  read that would tell him five dinners just rolled off the end of a week, and
  nothing for him to read on Sunday evening that would tell him the week he is
  filling ends in six hours. The List tab does better: its footer says "Made 3
  days ago" (GroceryListView.swift:255-261), which is currently the app's only
  hint that the plan and the list might be about different weeks.
  Evidence: `grep -n "weekStartDate\|DateFormatter\|formatted"
  Mise/Features/Plan/PlanView.swift` returns nothing. `plan.weekStartDate` is
  read in exactly three places in the app (PlanStore.swift:127,
  GroceryListStore.swift:410, DuplicateReconciler.swift:55-59) and displayed
  in zero.
  This is the other half of the brief's question. "Which day is a meal for" is
  deliberately unanswered and should stay that way - a week of unscheduled
  dinners is the right model and `date`/`slot` should go (finding 6). But
  "which week am I looking at" is not a design choice, it is an omission, and
  it is what makes finding 1 silent instead of merely annoying.
  Fix: If the week survives, put the date range under the title: "Mon 1 Dec to
  Sun 7 Dec" as a navigation subtitle, and make the empty state say which week
  is empty rather than just "No meals planned." Six lines, no new screen, no
  new control. If the week is deleted per the biggest-thing recommendation,
  this finding mostly dissolves: the title becomes "Next up" or stays "This
  week" and there is no longer a second week it could be confused with. Do not
  build a calendar strip - PlanView.swift:6-7 still promises one and it should
  be struck from the comment rather than built.

- **Four fields on the plan path are written by nothing, read by nothing, and synced on every record** _[friction / remove / one evening]_
  On `PlannedMeal`: `date` (PlannedMeal.swift:14) and `slot`
  (PlannedMeal.swift:15). Nothing in the app ever sets either. Every meal is
  created with `date: nil` and `slot: .dinner` and stays that way; the only
  writers are the sync mapper reading them back (SyncMapper.swift:444-448,
  :460-466) and `DuplicateReconciler` copying them
  (DuplicateReconciler.swift:89-90). `MealSlot` has four cases
  (Enums.swift:116-121); one is reachable.
  On `HouseholdPreferences`: `weekStartsOn` (HouseholdPreferences.swift:21),
  covered in finding 1, and `maxWeeknightMinutes`
  (HouseholdPreferences.swift:19), whose doc comment says "Used by 'Fill my
  week' to keep weeknight suggestions quick" - a feature that does not exist
  and is promised in a second place at PlanView.swift:7.
  These are not harmless. `PlannedMeal.date` and `slot` are the entire content
  of `DuplicateReconciler`'s dedupe key (DuplicateReconciler.swift:48-49):
  `recipeID|slot|date`. Because both are constant, that key degenerates to
  `recipeID` for 100% of real meals - which means any merge pass collapses two
  deliberate copies of the same dinner into one, directly contradicting
  PlanStore.swift:62-63, "Adding the same dinner twice is a real thing people
  do, so this does not dedupe."
  Evidence: `grep -rn "\.slot\b" --include=*.swift Mise/` returns 6 hits: the
  model, the mapper twice, the reconciler twice, and the enum. No feature
  folder appears. Same for `.date` on `PlannedMeal`. `weekStartsOn`: 3 hits,
  model and mapper. `maxWeeknightMinutes`: 4 hits, model, mapper twice,
  SettingsView does not even display it.
  SettingsView shows `menuType`, `restrictions`, `defaultServings` and `units`
  as read-only rows with a footer saying changing them is "still to come"
  (SettingsView.swift:36-47). `weekStartsOn` and `maxWeeknightMinutes` are not
  shown at all, so they are not even honest placeholders.
  Removal is cheap on the wire, which is the thing that usually makes this
  expensive. `mise_records` stores a generic `fields jsonb` bag
  (supabase/schema.sql:39-50), so no migration is needed, and the apply side
  already tolerates missing keys: `existing.slot = record.enumeration("slot")
  ?? existing.slot` (SyncMapper.swift:444). ANDROID.md:90 names enum raw
  values as load-bearing, so dropping a case from `MealSlot` would be a
  coordination item; dropping the field is not.
  Fix: Delete `PlannedMeal.date`, `PlannedMeal.slot`,
  `HouseholdPreferences.weekStartsOn` and
  `HouseholdPreferences.maxWeeknightMinutes` from the models and the mapper,
  and reduce `MealSlot` to nothing (or leave the enum unused if the Android
  client reads the string). Then `DuplicateReconciler.key` has to become
  something honest - position, or the meal's own id - and the choice is forced
  into the open instead of hiding behind two constants. Strike the "calendar
  strip and 'Fill my week' are still to come" promise from PlanView.swift:6-7
  and the "household can move the start day" claim from MealPlan.swift:14.
  `isCooked` belongs in the same sweep but is already a known standing fact,
  so it is listed here only for completeness.

- **Every serving increment and every plus tap refetches the whole 428-recipe library on the main actor** _[friction / fix / one evening]_
  `PlanStore.load()` (PlanStore.swift:40-54) does two full-table fetches:
  `currentPlan()` -> `plans.all()`, then `recipes.all()`, and builds a
  dictionary of the entire library. `setServings` calls `load()` on every
  change (PlanStore.swift:100-101), and a SwiftUI `Stepper` auto-repeats while
  held, so taking one meal from 4 servings to 8 is four saves and eight full-
  table fetches. `add` and `remove` call it too, and `remove` is called once
  per row in the delete loop (PlanView.swift:133-134).
  `SwiftDataRepository.all()` is `context.fetch(FetchDescriptor<Entity>())`
  with no predicate and no limit (SwiftDataRepository.swift:21-23), and
  `find(id:)` is `all().first { ... }` - an in-memory scan. The class comment
  (SwiftDataRepository.swift:8-12) says this is a deliberate Phase 0b choice
  because "the largest table is 297 canonical items" and points at TODO.md "to
  revisit it when the library grows." The library grew: CLAUDE.md says 428
  recipes, against 65 in `Mise/Resources/seed_recipes.json`.
  Evidence: `load()` needs one thing from the library: the title and thumbnail
  of the 3-5 recipes actually planned. It fetches 428 to get them, every time,
  on `@MainActor`.
  The waste is worse on the Recipes tab, which builds its own `PlanStore`
  (RecipesView.swift:49-53), never calls `load()` on it, and never displays
  its `entries` - yet `PlanStore.add` ends with `load()` (PlanStore.swift:74),
  so every plus tap in the library pays for a 428-row fetch plus a MealPlan
  fetch whose result is immediately discarded.
  This is also the field that makes the grocery list wrong when it is wrong:
  `servings` is what `ListGenerator` scales every quantity by. The one control
  on the Plan tab that feeds the hero feature is the one that costs the most
  per tap.
  Fix: Two independent cheap wins. (1) In `setServings`, do not call `load()`:
  the `@Model` object is already the one the view is bound to, so saving is
  enough and the stepper updates itself. (2) Give `PlanStore` a way to resolve
  a handful of recipes by id instead of fetching the library -
  `RecipeRepository.find(ids:)` with a predicate, or just keep the dictionary
  across loads. Separately, either call `load()` on the Recipes tab's
  `PlanStore` or stop `add` from calling it, since today it is pure cost. None
  of this is a rewrite of the repository layer; it is the narrow version of
  what TODO.md already says to revisit.

- **Two phones can show the same week in different orders, and `orderedEntries` is not a stable sort** _[polish / fix / one evening]_
  `PlanStore.add` computes `position: (plan.entries.map(\.position).max() ??
  -1) + 1` (PlanStore.swift:66) from whatever that phone currently holds. Two
  phones that each add a meal before syncing both compute the same next
  position, so after the sync two meals share one position.
  `MealPlan.orderedEntries` is `entries.sorted { $0.position < $1.position }`
  (MealPlan.swift:35), and Swift's `sorted` is not guaranteed stable, so equal
  positions can order differently on each phone and even between two loads on
  the same phone.
  `remove` never renumbers either (PlanStore.swift:80-91), so positions go
  0,1,3 after a delete - harmless on its own, but it means `max()+1` is the
  only thing keeping them unique and it is per-device.
  Evidence: The visible effect on the Plan tab is cosmetic. The effect
  downstream is not quite: `GroceryListStore.planInputs()` iterates
  `plan.orderedEntries` (GroceryListStore.swift:415), and the generator's
  output order determines both each grocery row's `position`
  (GroceryListStore.swift:127) and the `tieBreak` loop that derives its id
  (GroceryListStore.swift:134-147). Two phones that disagree about meal order
  can therefore push different positions for the same grocery row, which is a
  row that flaps between the two devices rather than settling.
  The doubling question in finding 3 makes this harder to reason about, which
  is a reason to settle that one first.
  Fix: Make the sort total: `sorted { ($0.position, $0.createdAt,
  $0.id.uuidString) < ... }`, or sort on `createdAt` and drop `position`
  entirely, since nothing on the Plan tab lets the user reorder meals anyway -
  there is no `.onMove` in PlanView.swift and no Edit button. Dropping
  `position` from `PlannedMeal` is the smaller app and worth considering in
  the same sweep as finding 6.

- **"Clear the week" is a destructive button for something the clock already does** _[polish / remove / one evening]_
  PlanView.swift:140-146 puts a permanent destructive "Clear the week" row
  below the meals, with a confirmation dialog (PlanView.swift:162-171) and a
  piece of view state (`isConfirmingClear`) behind it. `PlanStore.clear()`
  (PlanStore.swift:107-119) exists only to serve it.
  Its whole value is "I changed my mind about all three to five of these at
  once." Swipe-to-delete already removes a meal and is right there
  (PlanView.swift:130-135), and the week currently empties itself every Monday
  whether you ask or not (finding 1).
  Evidence: 3-5 meals means "clear the week" saves at most four swipes, once
  in a while, in exchange for a destructive control that is on screen every
  time the Plan tab is open and a confirmation dialog the user has to read.
  Its message - "The grocery list stays as it is until you make it again"
  (PlanView.swift:170) - is also the sentence that finding 2 contradicts, so
  the control is carrying an explanation of a behaviour the app does not
  reliably have.
  Fix: This one is a judgement call and the cheapest finding here, so it is
  listed last. If the week stops rolling over by itself (the biggest-thing
  recommendation), `clear()` becomes the *only* way to start a new week and
  should stay - probably promoted out of the scroll into the toolbar or
  renamed "Start a new week." If the week keeps rolling over, delete the
  button, the dialog, the `isConfirmingClear` state and `PlanStore.clear()`,
  and let swipe-to-delete be the only way to remove a meal. Decide it after
  finding 1, not before.

### The Recipes tab and recipe detail: /home/user/mise/Mise/Features/Recipes/ (browsing, standbys-first default, search ranking, filter sheet, favourites, serving correction, add by link)

Works well: Three things here are genuinely right and should not be touched.
The narrowing-down architecture. The comment at RecipesView.swift:174-191 is
the best piece of design reasoning in the repository: three attempts at chips
were all the same mistake, and the answer, two pills plus one line that says
what you are looking at and why, is correct for 421 recipes. The count-and-
reason-on-one-line decision ("19 of 447" plus the summary) is the thing that
would otherwise take three taps to discover.
The honest footer on the recipe screen (RecipeDetailView.swift:158-175).
"Scaled from 4 to 7. The method still describes 4", plus a button to say the
amounts were never for 4, is exactly right for a library where 159 of 213
Mealime recipes arrived with a guessed serving count. Separating "cooking for
N" (a view) from "the amounts are not for N" (a correction that leaves every
quantity as written) is the single best decision in this area and
DECISIONS.md:1009 defends it properly.
The refusal to scrape a page when there is no JSON-LD
(RecipeWebImporter.swift:6-12), and the preview-before-save principle it goes
with. "No recipe on that page" instead of a plausible wrong answer is the
right trade, and it is the discipline that keeps 421 recipes from carrying
navigation text.
Also worth keeping: the search relevance tiers (title 10, title-prefix 7, tag
4, summary 2, ingredient 1) are well chosen, and the thumbnail placeholder (a
coloured tile with the initial, steady per title) is the right answer to a
library where no picture is the common case.

Biggest thing: Show, on the paste-a-link preview, what each ingredient line
actually resolved to. The importer already works it out and then throws it
away (AddByLinkStore.swift:78-79 builds a RecipeImporter.Report, hands it to
build(), and never reads it). This is the one screen in this area that decides
whether the grocery list will be right, and it currently shows raw text, which
is the one part of a line that is never wrong. Four list bugs in a week were
found by noticing a wrong number; this is the cheapest place in the app to
make the wrong number visible before it reaches the list.

- **Paste a link shows the words it read, not the numbers it parsed, and discards the report that would say** _[costs the user something / change / one evening]_
  AddByLinkView.swift:118-122 lists recipe.ingredientLines as plain text under
  "Ingredients, 14". That is the one part of a line that cannot be wrong. What
  can be wrong is what the parser read out of it and what the matcher resolved
  it to, and the screen shows neither. AddByLinkStore.swift:78-79 creates a
  RecipeImporter.Report, passes it into importer.build(...), and never reads a
  field of it before the sheet dismisses.
  Evidence: RecipeImporter.swift:162-169 fills in ingredientsNeedingReview
  (every line the parser rated below high confidence) and unmatchedIngredients
  (every name that resolved to no canonical item) for each line as it builds.
  SettingsView.swift:174-181 displays both of those for a file import, with a
  link straight into CategoriseView. The paste-a-link path, which is the one
  the owner used most in Mealime (DECISIONS.md:1050), displays neither. The
  error rate is not hypothetical: the parser's own fixture set of 66 real
  lines (MiseTests/Fixtures/ingredient_parsing.json) rates 20 of them below
  high confidence (16 medium, 4 low), the matcher fixture has 4 of 40 cases
  resolving to no item, and CategoriseStore.swift:6-9 records that the owner's
  library still holds 52 names that resolve to nothing. An unmatched line
  lands in aisle other and does not merge, so two recipes wanting the same
  thing become two rows with un-added quantities.
  Fix: In the Found section, render each line as the parser sees it: the
  quantity and unit it read, the name it extracted, and the canonical item it
  matched, with unmatched lines marked plainly ("will not merge with
  anything"). Nothing new in the model is needed; call IngredientParser.parse
  and CanonicalMatcher.match in the preview, which is what build() does
  anyway. Then show report.ingredientsNeedingReview and
  report.unmatchedIngredients.count after the save, the same two rows Settings
  already shows. While you are there, put the same marker on
  RecipeDetailView's ingredient rows, so a recipe that will produce a wrong
  list says so on the screen you are already looking at.

- **Pasting a link a second time deletes the recipe with tombstones, the one pattern ImportStore was fixed to avoid** _[costs the user something / fix / one evening]_
  AddByLinkStore.swift:71-76. When the url is already in the library it calls
  recipes.deleteIngredient on every ingredient, recipes.deleteStep on every
  step, and recipes.delete on the recipe, then saves, then inserts a rebuilt
  recipe with the same derived ids. Each of those three methods records a
  Deletion (SwiftDataRepository.swift:41-44, :56-65, :109-118).
  ImportStore.swift:146 does the identical job with recipes.replace(old)
  (SwiftDataRepository.swift:87-91), which deletes the same rows and
  deliberately records nothing, and the comment above it at
  ImportStore.swift:139-156 spells out why. Two routes into the store, two
  different answers, and the add-by-link one is the one that was already
  proved wrong.
  Evidence: SyncEngine.swift:54-58 records what this cost once already: "a re-
  import recorded a deletion for every recipe it replaced. The tombstones
  blocked the replacements at the server, so 26 recipes existed on one phone
  and nowhere else." SyncEngine.swift:215-223 records the bigger version: 190
  recipes sat on a phone for a week, refused at every push by the tombstone
  guard, with every sync reporting success. Today the re-paste survives only
  on a timing accident: schema.sql:258-270 refuses a record where d.deleted_at
  >= i.updated_at, and the rebuild stamps .now a few milliseconds after the
  tombstone. A 14-ingredient, 8-step recipe writes 23 tombstone rows per re-
  paste, mise_deletions is never pruned, and every one of them is re-evaluated
  by that correlated subquery on every later push. Two further losses are
  certain rather than conditional: RecipeImporter.build (:141-159) sets tags,
  isFavorite and baseServings from the page, so the standby tag, the heart and
  a corrected serving count, which are the only three things a user can edit
  on a recipe, are silently reset; and the delete is committed at line 75
  before the replacement is built, so any failure after that point leaves the
  library one recipe short while a PlannedMeal still holds its id.
  Fix: Use recipes.replace(existing), not delete. Before inserting, carry
  tags, isFavorite, baseServings and notes over from the row being replaced,
  since the page cannot know them. A test that pastes the same link twice and
  asserts the standby tag and the corrected serving count survive is worth
  more than the fix.

- **Seeded recipes are the only seeded records that do not claim epoch 0, so a reinstall can overwrite the other phone's edits** _[costs the user something / fix / one evening]_
  SeedInstaller.swift:216-229 builds the Recipe with no createdAt or
  updatedAt, so both fall to the init defaults of .now (Recipe.swift:76-77).
  The same is true of the ingredients it builds at :248-259 and the steps at
  :271-283. Every other seeded record passes Self.seededAt, which is
  Date(timeIntervalSince1970: 0) (SeedInstaller.swift:78): the canonical items
  at :191-192, and the rows at :93, :104, :120 and :342.
  Evidence: RECIPES.md states as a property of the system: "Seeded records
  claim updatedAt of epoch 0, the weakest possible claim, so anything anybody
  has actually edited always wins over a seeded default." That is false for 65
  recipes, 625 seed ingredients and 347 seed steps, which is every seed record
  that is not a canonical item. SeedInstaller runs on every launch, so a phone
  that is reinstalled, or the second household's phone on a build that adds a
  recipe, re-creates those rows stamped now and pushes them;
  schema.sql:272-278 keeps the newest, so the fresh seed defaults win over an
  edit made months earlier. The three editable things in this area all live in
  fields the seed writes: tags (the standby flag), isFavorite and
  baseServings. 20 of the 65 seed recipes are the standbys, which is exactly
  the set most likely to have been edited.
  Fix: Pass createdAt: Self.seededAt, updatedAt: Self.seededAt to the Recipe,
  Ingredient and RecipeStep built in installRecipes, matching the canonical
  items two functions above. Note that a device whose sentUpTo watermark is
  already set will never push epoch-0 rows, so this needs the sharedSetVersion
  bump at SyncEngine.swift:63 in the same change, which is the mechanism
  already built for exactly this.

- **Every keystroke in the search field tokenizes the whole library's ingredients, twice** _[friction / fix / one evening]_
  RecipesStore.swift:262-266. relevance() builds token arrays for the title,
  every tag, the summary and every ingredient name before it looks at a single
  term, so the ingredient work happens even for a recipe that fails on the
  first term and returns 0 at line 276, and even when the title already
  matched. On top of that, visible is computed twice per body pass: once at
  RecipesView.swift:65 for the count line, and again inside sections at
  RecipesStore.swift:93.
  Evidence: 428 recipes. The seed averages 9.6 ingredients each (625 across
  65), and Repositories.swift:43-45 puts the real figure at "428 recipes and
  eight thousand ingredients and steps". So one keystroke lowercases and
  splits on the order of 4,000 ingredient names, twice, on the main actor, and
  faults every Ingredient row out of SwiftData to do it. Recipe.swift:28-31
  stores dishTypes rather than computing them for precisely this reason:
  "filtering reruns on every keystroke and reclassifying 427 recipes each time
  would be felt." This is more work per keystroke than the classifier that
  decision was written to avoid.
  Fix: Build a per-recipe token set once in load() and keep it beside items;
  the library only changes on load, a sync or an edit, all of which already
  call load(). Short of that: test the title first and reach for
  recipe.ingredients only when a term has not been found anywhere cheaper, and
  compute sections once in library() and pass the count down instead of asking
  for visible again.

- **Tier labels and tier ordering leak onto recipes that are not standbys** _[friction / fix / one evening]_
  RecipesStore.tier(of:) (:67-71) answers for any recipe carrying assemble,
  pantry, make ahead or prep, whether or not it is a standby, and
  RecipesView.swift:166-171 prints it on every row in both sections. Worse,
  when anything is filtered or searched the .standbysFirst order
  (RecipesStore.swift:301-311) ranks by tierIndex, so those recipes sort above
  the entire rest of the library. tier() also returns the first matching tag
  in array order rather than the strongest tier, so a recipe tagged both prep
  and assemble gets whichever the import happened to write first.
  Evidence: 4 of the 65 seed recipes carry "pantry" without "standby": Crispy
  Chickpea Bowls, Black Bean Quesadillas, Coconut Curry Lentils and Tomato and
  White Bean Soup. On the default screen all four sit at the top of
  "Everything else", above every A title, each labelled "· pantry". The
  comment at RecipesView.swift:164-169 says the label exists so "a list that
  is not alphabetical and not timed looks like a bug" does not happen; on
  these four rows it causes exactly that.
  MiseTests/RecipesStoreTests.swift:196-206 tests "Everything else" with one
  plain recipe in it, which is why this was never caught.
  Fix: Have tier(of:) and tierIndex(of:) return nil and past-the-end unless
  isStandby(recipe) is true, and pick the strongest matching tier rather than
  the first one in the array. Add a test with a non-standby carrying a tier
  tag.

- **A standby added by hand gets no tier, so the only writable control in this area produces a second-class row** _[friction / change / one evening]_
  RecipeDetailStore.toggleStandby (:33-46) appends only the string "standby".
  RecipesStore.sections (:97-102) orders the block by tierIndex, which is 4
  for a tag-less standby, so every recipe the owner promotes lands below all
  the seeded ones and shows no tier label beside it. Separately, filterCount
  (:146-151) leaves onlyStandbys out while hasFilters (:153-156) includes it,
  so pressing the Standbys pill enables "Clear all", prints "Standbys" in the
  summary line, and leaves the Filters pill showing no badge at all.
  Evidence: All 20 seeded standbys carry exactly one tier tag (6 make ahead, 4
  assemble, 4 pantry, 5 prep, 1 make ahead); none has zero. Anything added
  from the detail screen is therefore the first and only standby without one,
  and the comment at RecipeDetailStore.swift:27-32 says the button exists
  because 20 recipes is about four weeks for a household of four, so this is
  the expected case, not the edge. The block the owner builds for himself over
  time is ordered for the 20 he did not choose and arbitrary for the ones he
  did.
  Fix: Either ask which layer it is when the button is pressed (four choices,
  from STANDBYS.md: assembled, off the shelf, cooked ahead, Sunday prep), or
  drop the tier from the row label entirely and sort the standby block
  alphabetically. The second is the removal and is defensible: the tier only
  earns its place if every standby has one. Also add onlyStandbys to
  filterCount so the two counts agree.

- **The standby toggle exists twice, and the copy the app does not use is the one the tests exercise** _[polish / remove / one evening]_
  standbyTag, isStandby and toggleStandby are each defined twice in the same
  folder: RecipesStore.swift:54, :82-84 and :113-126, and
  RecipeDetailStore.swift:21, :23-25 and :33-46. Both toggleStandby
  implementations are byte-for-byte the same work with a different error
  property. Only the detail copy is wired to a control
  (RecipeDetailView.swift:112).
  Evidence: A grep for toggleStandby across Mise/ returns one call site,
  RecipeDetailView.swift:112, going to RecipeDetailStore. The RecipesStore
  copy is reached from nothing in the app and only from
  MiseTests/RecipesStoreTests.swift:233 and :240, so the test named
  testTaggingAStandbyMovesItToTheTop is testing a function no screen can call.
  Two copies of the literal "standby" also means renaming the tag requires
  finding both.
  Fix: Delete RecipesStore.toggleStandby, keep the read-only helpers
  (standbyTag, isStandby, tier, tierIndex) in RecipesStore only, and have
  RecipeDetailStore call into them. Point the two tests at RecipeDetailStore,
  which is what the app runs.

- **"Added recently" is not a real order and never can be** _[polish / remove / one evening]_
  RecipesStore.Sort.recentlyAdded (:12, :20) sorts by createdAt (:312-314).
  Nothing in the app preserves a recipe's real age. RecipeImporter.build
  (:141-159) sets no createdAt, so every imported recipe is stamped at the
  moment of the import run, and re-running the converter restamps all of them.
  SeedInstaller stamps its 65 at install time (see the timestamp finding
  above).
  Evidence: 356 imported recipes all carry a createdAt within seconds of each
  other, so within the import the order is whatever the JSON array order was,
  and DECISIONS.md:700-707 says re-running the import is expected ("the
  converter will improve, and the owner should be able to re-run it"), which
  re-randomises it. The 65 seed recipes carry the install time of whichever
  build added them, which puts the app's own recipes above the owner's entire
  library. One of the four sort options cannot answer the question it is named
  after.
  Fix: Delete the case and its label. Three sorts, two of which (A to Z,
  Quickest first) are meaningful and one of which is the default, is the
  honest set. If the ordering is ever wanted for real, it needs createdAt
  carried through the import file first.

- **The empty state promises a feature that does not exist, on a screen that cannot be reached** _[polish / remove / one evening]_
  RecipesView.swift:17-24. "Write one down, paste a link, or bring over the
  recipes you already have." There is no way to write a recipe down anywhere
  in the app; TODO.md says so in its open list ("A recipe cannot be written
  down from scratch, and editing one is limited to its serving count"). The
  view also offers no button for either of the two routes that do exist.
  Evidence: DECISIONS.md:379-388 already establishes that this branch is
  unreachable: seeding installs its recipes before the first paint, and "a
  screen reading 'No recipes yet' under twelve recipes would be a lie". The
  seed file now holds 65 recipes, so the branch is further from reachable than
  when that was written. This is unseeable copy advertising an unbuilt
  feature.
  Fix: Cut it to one line naming only what exists, or delete the else branch
  and let the List render empty. Keeping it costs nothing today and is the
  kind of copy that becomes a support question the first time a household
  starts from nothing.

- **Two swipe edges on one row doing two different writes, and the gesture already judged undiscoverable is still there** _[polish / remove / one evening]_
  RecipesView.swift:95-108. The trailing edge adds the recipe to the week; the
  leading edge favourites it. The favourite swipe was already identified as
  the wrong control: RecipeDetailStore.swift:48-53 says the detail button was
  added because "the only way to mark a favourite was a gesture with no sign
  it exists, performed on a row rather than on the recipe you are actually
  reading". The button landed and the swipe stayed.
  Evidence: isFavorite now has two write paths and exactly one reader, the
  Favorites row in the filter sheet (RecipesView.swift:284-286). The row is 56
  points tall in a list of 421, and the two gestures sit on opposite edges of
  it: one is the loop, one is a bookmark, neither has an affordance, and the
  add has no undo (the toast at RecipesView.swift:118-129 is not a button and
  PlanStore.add:62-63 deliberately does not dedupe).
  Fix: Drop the leading swipe. Keep "Add to week" on the trailing edge, which
  is the only gesture on this screen that is the loop, and let the heart live
  on the detail screen where somebody decides. If anything is added back, make
  the toast tappable to undo rather than adding a second gesture.

- **Fields stored on every recipe, carried over the wire, and read by no screen** _[polish / remove / one evening]_
  RecipeStep.timerSeconds and RecipeStep.ingredientRefs
  (RecipeStep.swift:21-22) exist for a cook mode that does not exist:
  RecipeDetailView.swift:89-99 prints step.text and nothing else, and no file
  under Mise/Features mentions either field. Recipe.cookware
  (Recipe.swift:32-33) carries the comment "Shown as a tab when present, the
  way Mealime does it" and is shown nowhere; its only live reader is
  DishTypeClassifier.swift:273. Recipe.notes is displayed nowhere in
  Mise/Features at all.
  Evidence: 324 of the 347 steps in seed_recipes.json carry ingredientRefs and
  110 carry timerSeconds; 63 of the 65 recipes carry cookware. This is not
  inert: SeedInstaller.swift:271-283 resolves each ref to an ingredient UUID
  and reports the ones that do not resolve, RECIPES.md documents the format
  for authors, tools/resource-lint checks it, and SyncMapper.swift:169 puts
  cookware on the wire for both phones. The notes case is the one with real
  content behind it: tools/mealime-import/src/convert.mjs:150 brings the
  owner's own recipe notes across from Mealime and the app shows none of them.
  (tools/nyt-import/src/convert.mjs:153 also writes timesCooked for the NYT
  Cooked list, so that field is not quite unwritten either; this is not a
  suggestion to build anything on it.)
  Fix: Two small decisions, both cheap. Show notes in the recipe detail as one
  Section when non-empty, since the data exists and is the owner's own
  writing. Then either put cook mode on the list or delete timerSeconds and
  ingredientRefs from the model, the seed file, the lint and the wire format;
  keep cookware (the classifier reads it) and fix its comment, which claims a
  tab that was never built. The state not worth keeping is the current one,
  where a comment describes a screen that does not exist.

- **The Collections filter is fed raw folder names, so one collection can appear as two rows** _[friction / fix / one evening]_
  RecipesView.swift:316-328 builds the Collections section from
  RecipesStore.tags (:184-194), which counts tag strings case-sensitively,
  while visible (:223-228) matches them case-insensitively. Two spellings of
  one folder are therefore two rows in the sheet with different counts that
  select the same recipes. Upstream, tools/nyt-import/src/convert.mjs:119-127
  pushes entry.folders and recipeCategory through text(), which only trims and
  strips HTML, and RecipeWebImporter.swift:181 does the same for a pasted
  link, appending the site's recipeCategory and recipeCuisine verbatim.
  Evidence: DECISIONS.md:168-177 states the opposite as the rule: status
  folders (Cooked Recipes, Recipe Box, Saved) must never become tags, filler
  words are dropped so "Easy Kid-Friendly Recipes" becomes "kid friendly", and
  tags are flat and lowercase per section 5.1. Nothing in tools/nyt-import
  does any of that; the only lowercasing in that file is for the external id
  at line 117. All 30 distinct tags in seed_recipes.json are lowercase, so any
  mixed-case or status-named row in the sheet arrived through an import. I
  cannot count them from here because data/ is gitignored and empty in this
  checkout, and the Collections section prints its own counts, so opening the
  sheet answers it in one tap. The cost compounds: the sheet already runs to
  Favorites, 3 time rows, up to 21 kinds and every collection in the library
  (DECISIONS.md:181 says forty), with no search field.
  Fix: Lowercase and trim tags in RecipeImporter.build so there is one
  normalisation point for every route into the store, key RecipesStore.tags on
  the lowercased name, and drop the handful of status folder names on the way
  in. If the Collections list is still long after that, cap the sheet at the
  most-used and put the rest behind a search field.

- **Nutrition carries no record of the serving count it was measured against, and the serving correction changes exactly that** _[polish / change / one evening]_
  Nutrition.swift holds five optional per-serving numbers and nothing else.
  RecipeDetailStore.setBaseServings (:70-80) changes recipe.baseServings and
  touches nothing else, which is correct and deliberate
  (DECISIONS.md:1009-1032). The two are incompatible the moment the field is
  populated: a per-serving figure is meaningless without the serving count it
  was divided by, and this app is built around the fact that that count is
  often a guess.
  Evidence: The field is empty on all 65 seeded and 356 imported recipes, so
  changing its shape costs a line today and a migration later. Concretely: a
  recipe imported as 600 kcal per serving at 4 servings, then corrected to
  "the amounts are really for 2", still reads 600 and is wrong by a factor of
  two, with no way for anything to notice. 159 of the owner's 213 Mealime
  recipes arrived with a guessed serving count (RecipeDetailStore.swift:5-7),
  so the correction is not a rare path. SyncMapper.swift:177 sends nutrition
  as a JSON string, so a key added after both phones ship is silently dropped
  by the older client (ANDROID.md).
  Fix: Add servingsBasis: Int? to Nutrition now, while every value is nil, or
  store the figures as a recipe total and divide at display time. Then
  setBaseServings can rescale, or admit it cannot and clear the macros. This
  is the only thing in this area that would make macros expensive to add
  later.

### The Pantry tab (/home/user/mise/Mise/Features/Pantry/) and the staples concept in /home/user/mise/Mise/App/Seeding/SeedInstaller.swift

Works well: Three things here are genuinely good and should survive whatever
happens to the tab.
The four-state model is right. `PantryStatus` plus "not tracked"
(PantryStore.swift:124-159, DECISIONS.md:983) correctly separates "nobody has
said anything" from "deliberately marked out". That distinction is the only
reason the pantry never put all 403 catalogue items on a list, and it was
arrived at the hard way.
`withdrawStaplesNobodyWanted` (SeedInstaller.swift:367-389) is the best piece
of code in this area and is a pattern worth keeping in mind for anything else
that gets taken back out. It undoes a seed only for rows nobody has touched
(`entry.updatedAt == Self.seededAt`), and it deletes through the repository so
the tombstone reaches the other phone. That is what made the 35-staple mistake
reversible on two phones instead of permanent on both. The idempotency-by-
StableID design underneath it (SeedInstaller.swift:5-10) plus the
`offeredStaples` record that separates "never seeded" from "seeded and then
deliberately removed" (SeedInstaller.swift:313-325) is subtle and correct.
The add sheet's "already in Mise" half (PantryView.swift:164-259,
PantryStore.swift:169-230) is the only thing in the app that stops a second
row for "scallion" being created beside "green onion", and `isNameTaken`
enforcing one namespace across names and aliases is the thing the whole merge
depends on. Do not lose that when the tab goes.

Biggest thing: Delete the Pantry tab. Nothing reads it, 89 of its rows were
put there by the app rather than by anyone in the household, and its one job
was turned off for a correct reason that cannot be fixed by keeping the
screen. Move `addItem` to Settings first, leave `PantryEntry` in the SwiftData
schema and `.pantryEntry` on the sync wire so no phone has to migrate, and
delete everything else.

- **The Pantry tab should not exist** _[costs the user something / remove / one evening]_
  Four tabs, and one of them is a screen whose every control is inert.
  `GroceryListStore.makeGenerator`
  (Mise/Features/GroceryList/GroceryListStore.swift:378-399) builds
  `ListGenerator` with neither `pantryHave:` nor `pantryRestock:`. Outside the
  feature folder, the only reader of a pantry row anywhere in the app is a
  count label: `SettingsStore.swift:36` into `SettingsView.swift:56`. The
  four-state picker in `PantryView.swift:131-137` changes a database row that
  nothing will ever ask about.
  Evidence: Measured, not asserted. A grep for `pantry` across Mise/ outside
  Features/Pantry and Domain/Models/PantryEntry returns sync plumbing,
  seeding, the repository, the tab registration (RootView.swift:44-46) and
  that one count. No logic.
  And the tab is not empty on a fresh install, it is full of rows nobody asked
  for. 89 of the 403 items in Mise/Resources/canonical_items.json carry
  `isStaple` (counted), and `SeedInstaller.installStaplePantryEntries`
  (SeedInstaller.swift:305-350) creates a `PantryEntry` for every one of them
  on first launch: 81 as `.have`, 8 as `.low` (the 8 are butter, eggs, milk,
  parmesan, frozen peas, garlic, scallions, yellow onion). So the other
  household's Pantry tab opened showing 89 rows of spices under aisle headers,
  every one of them seeded, every picker a no-op.
  The screen's own design comment says it shows "the twenty the household
  actually tracks" (PantryStore.swift:53). Seeding gives it 89. Clearing it is
  two taps a row: 178 taps.
  The status values that remain cannot be trusted either. `PantryEntry` has no
  quantity and no date (PantryEntry.swift:4-5), so a row says what somebody
  last said, not what is in the cupboard, which is exactly the gap
  GroceryListStore.swift:385-394 was written to explain.
  Fix: Delete the tab from RootView.swift:19 and :44-46, delete
  Mise/Features/Pantry/ (556 lines), MiseTests/PantryStoreTests.swift (276
  lines), `installStaplePantryEntries`, `withdrawStaplesNobodyWanted`,
  `startingStatus(for:)` and `offeredStaplesKey` from SeedInstaller.swift
  (lines 293-401, plus the two call sites at :41-42 and the two `SeedReport`
  fields at :413 and :424), the three pantry tests in
  SeedInstallerTests.swift, and the Settings count row. Keep `PantryEntry` in
  the schema and on the wire for the reason in a separate finding. Do the
  `addItem` move first.
  The remaining three tabs are the loop: pick, list, look something up.

- **Adding a grocery item is only possible from the Pantry tab, so move it before deleting it** _[breaks the loop / change / one evening]_
  `PantryStore.addItem` (PantryStore.swift:251-282) is the only way in the
  entire app to add an item to the canonical grocery table. Delete the Pantry
  tab without moving it and the catalogue becomes read-only until the next app
  release.
  Evidence: `grep -rn 'canonicalItems.insert' Mise/` returns exactly three
  sites: SyncMapper.swift:564 (inbound from the other phone),
  SeedInstaller.swift:194 (the bundled seed), and PantryStore.swift:267.
  Nothing else.
  The Categorize screen does not cover it. `CategoriseStore.teach(_:as:)`
  (CategoriseStore.swift:84) attaches a learned alias to an item that already
  exists; `choices` (CategoriseStore.swift:43-52) only filters existing items.
  So an ingredient naming something the table has never heard of can be taught
  to be something else, but not to be itself. That matters: the owner's first
  import left 344 unmatched names and four rounds of hand-editing the resource
  file got it to 52 (CategoriseStore.swift:7-9). STANDBYS.md:114-116 names
  five more the catalogue still lacks: sardines, cornichons, hummus, furikake,
  dumplings.
  Fix: Lift the "New item" section of the add sheet (PantryView.swift:212-230)
  and the three store methods behind it (`suggestions`, `isNameTaken`,
  `addItem`, PantryStore.swift:169-230 and :251-282, about 90 lines of the
  291) into the existing Settings > Categorize ingredients screen, which is
  already where catalogue repair lives and already says so in its footer
  (SettingsView.swift:68-70). Drop the status picker from it: without a pantry
  there is no status to set, and the sheet becomes one field, one aisle
  picker, one button.

- **Four of the five golden fixtures for the grocery list test a configuration the app cannot produce** _[breaks the loop / fix / one evening]_
  MiseTests/Fixtures/list_generation.json holds 5 scenarios. Four of them set
  `"pantryHave": "allStaples"`, which ListGeneratorTests.swift:133-141 turns
  into the full set of 89 staple ids. The app passes an empty set. The primary
  regression suite for the hero feature asserts the behaviour of a build that
  no longer exists.
  Evidence: Scenario "two salmon dinners in one week" asserts 4 rows and
  `expectAbsent: [olive oil, garlic, kosher salt, soy sauce, white rice]`. Run
  the same plan through the generator the app actually builds and all five of
  those are on the list. Scenario "cooking for eight" asserts 3 rows and that
  olive oil is absent; the app puts it on. The one scenario that matches the
  shipped app is the one named "a household that has nothing in yet"
  (`pantryHave: []`), and its answer for a single salmon dinner is 7 rows
  against the other scenarios' 4.
  It is worse in SeedInstallerTests.swift:175-218, which asserts in words:
  `"kosher salt" should be hidden from the list` and `"eggs" should still
  reach the list`. Both are false in the app. The test passes.
  This is the mechanism behind "four separate bugs in the list screen in one
  week, none of which were found by looking at the screen". The suite is green
  against a spec the app stopped implementing on 2026-11-15 (commit f249e5d).
  Fix: Make the fixtures run the configuration the app runs. Delete the
  `PantryHave` enum and its decoder (ListGeneratorTests.swift:62-80) and the
  `staples` set (:109-111), have `generator(for:)` build
  `ListGenerator(matcher:aisleOrder:)` exactly as `makeGenerator` does, and
  re-baseline the four scenarios' `expect` arrays to the rows the app now
  produces. The re-baselining is the valuable part: it is the first time
  anybody will have written down, row by row, what a planned week actually
  yields.

- **"water" is a row on the grocery list** _[costs the user something / fix / one evening]_
  `water` is a canonical item in Mise/Resources/canonical_items.json (aisle
  `other`, `isStaple: true`, 8 aliases including "ice water" and "boiling
  water"). Rule 4 used to hide it. With rule 4 off, planning a recipe that
  calls for water puts water on the shopping list.
  Evidence: 3 of the 65 shipped recipes resolve an ingredient to `water`: A
  Pot of Grains (`water, 4 l`), Grain Bowl (`ice water, 1/4 cup`) and Tahini
  Lemon Sauce (`ice water, 1/2 cup`). Plan A Pot of Grains and the list
  carries a row reading water, 4 l, under a heading that says Other. Plan
  Grain Bowl and Tahini Lemon Sauce together and they merge into water, 3/4
  cup.
  Those three are not obscure. All three are tagged `standby`, and as of
  commit 6037366 the Recipes screen opens on a named block of the twenty
  standbys rather than A to Z, so they are now among the most likely things to
  be planned at 6pm.
  Same file, same cause: `cooking spray` is flagged `isStaple` and appears in
  0 of the 65 recipes, so it is a staple for a thing nobody cooks with.
  Fix: The generator should not shop for water. Two lines in
  `ListGenerator.generate`, skipping a small named set resolved once from the
  matcher, is enough and is testable without a simulator. Editing the three
  recipes is cheaper but wrong: "4 l water" is a real cooking instruction and
  the recipe text is the one thing in a rescued recipe known to be right
  (DECISIONS.md on serving counts makes the same argument). While in the file,
  drop `cooking spray`.

- **Five places tell the user the pantry subtracts from the list, including the document given to the other household** _[costs the user something / fix / one evening]_
  The app and its docs promise behaviour removed on 2026-11-15. The worst one
  is in the grocery list's own empty state, which is the first thing a new
  household sees on the hero screen.
  Evidence: GroceryListView.swift:45: "Mise merges what the recipes share,
  leaves out what is already in your pantry, and sorts the rest by aisle."
  That is the empty state of the List tab.
  PantryView.swift:103: "Track what you keep on hand and Mise leaves it off
  the grocery list, so salt and olive oil stop showing up every week."
  TESTERS.md:153: "...sorts it by aisle, and leaves out whatever your pantry
  says you have." This is the document handed to the lent household.
  README.md:6: "grocery list grouped by store section with the pantry
  subtracted".
  Plus the doc comments that a future reader will trust:
  CanonicalItem.swift:30-32, PantryStore.swift:3-8, PantryView.swift:3-7,
  PantryView.swift:118-122, ListGenerator.swift:15-16.
  The cost is concrete: a tester reads TESTERS.md:153, sees kosher salt on
  their list, and reports a bug that is not one. The owner then spends an
  evening on it.
  Fix: Fix the two in-app strings and TESTERS.md:153 today, whatever is
  decided about the tab, because they are wrong right now and cost nothing to
  correct. The rest go with the deletion.

- **Half the grocery list is spices, which is the question the pantry was answering badly** _[friction / change / one evening]_
  This is the honest answer to "what is the pantry for": nothing, and the
  thing it was for is now unsolved. The list has gone from too short in the
  wrong way to too long in the wrong way. It is not inaccurate, which is the
  important difference, but it is the same complaint from the other side.
  Evidence: Measured against the 65 shipped recipes. 58% of all ingredient
  lines resolve to an item flagged `isStaple`. Olive oil appears in 37 of 65
  recipes, garlic in 34, kosher salt in 32, black pepper in 12.
  5000 random four-dinner weeks: median 30 rows, 16 of them flagged staples,
  so 53% of the list.
  A concrete five-standby week (Red Lentil Dal, Pasta Aglio e Olio, Make-Ahead
  Shakshuka, Grain Bowl, A Pot of Grains): 43 rows, 24 of them staples,
  including bay leaves, turmeric, garam masala, cumin, smoked paprika, red
  pepper flakes, black pepper, kosher salt and water. The standing-order
  failure put 27 unwanted rows on a 28-row list. This puts 24 on a 43-row
  list.
  Why rule 4 failed is the key, not the idea. It keyed on
  `PantryEntry.status`, a claim about the cupboard nobody updates, so a stale
  value *subtracts* and the spaghetti vanishes. A catalogue flag cannot go
  stale because nobody has to maintain it.
  But `isStaple` as it stands cannot be that key either, and this is the
  measurement that matters: of the 89 flagged items, 59 are in
  `bakingAndSpices` or `oilsAndCondiments`, and the other 30 include
  spaghetti, penne, white rice, eggs, butter, milk, parmesan, canned
  chickpeas, canned crushed tomatoes, vegetable broth and coconut milk.
  Dropping those is precisely the pasta-dinner-with-no-pasta bug. The flag
  conflates "seasoning every kitchen has" with "cupboard stock a whole dinner
  is built out of".
  Narrowing it to the two seasoning aisles takes the median four-dinner week
  from 30 rows to 22 (minus 8, minus 27%) and cannot remove anything a meal is
  made of.
  Fix: Do not rebuild the pantry for this, and do not build it now. Note it
  and wait for him to ask, because a long list is not a wrong list and he has
  asked for accurate.
  When he does ask, the whole change is one argument at
  GroceryListStore.swift:395-398: pass `pantryHave:` the ids of catalogue
  items that are `isStaple` and in `bakingAndSpices` or `oilsAndCondiments`.
  No screen, no stored state, nothing to keep up to date, nothing that can
  subtract a meal component, and the existing `pantryHave` code path and its
  tests already cover it. If that is taken, `pantryHave` stops being dead code
  and `isStaple` stops being a flag nothing reads.

- **Removing the pantry must not touch the SwiftData schema or the sync wire** _[costs the user something / change / one evening]_
  A clean sweep of `PantryEntry` out of `MiseSchema.models` and `.pantryEntry`
  out of `SyncEntity` would be the obvious tidy and would risk the owner's
  data and the other household's. This belongs in the plan before anyone
  starts deleting.
  Evidence: `MiseSchema.swift:7-21` lists `PantryEntry.self`, and there is no
  migration plan anywhere in the app: `grep -rn
  'SchemaMigrationPlan|VersionedSchema|migrationPlan' Mise/` returns nothing.
  Dropping a `@Model` from the schema is a destructive lightweight migration,
  on three phones that between them hold 428 recipes that took weeks and 190
  blocked tombstones to get syncing. The failure mode already has a dedicated
  alert on the first screen (RootView.swift:87-102, "Mise could not open its
  data. Nothing you do now will be kept."), which is where the owner would
  meet it. CLAUDE.md also says plainly that nothing written in a cloud session
  is verified until it is built on the Mac.
  The wire is the same story from the other end. `SyncEntity.pantryEntry`
  (Deletion.swift:79) is a rawValue stored in the `entity` column of
  `mise_records` in the owner's Supabase, for both households, for every one
  of the 89 rows per household. Remove the case and `SyncEntity(rawValue:)`
  returns nil for rows already on the server. Meanwhile TODO.md records that
  the wife's phone runs a development build, so an older client keeps pushing
  them. CLAUDE.md names ANDROID.md as the register of what is load-bearing
  across clients.
  Fix: Delete the tab, the view, the store, the seeding and the tests. Leave
  `PantryEntry` in `MiseSchema.models` and `.pantryEntry` in `SyncEntity`,
  each with a one-line comment saying the table has no reader and is kept so
  that no phone has to migrate. `libraryCounts()` (SyncMapper.swift:33-41) can
  keep counting it; a count of 0 on both sides drifts no more than a count of
  89. Revisit only if a versioned schema is introduced for some other reason.

- **ListGenerator's restocking half, and the 79 lines of tests for it, are the standing order still in the building** _[polish / remove / one evening]_
  `pantryRestock` (ListGenerator.swift:141, :147, :152, :227-243) is the code
  that put 27 unwanted items on a 28-row list. The flags that fed it are gone;
  the mechanism is not. TODO.md says twice, in its first two open items, that
  both halves of rule 4 should be deleted rather than left looking like
  behaviour.
  Evidence: ListGeneratorTests.swift:456-534 is 79 lines and six tests
  exercising `pantryRestock` through a constructor argument no caller in the
  app ever passes. They are the last thing in the file, and they pass, which
  makes the restocking feature look supported.
  `isStaple` is in the same condition, carried through five layers for one
  reader. canonical_items.json (89 flags) to SeedCatalog.swift:115,127 to
  CanonicalItem.swift:33 to CanonicalCandidate
  (CanonicalMatcher.swift:42,51,59 and CanonicalCandidate+Model.swift:15) to
  the sync wire (SyncMapper.swift:146, :539-560). `CanonicalMatcher` stores it
  and never reads it: grep shows declaration, initialiser parameter and
  assignment, no use. Its only real readers are SeedInstaller.swift:328 and
  :374, both of which go with the pantry.
  Fix: Delete `pantryRestock`, its block, and ListGeneratorTests.swift:456-534
  outright. Delete `isStaple` from `CanonicalCandidate` and
  `CanonicalMatcher`, which never use it. Keep `pantryHave` and keep
  `isStaple` in the JSON, on `CanonicalItem` and on the wire only if the
  seasoning rule above is taken; if he does not want it, delete those too and
  take the 89 flags out of the resource file, because a flag nothing reads is
  the thing he is tired of.

- **Six comments say the grocery table has 395 items; it has 403** _[polish / fix / one evening]_
  Counts written into comments as load-bearing reasoning have drifted. Minor
  on its own, but one of them is the justification for a performance decision,
  which makes that decision unauditable.
  Evidence: Counted 403 items in Mise/Resources/canonical_items.json. Comments
  saying 395: PantryStore.swift:21, PantryStore.swift:53,
  PantryView.swift:157, Deletion.swift:104, SeedInstaller.swift:139,
  SeedInstaller.swift:140. DECISIONS.md:216 says 297 items and 71 staples;
  both are now wrong (403 and 89), and DECISIONS.md:600 and :613 lean on the
  71.
  SeedInstaller.swift:139-140 is the one that matters: "That is 395 full reads
  on every launch" is the entire argument for keeping a `byID` dictionary, and
  a reader cannot check it against a number that was true two versions ago.
  Fix: Where a count is the reason for a decision, say what it is counting
  rather than the number: "one full read per seeded item, on every launch".
  SeedInstallerTests.swift:181-184 already does exactly this and says why in a
  comment. Where a count is only colour, drop it.

- **The seed refresh compares four fields by hand, which is where per-item nutrition will silently fail to arrive** _[polish / fix / one evening]_
  `installCanonicalItems` refreshes an existing catalogue item only when one
  of `aliases`, `aisle`, `isStaple` or `defaultUnit` differs from the bundle
  (SeedInstaller.swift:162-181). A field added to the resource file and not
  added to that comparison lands on a first install and is never updated on
  any phone that already ran the app.
  Evidence: This has already happened once, for the same reason, and the code
  carries the confession at SeedInstaller.swift:153-161: the original rule
  skipped existing items outright, and "126 aliases from the owner's real
  import sat in the resource file doing nothing, because the matcher reads the
  store and the store was two versions behind." DECISIONS.md:838 records the
  fix. The fix turned a skip into a four-field comparison, which is the same
  trap one field narrower.
  It connects to nutrition specifically. `Recipe.nutritionPerServing`
  (Recipe.swift:43) is wired through the sync mapper (SyncMapper.swift:177,
  :604) and is empty on every recipe, and `Nutrition.swift:3-5` says v1 never
  computes it. With no source filling it, the realistic route to macros is
  per-item values on the canonical table, which means new keys in
  canonical_items.json and new fields on `CanonicalItem`. Whoever adds them
  has to extend both the comparison at :164-167 and the four assignments at
  :169-172, or the owner installs the update, sees nothing change, and spends
  an evening finding out why.
  Fix: Replace the hand-written comparison with one derived value: give the
  seed shape and the stored item a single comparable projection, or hash the
  seed fields and store the hash on the item, so adding a field cannot be
  forgotten. Doing it now, while the field list is four long and nothing
  depends on it, costs an evening and removes the trap instead of documenting
  it a third time.

### Settings and sync (/home/user/mise/Mise/Features/Settings/, /home/user/mise/Mise/Features/Sync/)

Works well: Four things here are right and should be left alone.
The Details panel is justified, not a smell. DECISIONS.md:1348-1363 explains
it: two people, one reading a status line over a chat window to someone who
cannot attach a debugger. Every guard in `SyncStore.sync()`
(SyncStore.swift:342-353) sets its own distinct message instead of returning
silently, which is the fix for "Not synced yet" meaning four different things.
Keep all of that.
The two hard-won invariants in SyncStore are correct and the comments carry
the reasoning: nothing is written to the Keychain until the server has agreed
(`enterGroup`, SyncStore.swift:173-187, with `SyncGroup.proposed`/`adopt`
keeping it honest), and `register(_:)` re-asserts membership on every single
round (SyncStore.swift:235-263, called again at :362) so a phone restored from
a backup repairs itself instead of needing a reinstall. Do not "optimize away"
that extra request.
`SupabaseAuth` being three REST calls rather than the Supabase SDK
(SupabaseAuth.swift:3-8) has paid for itself, and `explain(_:status:)`
(SyncStore.swift:273-282) joining message + details + hint + code is the right
answer to PostgREST moving the useful sentence around.
The invite-code copy is the best copy in the app: SyncSettingsView.swift:76
("Send it to one person, not to a group chat") and the join warning at :52,
which names exactly what combining does. And on the macros question:
`nutritionPerServing` already travels as a JSON string (SyncMapper.swift:177,
:604), so nothing in Settings or Sync makes macros expensive to add later.
There is no action needed there.

Biggest thing: Delete the Household and Preferences sections
(SettingsView.swift:30-48) and put a last-synced line on the List screen.
Those ten rows show one fact that is both true and acted on; six of the eight
fields behind them have no reader anywhere in the app, and one of the two
remaining rows is a hardcoded "Just you" that cannot be made true as the model
is written. Removing them costs nothing and shrinks the screen. What goes in
their place is not in Settings at all: the single thing the household needs
from sync is whether the list is current, and today that fact exists only
inside a sheet behind a gear on the Plan tab, which the person who shops never
opens. Everything else in this area is tidying.

- **A failed sync is invisible on all four tabs, including the one the shopper uses** _[breaks the loop / add / one evening]_
  Sync state is rendered in exactly one place: inside the Settings sheet.
  `SyncSettingsView.swift:175` is the Status row, `:121-126` the shortfall
  warning, `:128-134` the error text. That sheet is behind the gear on Plan
  (PlanView.swift:40 and :52) and is the only presentation of SettingsView in
  the codebase. Nothing on Plan, List, Recipes or Pantry says anything about
  sync at all.
  Evidence: Grepping every surfacing of sync state outside SyncStore.swift
  returns only SyncSettingsView lines 121, 123, 128 and 175. The one signal
  that does reach the tabs is `AppContainer.dataVersion`, watched at
  PlanView.swift:83, GroceryListView.swift:132, RecipesView.swift:60 and
  PantryView.swift:66 ,  and it is bumped only on success: `if
  engine.lastReceived > 0 { container?.dataChanged() }` (SyncStore.swift:370).
  A round that fails bumps nothing. So on all four tabs, "sync has been
  refused for three days" and "nothing changed on the other phone" are byte-
  for-byte identical. The automatic rounds that would hit this run unattended
  every 30 seconds (RootView.swift:56-59), on becoming active (:67) and on
  backgrounding (:74), and the whole point of `syncBeforeLeaving` is that
  nobody is watching. The brief says the last four list bugs were found
  because the owner noticed a wrong number; a stale list is the same failure
  mode with no number to notice, and it lands on the wife, who shops and does
  not plan.
  Fix: One line, on the List screen only, shown only when it is bad news: when
  `lastSyncedAt` is older than about an hour, or `problem != nil`, print "Last
  synced 3 days ago" under the list title. Nothing when sync is healthy. This
  is the only addition in this area that serves the loop, and finding 4 frees
  the room for it by deleting ten rows that do not.

- **The Details panel re-encodes the whole recipe library on every body pass** _[costs the user something / fix / one evening]_
  `SyncSettingsView.swift:102` reads `store.details` inside
  `DisclosureGroup`'s content builder, which is a non-escaping `() -> Content`
  evaluated when the row is built rather than when it is expanded. `details`
  (SyncStore.swift:386-406) reads `pendingCount` (:422-424), which calls
  `SyncEngine.pendingCount()` (SyncEngine.swift:294-296), which calls
  `SyncMapper.records(changedSince: sentUpTo)` ,  the full gather-and-encode
  walk, just to take `.count` of it.
  Evidence: Two numbers, both from this repository. The size:
  Deletion.swift:87-96 puts the library at "around eight thousand rows";
  measured from the seed, 65 recipes carry 625 ingredients and 347 steps, so
  at 428 recipes that is about 428 + 4,100 + 2,270 + 403 canonical items,
  roughly 7,200 records. The cost: SyncMapper.swift:60-66 says reading all of
  it to find what changed "cost about ten seconds of a phone that would not
  answer a touch" ,  which is why the push path got predicated fetches.
  `pendingCount` is the one caller that still does the unpredicated walk, and
  it does it when `sentUpTo` is nil: on a fresh install, after `stopSharing()`
  → `resetCursor()` (SyncEngine.swift:302 sets `sentUpTo = nil`), and whenever
  `sharedSetVersion` bumps (SyncEngine.swift:160-163). Worse, `details` also
  reads `engine.status`, `lastSent`, `lastReceived`, `cursorDescription` and
  `missingFromServer` (SyncStore.swift:395-404) from an `@Observable`
  SyncEngine that does `lastReceived += taken + removed` once per page
  (SyncEngine.swift:263) for up to 40 pages (`maximumPages`, :282). So a
  joining phone's first "Sync now" with Settings open re-renders this view up
  to 40 times and re-walks the library each time. The panel is exactly where
  someone goes when sharing is broken, and it is slowest in precisely that
  state.
  Fix: Stop computing it in a getter. Either have the engine record
  `lastSent`'s pending figure at the end of each round and read that, or make
  "Changes waiting" a tappable row that computes once on demand like "Ask the
  server who I am" already does. Keep the panel; it is earning its place. Also
  move the two `@Observable` engine reads out of the per-frame path if that is
  cheap.

- **"Members: Just you" cannot be made true, because both phones seed the same user** _[friction / remove / one evening]_
  SettingsView.swift:32 hardcodes `LabeledContent("Members", value: "Just
  you")`. The second person in the household sees it too, after joining, which
  is the one moment it is most plainly wrong. And the obvious fix, counting
  `User` rows, would also return 1 forever.
  Evidence: `SeedInstaller.swift:115` derives the seeded member as
  `StableID.user(key: "owner")`. That is a v5 UUID over the fixed namespace at
  StableID.swift:22 (implementation at :111-126), so it is the same value on
  every install of Mise: ACCB0567-3DF9-53DE-A9D2-280FB85B0A45, with
  `displayName` "You" (SeedInstaller.swift:32). `User` is a synced entity
  (HouseholdRecord.swift:30; apply path SyncMapper.swift:391-404), so when two
  phones share, the two rows collide on id and merge. `users.count()` is 1
  after sharing, and the `.user` traffic on the wire is two phones taking
  turns overwriting one row with the identical string "You". Meanwhile the
  real answer is one request away and already permitted:
  supabase/schema.sql:131-133 lets any member select `mise_household_members`
  for their own household. Nothing in the app ever reads that table.
  Fix: Delete the row. It is part of the Household section that should go
  whole (finding 4). If a member count is ever wanted, read
  `mise_household_members` rather than `User`, and fix the seed key first,
  because the local `User` table cannot represent two people as written.

- **Household and Preferences are ten read-only rows, and nothing in the app reads six of the fields** _[friction / remove / one evening]_
  SettingsView.swift:30-48 shows Name, Members, Menu type, Restrictions,
  Dislikes, Servings, Units and Weeknight cap. None is editable. Six of the
  eight fields have no reader anywhere in the app outside the row that prints
  them.
  Evidence: Measured by grep across Mise/, excluding the model, the sync
  mapper and the seed installer. `menuType`: one reference,
  SettingsView.swift:37. `restrictions`: one, :38. `dislikedIngredients`: one,
  :39. `maxWeeknightMinutes`: one, :42 ,  its own doc comment at
  HouseholdPreferences.swift:18 says it is for "Fill my week", which does not
  exist. `units`: one, :41; `UnitConverter` and `IngredientParser` never
  consult it, so "Units: US" changes nothing. `weekStartsOn`: zero references
  outside the model and the wire (SyncMapper.swift:124, :385). Only
  `defaultServings` drives behaviour (PlanStore.swift:149). `Name` is the seed
  constant "My Kitchen" (SeedInstaller.swift:31) and `Members` is finding 3.
  In the same screen, the Library section's "Pantry entries"
  (SettingsView.swift:56) counts rows that, per TODO.md, nothing reads in
  either direction. So the top of Settings is about fourteen rows of facts, of
  which one (Servings) is both true and acted on.
  Fix: Delete the Household section outright and five of the six Preferences
  rows, keeping Servings. Delete the footer with them (finding 6). If
  `menuType`, `restrictions`, `dislikedIngredients`, `maxWeeknightMinutes` and
  `units` have no reader after that, delete the stored properties too, and the
  four lines they occupy in SyncMapper's encode and apply, rather than leaving
  them looking like behaviour. That is the same cleanup TODO.md already asks
  for on the dead half of rule 4.

- **The one preference the grocery list actually depends on is the one with no control** _[costs the user something / add / a weekend]_
  `aisleOrder` decides the order of the groups on the grocery list
  (GroceryListStore.swift:397-405) and on the Pantry
  (PantryStore.swift:285-287). It is the only preference the loop's output
  depends on, it is not shown in the Preferences section, and there is no way
  to change it.
  Evidence: GroceryListStore.swift:402 comments the method as "the store walk
  order the household set in Settings" ,  a claim about a control that does not
  exist. `aisleWalk()` returns `Aisle.allCases` whenever
  `preferences.aisleOrder` is empty, and the seeded value is the spec default,
  18 aisles in the order given at the top of
  Mise/Resources/canonical_items.json (produce, meat, seafood, deli, dairy,
  bakery, frozen...). TODO.md records this as open in the owner's own words:
  "The aisle order is the spec's default, not anybody's actual store." The
  wife walks her store in some other order every week, and the list is grouped
  by aisle for exactly one reason. The plumbing is already finished:
  `preferences.aisleOrder` is on the wire in both directions
  (SyncMapper.swift:126, :386), and SyncMapper.swift:49-55 deliberately un-
  nests the preferences change check so an aisle reorder travels on its own.
  Fix: A reorderable List of the 18 aisles with `.onMove`, writing
  `preferences.aisleOrder` and `updatedAt`. That is the whole feature; it
  needs no new model, no new wire field and no new screen beyond a
  NavigationLink. This is the only thing in this area worth adding on its own
  merits, and the ten rows deleted in finding 4 pay for it.

- **The footer says inviting someone is not built, one screen above the working invite flow** _[polish / remove / one evening]_
  SettingsView.swift:46: "Changing these, rearranging your store aisles, and
  inviting someone else to the household are all still to come."
  Evidence: Inviting someone is built and sits three sections below in the
  same scroll view: `startSharing` / `joinSharing` buttons at
  SyncSettingsView.swift:176-188, and the invite code with a ShareLink at
  :65-78. A reader hits both claims without scrolling far. Of the three things
  the sentence promises, one shipped and the other two are findings 4 and 5
  here.
  Fix: Delete the sentence along with the section it footnotes. A footer that
  promises features is a maintenance liability in a one-person app; the only
  thing keeping it true is somebody remembering to edit it.

- **"Signed in as ..." vanishes on every relaunch, and cannot come back** _[friction / fix / one evening]_
  `SyncStore.signedInEmail` (SyncStore.swift:38) is written in exactly two
  places, `signIn` (:118) and `signUp` (:124). `load()` (:105-112) is what
  runs on launch and on opening Settings, and it sets `step` and
  `signedInUserID` but never the email.
  Evidence: Every reference to `signedInEmail` in the repository: declared
  SyncStore.swift:38, set :118 and :124, cleared :130, read once at
  SyncSettingsView.swift:93. `load()` is called from RootView.swift:51 at
  launch and SyncSettingsView.swift:39 when Settings opens, and it cannot set
  the email even if it wanted to: `SupabaseAuth.Session`
  (SupabaseAuth.swift:10-19) stores accessToken, refreshToken, userID and
  expiresAt, and the email is dropped on the floor in `session(from:)`
  (:125-145) although the response body carries `user` and therefore
  `user.email`. Result: on every launch after the one where you typed the
  password, SyncSettingsView.swift:92-96 renders a bare "Sign out" button with
  no footer at all, and the only identity anywhere on screen is a raw UUID
  inside the Details panel (SyncStore.swift:393). For the second person in a
  household, who signs in once and never again, the account they are signed in
  as is permanently unnamed in the app.
  Fix: Add `email` to `SupabaseAuth.Session`, read it out of `user["email"]`
  in `session(from:)`, expose it beside `signedInUserID`, and set it in
  `load()`. Four lines. It also makes the Details "Account" row readable by a
  human instead of a UUID.

- **The app never tells the second household whose database their groceries land in** _[costs the user something / add / one evening]_
  The "Create an account" button is SyncSettingsView.swift:159. The footer
  above it (:199) says only: "Sign in on both phones with your own accounts,
  then share the invite code so you shop from one list." Nothing on that
  screen says whose Supabase project the account is in.
  Evidence: This is a rule the owner wrote for himself and the app does not
  keep. CLAUDE.md, under Standing rules: "Another household's data lands in
  the owner's Supabase project, where he can read it in the SQL editor. Anyone
  invited is told that before they sign up, in those words." TESTERS.md:37-45
  repeats it and adds "That is fine between people who know it. It is not fine
  as a surprise. Tell them before they sign up, in those words." The only
  place it is said is two markdown files in a public git repository. The lent
  household never sees either. It is also the App Store privacy answer
  (TESTERS.md:27-33: email address, user content, "It is all in your Supabase
  project") with no in-app counterpart.
  Fix: One sentence appended to the `.signedOut` footer at
  SyncSettingsView.swift:199, naming it plainly: that the account and
  everything shared lives in the owner's own Supabase project, and that he can
  read it. This is a copy change, not a feature. It is the cheapest finding in
  this list and the only one that discharges an obligation rather than
  improving an experience.

- **The sync error is styled as the least important thing on the screen, and the shortfall is printed twice** _[polish / change / one evening]_
  SyncSettingsView.swift:128-134 renders `store.problem` in a Section with no
  header, as `.subheadline` in `.foregroundStyle(.secondary)`, below the
  Details disclosure. It is the lowest-contrast text in the lowest position on
  the screen.
  Evidence: Compare the neighbours. The shortfall immediately above (:121-126)
  gets an `exclamationmark.triangle`. The Details panel above that (:99-119)
  gets a header and a footer. The grocery list's own error
  (GroceryListView.swift:140) and Plan's (PlanView.swift:92) use the same
  grey-secondary pattern, so this is house style rather than an oversight, but
  `problem` here is the only text in the app that says sharing is broken, and
  it is formatted like a caption. Separately, "Server behind by" is printed
  twice in the same screen: as a Details row (SyncStore.swift:401-404) and as
  the whole content of the shortfall section (`shortfall`, :85-91), built from
  the same `engine.missingFromServer`.
  Fix: Give the `problem` section a header and the warning icon the shortfall
  already has, and drop the duplicate "Server behind by" row from `details`.
  Fourteen rows is already more than the eight DECISIONS.md:1355-1358
  describes; the duplicate is the easiest one to lose.

- **"Stop sharing" leaves the membership row on the server forever** _[friction / fix / one evening]_
  `SyncStore.stopSharing()` (SyncStore.swift:165-171) calls
  `SyncGroup.leave()`, resets the engine cursor and clears `lastSummary`. It
  makes no network request. The server-side membership row is never removed.
  Evidence: supabase/schema.sql:145-147 defines a delete policy, "a person
  leaves a household", `for delete using (user_id = auth.uid())`. Grepping the
  client for any delete against `mise_household_members` returns nothing: the
  only writes to that table are through `mise_join_household`
  (SyncStore.swift:245, schema.sql:165). So after Stop sharing,
  `mise_is_member_of` still returns true for that account, and re-adopting the
  group id (which the confirmation dialog does not say is still in the
  Keychain's reach) restores full read and write. The dialog copy at
  SyncSettingsView.swift:62 is "This phone keeps everything it has and stops
  sending and receiving. The other phone is not affected" ,  accurate about
  this phone, silent about the server. It also means any member count read
  from `mise_household_members` (finding 3) over-counts every phone that ever
  left.
  Fix: Before clearing the Keychain, send `DELETE
  /rest/v1/mise_household_members?household_id=eq.<group>&user_id=eq.<uid>`,
  and tolerate failure: the local half must still happen. Make `stopSharing()`
  async for it. This matters most for the lent-out household, which is the one
  case where leaving should actually mean leaving.

- **SyncSettingsView still starts sync itself, which is the bug the view's own comment is about** _[polish / remove / one evening]_
  SyncSettingsView.swift:37-40 calls `container.startSyncing()` and `await
  store?.load()` in its `.task`.
  Evidence: Both already happen at launch: RootView.swift:50-51 does exactly
  those two calls, in that order, before the first round. `startSyncing()` is
  guarded by `guard sync == nil` (AppContainer.swift:116) so the duplicate is
  a no-op today. But the comment at AppContainer.swift:37-42 records why sync
  was moved out of this view ("sync existed only while somebody was looking at
  Settings. Nothing can happen on its own under that arrangement"), and the
  view's own header comment at SyncSettingsView.swift:4-11 is three paragraphs
  about this screen's store lifecycle going wrong twice. Leaving the call here
  keeps a second owner of that lifecycle alive.
  Fix: Delete lines 38-39 and keep the `.task` only if something else needs
  it. One owner of sync startup, in RootView, where the comment says it
  belongs.

### Getting recipes in: the paste-a-link screen, the file importer behind Settings, and the two export/convert tools that feed it

Works well: Three things here are genuinely right and should not be touched.
The JSON-LD-only decision. `RecipeWebImporter.swift:3-15` refuses to scrape
the rendered page and says why: scraping "produces something that looks like a
recipe and is full of navigation text".
`MiseTests/RecipeWebImporterTests.swift:59-70` proves it, with a `NewsArticle`
whose body contains "1 pound spaghetti" returning nil rather than a recipe.
That is the correct trade and the test is the right test.
One path into the store. `AddByLinkStore.swift:62-79` runs a pasted link
through the same `RecipeImporter`, `IngredientParser` and `CanonicalMatcher`
as a file import, so a link recipe behaves identically on the grocery list.
The comment ("A second route into the store would be a second set of answers")
is the reason, and it is correct.
Preview before save. `AddByLinkView.swift:106-131` shows the title, servings,
ingredient lines and steps before anything is written. And downstream,
`GroceryListView.swift:150-152` now names a planned meal that contributed
nothing, via `ListGenerator.mealsWithoutIngredients`. That is the right fix in
the right place and it is the only thing in the app today that would surface a
shell recipe at all.
Also worth leaving alone: `AddByLinkStore.shrink` (1200px cap), the https-only
plus content-type plus 5MB cap on `RecipeWebImporter.photo`, and `replace`
with its comment at `Repositories.swift:47-55`.

Biggest thing: Make the importer say how many recipes arrived with no
ingredients, and name them. The report at
/home/user/mise/Mise/Domain/Services/RecipeImporter.swift:50-70 has nine
counters, one of which guards a photo path neither of the owner's two
converters can even emit, and none of which is the failure that happened 55
times. That single missing number is why 6 November cost 22 days, three SQL
files run against the live database, and a 6pm grocery list with one recipe's
worth of shopping on it for three planned dinners. Everything else on this
list is smaller than that, and finding 3 - any way at all to delete a recipe
from inside the app - is what makes the number worth having.

- **Nothing on the import path counts a recipe that arrived with no ingredients** _[breaks the loop / fix / one evening]_
  `RecipeImporter.Report`
  (/home/user/mise/Mise/Domain/Services/RecipeImporter.swift:50-70) carries
  nine fields. None of them is "recipes that came in with no ingredient
  lines". `ImportStore.run`
  (/home/user/mise/Mise/Features/Import/ImportStore.swift:173-175) inserts
  every recipe in the file unconditionally. `SettingsView.importSection`
  (/home/user/mise/Mise/Features/Settings/SettingsView.swift:164-183) shows
  six rows from that report and none of them is this. So on 6 November the
  screen said "Added: 55" and that was true.
  Evidence: The report does count `photosRefused` (RecipeImporter.swift:67) -
  an import file claiming a photo path outside its folder. Neither of the
  owner's two converters can emit such a path: `tools/mealime-
  import/src/images.mjs:88` and `tools/nyt-import/src/images.mjs:83` both
  write `imageFile` as `${folderName}/${name}`, one fixed folder plus a
  generated name. So a counter exists for a failure that cannot occur through
  any route the owner uses, and no counter exists for the one that occurred 55
  times. The test file agrees: `MiseTests/RecipeImporterTests.swift` has 13
  tests, three of them about photos (lines 186, 212, 232), zero about a recipe
  with no ingredients. Worse, line 156's
  `testMissingFieldsFallBackRatherThanFailing` feeds in `{ "title": "Bare",
  "ingredientLines": [], "steps": ["Do the thing."] }`, asserts six things
  about the result, and never asserts that anything is wrong with it. That is
  the shape of the 55 shells, written down as expected behaviour. Timeline:
  written 6 Nov 00:27:43-00:27:46, found 19 Nov (commit 432bc50), finished 28
  Nov (commit 832d902). 22 days, three SQL files run against the production
  Supabase project, and it only surfaced because the owner noticed a wrong
  number on the grocery list.
  Fix: Add one field to `Report` - `recipesWithNoIngredients: [String]` -
  incremented in `RecipeImporter.build` when
  `imported.ingredientLines.isEmpty`, and one row in
  `SettingsView.importSection` that names them rather than counting them. 55
  titles is a scrollable list; a count of 55 is a number he would have to go
  looking for. Then change `testMissingFieldsFallBackRatherThanFailing` to
  assert the new field is non-empty, so the test stops certifying the failure.

- **The one guard against a shell recipe is an OR, in all three places it exists** _[breaks the loop / fix / one evening]_
  `RecipeWebImporter.load` line 75: `guard !recipe.ingredientLines.isEmpty ||
  !recipe.steps.isEmpty`. A page with a method and no ingredients passes. The
  same shape is in both converters: `tools/nyt-import/src/convert.mjs:112` and
  `tools/mealime-import/src/convert.mjs:116`, both `if (ingredientLines.length
  === 0 && steps.length === 0) return null`. A recipe needs ingredients to do
  anything in this app. Steps alone are a shell.
  Evidence: The 55 shells had steps: `supabase/delete-empty-recipes.sql`
  statement 2 tombstones "their steps, which are about to point at nothing",
  and commit 832d902 says "The steps go too, since they belonged to those
  recipes". So they passed a guard whose whole job was to stop them. The NYT
  converter then fails to report it: `tools/nyt-import/src/cli.mjs:124-127`
  prints `converted`, `ingredientLines`, `cooked`, `withoutTime` and
  `withoutSteps`, and `convertLibrary` (convert.mjs:188-200) never computes
  `withoutIngredients` at all. The Mealime converter does compute it
  (convert.mjs:198) and does print it (cli.mjs:70). The number that would have
  shown this on the command line before the file ever reached the phone exists
  in one of two tools and not the other. On the browser side, `tools/nyt-
  export/browser/fetch-recipes.js:106-113` counts a page as "kept" the moment
  a `@type: Recipe` node is found, regardless of whether it has
  `recipeIngredient`, so `__nyt.status()` and the `kept N failed N` progress
  line both report a subscribe wall as a success. Finally,
  `LinkError.emptyRecipe` has no test: grep for `emptyRecipe` across
  `MiseTests/` returns nothing.
  Fix: Make the guard `!ingredientLines.isEmpty` in all three places, and add
  `withoutIngredients` to the NYT converter's report and its printed output so
  it matches Mealime's. In `fetch-recipes.js`, count a page with no
  `recipeIngredient` as a failure with the reason "no ingredients in the
  page", so it lands in the failures table and `retryFailures()` picks it up.
  Add the one test for `emptyRecipe`.

- **A recipe cannot be deleted from inside the app, so a bad import is only fixable in SQL** _[breaks the loop / add / one evening]_
  `RecipeRepository.delete` exists
  (/home/user/mise/Mise/Domain/Repositories/Repositories.swift:21) and no
  screen calls it for a recipe. `RecipesView.swift:95-110` has two swipe
  actions, "Add to week" and "Favorite". `RecipeDetailView.swift:109-129` has
  two toolbar buttons, standby and favourite. There is no destructive action
  anywhere in the Recipes tab.
  Evidence: Three SQL files had to be written and run against the live
  Supabase project to undo one import: `supabase/find-empty-recipes.sql`,
  `supabase/delete-empty-duplicate-recipes.sql`, `supabase/delete-empty-
  recipes.sql`, plus `find-duplicate-recipes.sql` and `delete-duplicate-
  recipes.sql` (the last dated 29 Nov, today) for the duplicates the same mess
  produced. Each has to hand-write tombstones before rows because "both phones
  still hold their own copies and a row deleted without one comes back on the
  next push" - logic the app already implements correctly in
  `SwiftDataRepository.delete` (line 41-44). The app knows how to do this
  safely; it just offers no button. And a shell recipe cannot be repaired
  instead: TODO.md says "A recipe cannot be written down from scratch, and
  editing one is limited to its serving count."
  Fix: One destructive swipe action on the recipe row, confirmed. It goes
  through `recipes.delete`, which already writes the tombstone correctly, so
  the two phones agree without anyone opening the SQL editor. This is the only
  "add" on this list worth arguing for, and it is what makes findings 1 and 2
  actionable: knowing which 55 are broken is no use if removing them needs
  Postgres.

- **Re-pasting a link writes false tombstones, the exact bug fixed in the file importer on 6 November** _[costs the user something / fix / one evening]_
  /home/user/mise/Mise/Features/Recipes/AddByLinkStore.swift:71-76 deletes the
  existing recipe before rebuilding it with the same derived id:
  ```swift
  if let existing = try recipes.find(id: id) {
      for ingredient in existing.ingredients {
  recipes.deleteIngredient(ingredient) }
      for step in existing.steps { recipes.deleteStep(step) }
      recipes.delete(existing)
      try recipes.save()
  }
  ```
  Every one of those calls records a tombstone
  (`SwiftDataRepository.swift:41-44, 109-117`). The recipe id is deterministic
  from the URL and the ingredient and step ids are deterministic from
  `seedKey` plus position (`RecipeImporter.swift:172, 190`), so the same ids
  are re-inserted ten lines later at line 86.
  Evidence: `replace` was added to `RecipeRepository` on 6 November at 00:46
  (commit 6041b0f) for precisely this, and its doc comment at
  Repositories.swift:47-55 states the consequence: "recording it as a deletion
  tells the other phone to remove the recipe and tells the server to refuse
  the replacement... That is how 26 recipes ended up existing on one phone,
  missing on the other, and rejected by the server in between."
  `ImportStore.swift:156` was changed to use it. `AddByLinkStore` was not, and
  has not been touched since 1f60719 on 5 November. The guards save it in the
  normal case - `mise_push_records` refuses only when `deleted_at >=
  updated_at` (supabase/schema.sql:266-271) and `SyncMapper.apply(deletions)`
  checks `updatedAt <= deletedAt` - so a re-paste of a 12-ingredient recipe
  writes 14 permanent, false rows into `mise_deletions` rather than losing the
  recipe. But if the `save()` at line 87 throws, the deletions at line 75 are
  already committed and the recipe is gone from both phones with only "That
  could not be saved" on screen. `supabase/clear-stale-recipe-tombstones.sql`
  exists because stale tombstones in that table already had to be cleared by
  hand once.
  Fix: Replace the four lines with `recipes.replace(existing); try
  recipes.save()`, same as ImportStore.swift:156. One line. Then add a test
  asserting that a re-paste records no `Deletion` rows -
  `MiseTests/ModelContainerTests.swift` already has the equivalent test for
  the import path from commit 6041b0f.

- **Pasting a link for a recipe the file import already brought in makes a second copy** _[costs the user something / fix / one evening]_
  `AddByLinkStore.swift:70` hard-codes `source: "link"` and
  `RecipeWebImporter.build` sets `externalID: url?.absoluteString`
  (RecipeWebImporter.swift:172). So the derived key is
  `import:link:https://cooking.nytimes.com/recipes/1234-pasta-x`. The NYT
  converter uses the numeric id and a different source: `tools/nyt-
  import/src/convert.mjs:118` extracts `/recipes/(\d+)` and `convertLibrary`
  writes `source: 'nyt'`, giving `import:nyt:1234`. Two different
  `StableID.recipe` values for the same NYT page, so two recipes with the same
  title. `AddByLinkStore` checks only `recipes.find(id: id)` and never looks
  at the title or the URL.
  Evidence: 356 recipes, most of them from NYT Cooking, all reachable from the
  paste-a-link screen that the brief says is the thing the owner used most.
  `supabase/find-duplicate-recipes.sql` and `supabase/delete-duplicate-
  recipes.sql` exist for this class of problem, and the second is dated today.
  TODO.md's third open item is a duplicate-recipes item, and
  `DuplicateReconciler` "covers planned meals and grocery items and does not
  look at recipes at all" (DuplicateReconciler.swift, per TODO.md). Nothing
  anywhere closes this loop, and the duplicate is invisible until the library
  list shows the same title twice.
  Fix: Before showing Save, look for an existing recipe whose `sourceURL`
  matches the pasted URL, or whose normalised title matches (the same
  `regexp_replace(lower(trim(title)), '[^a-z0-9]+', ' ')` key that find-
  duplicate-recipes.sql uses). Say so in the preview - "You already have this
  one" - and make Save replace that recipe rather than create a sibling. The
  preview section already exists and is the right place for the sentence.

- **photoNote is written in three branches and read by nothing** _[friction / remove / one evening]_
  /home/user/mise/Mise/Features/Recipes/AddByLinkStore.swift:19-26 (eight
  lines of comment) and 47-55 (nine lines of logic) distinguish three reasons
  a recipe arrived without its picture and store the explanation in
  `photoNote`. No view reads it. `AddByLinkView` does not mention it anywhere
  in its 145 lines.
  Evidence: grep for `photoNote` across the whole repository returns four
  hits, all inside AddByLinkStore.swift itself. It was added on 5 November in
  commit 1f60719, whose message reads "Every step of fetching a photo returns
  nothing on failure and says nothing about why... They are now told apart and
  recorded." Recorded, not shown. The same commit's other half - keeping the
  sheet open on a failed save - did land in the view, at
  AddByLinkView.swift:83-87, so the omission was the unshipped half of a
  shipped change. Two of the three cases are also stated in the comment to no
  longer matter, since the recipe keeps `imageURL` and shows the photo from
  the web (AddByLinkStore.swift:85).
  Fix: Delete the property, its comment and the three branches - 17 lines. If
  one of the three is worth keeping, it is only the first ("This page does not
  publish a picture"), because that one is permanent; show that single line in
  the preview before saving, where it costs nothing and answers the question
  before the save rather than after. Keeping all three recorded and none shown
  is the worst of the options.

- **Every importer throws away the nutrition the sources publish, while the model and the wire format already carry it** _[costs the user something / change / one evening]_
  `Recipe.nutritionPerServing` exists (Mise/Domain/Models/Recipe.swift:43) and
  `SyncMapper` already reads and writes it (SyncMapper.swift:177 and 604). The
  hard half of macros is built. The cheap half is missing at all four entry
  points: `RecipeImporter.ImportedRecipe` has 16 fields and no nutrition
  (RecipeImporter.swift:27-47); `RecipeImporter.build` never sets
  `nutritionPerServing`, so it defaults to nil (lines 141-159);
  `RecipeWebImporter.build(from:url:)` reads nine keys out of the JSON-LD and
  never touches `recipe["nutrition"]` (lines 162-191); and neither `tools/nyt-
  import/src/convert.mjs` nor `tools/mealime-import/src/convert.mjs` mentions
  nutrition at all.
  Evidence: This is not a proposal to build macros. It is the thing that makes
  building them later expensive, which the brief asked to be flagged.
  schema.org `NutritionInformation` is in the same JSON-LD block
  `RecipeWebImporter.parse` already parses, and NYT Cooking publishes it - so
  the field is being read off the wire and discarded, once per recipe, for 169
  recipes. Recovering it later means the whole NYT-FETCH.md ceremony again: a
  subscription, a signed-in Chrome on the owner's Mac, a hand-driven browser
  session, 169 pages at 400ms each. The Mealime side is worse and is one-way.
  `tools/mealime-export/src/normalize.mjs:103` and :127 did rescue nutrition
  (energy, protein, carbs, fat, fiber - see the fixtures at tools/mealime-
  export/test/normalize.test.mjs:42) and it sits in `data/mealime/`, but
  `tools/mealime-import` never carries it into the app's import file. Mealime
  shut down on 2026-10-21, so `data/mealime/` is the last copy of that data in
  existence. If it is lost, those macros cannot be re-fetched from anywhere.
  Fix: Capture only, no UI. Add `nutrition` to `ImportedRecipe` and pass it
  through in `build`; read `recipe["nutrition"]` in `RecipeWebImporter.build`;
  copy `ld.nutrition` in the NYT converter and the already-rescued `nutrition`
  object in the Mealime converter. Nothing displays it. Every recipe imported
  from then on arrives with its macros, and re-running the Mealime converter
  over `data/mealime/` backfills 213 recipes from a file on disk. The NYT
  backfill stays a separate, later decision - but doing nothing now means that
  decision costs a browser session instead of a file read.

- **The import report lives only while the Settings sheet is open** _[friction / fix / one evening]_
  `SettingsView.swift:11` holds the importer as `@State private var importer:
  ImportStore?`, and PlanView.swift:51 presents `SettingsView()` in a sheet.
  The report is a plain property on that store (ImportStore.swift:16) and is
  never written anywhere. Close the sheet and the only record of what an
  import did is gone. grep for `lastImport`, `importLog` or `importedAt`
  across `Mise/` returns nothing.
  Evidence: The brief's question is "how does a person know an import worked".
  Today the answer is: by reading six rows on a sheet, once, in the thirty
  seconds after pressing the button, and never again.
  `ImportStore.importRecipes` runs asynchronously (lines 93-97) and 2436
  ingredient lines take "a few seconds" per the comment at line 89, which is
  long enough for a tired person to swipe away. Separately,
  `SettingsView.swift:111` uses `.onChange(of: importer?.report)` to reload
  the library counts, and `Report` is `Equatable` - so re-importing the same
  file twice produces an identical report and the counts do not reload, which
  is a smaller version of the same silence.
  Fix: Persist the last report - source, date, inserted, replaced, ingredient
  lines, and the new empty-recipe titles from finding 1 - in `UserDefaults`
  and show it in the Import section whenever Settings opens, headed with its
  date. One struct, `Codable`, no new screen. That is also what turns "55
  recipes with no ingredients" from a number he had to find in SQL into a line
  he walks past.

- **One save covers every insert in the file, so a failure halfway leaves the library emptied** _[friction / fix / one evening]_
  `ImportStore.run` commits the replaces at
  /home/user/mise/Mise/Features/Import/ImportStore.swift:163, sweeps orphans
  at 171, then builds and inserts every recipe in the file and commits all of
  them in the single `try recipes.save()` at line 176. If that save throws,
  the replaces are already committed and nothing has been inserted.
  `work(on:)` catches it, sets `report = nil` and shows "The import failed." -
  with no indication that the library it was replacing is now gone.
  Evidence: The author already knows about the hazard in the other direction:
  lines 137-140 say "The deletes are committed before the inserts, because a
  delete and an insert of the same id inside one transaction is asking a
  unique constraint to hold two rows at once." And this path has produced a
  SwiftData surprise before - `Repositories.swift:22-28` records that on
  2026-11-02 a reimport of 213 recipes left 2000 orphaned ingredient rows
  behind. The blast radius is the whole file: 213 Mealime or 169 NYT recipes
  in one save, and `MiseTests/` has no `ImportStoreTests` at all, so nothing
  exercises a partial failure.
  Fix: Save per recipe, or in batches, and count what got in. Then the failure
  message can say "41 of 169 imported, then it stopped" instead of "The import
  failed", and the recovery is re-running the same file rather than wondering
  what state the library is in. The recovery already works because the file is
  still on disk and ids are derived - the problem is only that nobody is told
  what to recover from.

### Cross-cutting: empty states, error states, loading states, and the first-run experience

Works well: Three things here are better than the rest of the app and should
not be touched.
`AddByLinkView` (Mise/Features/Recipes/AddByLinkView.swift:16-30) is the only
screen with a real state machine: `idle / loading / found / failed`, with the
failure rendered in place and the save path deliberately keeping the sheet
open so a failed save does not close and take its explanation with it (lines
77-88). Every other screen in the app should look like this one.
`RecipeThumbnail` (Mise/Features/Recipes/RecipeThumbnail.swift) is the correct
answer to a missing asset: a stable hue derived from the title plus the
recipe's initial, so "no photo" reads as a design rather than a failure. This
matters more than it looks, because all 65 seed recipes have zero photos
(verified: no image/photo/url key on any of them) so a new household sees 65
placeholders on the Recipes tab and it will look fine.
The startup alert in `RootView.swift:87-102` is the one place in the app where
the reasoning about error visibility was done properly, and the comment above
it (lines 79-86) states the rule: "An app that has lost its data has to say so
on the screen it opens on." That rule is right. Most of the findings below are
the same rule not being applied a second time.
Also genuinely good: the `.onChange(of: container.dataVersion)` reload on all
four tabs, `ListError`/`PlanError`/`LinkError` as proper `LocalizedError`
types, the `reduceMotion` guard on the confetti, and the seed resource
integrity (0 unresolved canonical refs, 0 unresolved step refs across 625
ingredient lines and 347 steps).

Biggest thing: Hoist every `problem` render above the empty-vs-populated
branch, and reset the counters in `GroceryListStore.load()`'s catch block.
That is two small edits across six files, and it closes the gap that produced
the week he is angry about. Right now a SwiftData read failure on the List
screen does not show the error it just wrote: it shows "Everything is ticked
off. All 23 items, bought." The error string is written correctly, into
`problem`, and then rendered at GroceryListView.swift:140 inside a builder
that branch never reaches, because the same catch block emptied the collection
that branch is gated on. Four other screens have the identical shape.
This is the reason "four separate bugs in the list screen in one week, none of
which were found by looking at the screen." The screen is built so that it
cannot tell him. He found them by noticing a wrong number because noticing a
wrong number is the only channel left. Fixing the error surface does not add a
feature, does not touch the loop, and turns the next list bug into something
the screen reports instead of something he has to catch by arithmetic in a
supermarket.
The strongest removal, separately, is the 89 staple-seeded pantry rows:
measured from canonical_items.json, 89 of 403 items still carry `isStaple`,
and SeedInstaller.swift:328 still creates a PantryEntry for every one of them
on first launch, 8 of them pre-marked "Low" in orange. Nothing reads any of
them. That is the standing order's last surviving limb, and it is still the
first thing a new household sees on the Pantry tab.

- **A read failure on the grocery list screen reads as "Everything is ticked off"** _[breaks the loop / fix / one evening]_
  `GroceryListStore.load()`
  (Mise/Features/GroceryList/GroceryListStore.swift:80-96) clears `sections`
  in its catch block but leaves `hasList`, `remainingCount` and
  `completedCount` holding whatever the last successful load set them to.
  `GroceryListView.swift:25-50` then picks its branch from exactly those stale
  values: `isEmpty` is now true, `hasList` is still true and `completedCount`
  is still non-zero, so the screen renders the second branch and says
  "Everything is ticked off" / "All 23 items, bought." The `problem` string
  the catch block just wrote is rendered at GroceryListView.swift:140, inside
  `list(store)`, which that branch never reaches.
  Evidence: `hasList = true` is set only in `show(_:)` at line 338, which runs
  only on the success path. The catch at lines 92-95 assigns exactly two
  things: `sections = []` and `problem`. `toggle()` (line 194-203) calls
  `load()` on every tick, so the shopper runs this code path 20 to 40 times
  per shop. The failure message is written, is correct, and is unrenderable in
  the branch it causes.
  Fix: In the catch, reset `hasList = false`, `remainingCount = 0`,
  `completedCount = 0` alongside `sections = []`, so a read failure falls to
  the "No grocery list yet" branch rather than the "you are done" branch. Then
  move the `problem` render out of `list(store)` and into the `Group` at
  GroceryListView.swift:24 so it shows whichever branch wins. This is the
  single cheapest fix in this report and it is in the hero screen.

- **Five of the app's error channels are unreachable for the one failure they were written for** _[costs the user something / fix / one evening]_
  Five screens follow the identical shape: the store's `problem` string is
  rendered inside the populated-content builder, and that builder is gated on
  the collection being non-empty, and the store empties that collection in the
  same catch block that writes the string. So a read failure is the one case
  the message can never appear for. Plan (PlanView.swift:21 gate, :92 render;
  PlanStore.swift:51-52 sets `entries = []` + problem). List
  (GroceryListView.swift:25, :140; GroceryListStore.swift:93-94). Pantry
  (PantryView.swift:16, :74; PantryStore.swift:119-120). Recipes
  (RecipesView.swift:15, :72; RecipesStore.swift:333-334). Categorise
  (CategoriseView.swift:12, :43; CategoriseStore.swift:75-76).
  Evidence: I counted 11 user-facing error channels in the app. 5 are
  structurally unreachable as above. 2 are entirely dead:
  `SettingsStore.loadProblem` is assigned at SettingsStore.swift:39 and no
  view in Mise/Features/Settings/ ever reads it (grep returns only the
  declaration and the two assignments), and the `fileImporter` failure at
  SettingsView.swift:123-127 goes to `print()`, which on a phone is nowhere. 1
  more is two taps away (sync, below). 3 are correct: startupProblem,
  ImportStore.problem, AddByLinkStore.problem. So 7 of 11 cannot reach the
  user. This is the mechanism behind "four bugs in the list screen in one
  week, none of which were found by looking at the screen": the screen is
  built so that it cannot tell you.
  Fix: One change, five files: hoist the `if let problem` render out of the
  populated builder and into the enclosing `Group`/`VStack`, above the empty-
  vs-populated branch. Delete `SettingsStore.loadProblem` or render it.
  Replace the `print()` at SettingsView.swift:126 with the same
  `importer.problem` row that is already there at line 186.

- **A sync failure is invisible on all four tabs, including mid-shop** _[costs the user something / fix / one evening]_
  `SyncStore.problem`, `SyncStore.shortfall` and the engine's
  `.failed(message)` status are rendered only inside `SyncSettingsView`, which
  is a section of `SettingsView`, which is a sheet behind the gear on Plan.
  Grep for "sync" across PlanView, GroceryListView, RecipesView and PantryView
  returns comments only: four hits, all of them the same comment about
  reloading after a sync, and no status indicator of any kind.
  Evidence: `RootView.swift:48-59` runs `syncIfPossible()` every 30 seconds
  for the whole time the app is open, and `SyncStore.sync()` at lines 372-377
  computes a failure message on every one of those rounds and assigns it to
  `problem`. The app therefore already knows, up to 120 times an hour, that
  sync is failing, and discards it unless the Settings sheet happens to be
  open. `shortfall` (SyncStore.swift:85-91) is the message written after 190
  of the owner's recipes were silently refused by the server for weeks; it is
  Settings-only too. The scenario in the brief, a sync failure mid-shop, is
  exactly this: the wife ticks 25 items in a supermarket with no signal, none
  of it reaches the other phone, and nothing on the List tab says so.
  Fix: One line of state on the List screen only: when `engine.status` is
  `.failed` or `shortfall` is non-nil, put a single non-blocking row at the
  top of the list saying the other phone is not being reached and when it last
  was. Not a banner on four tabs, not a modal. The List tab is the only one
  where the cost of not knowing is real. The reasoning is already written down
  in RootView.swift:79-86; it just was not applied to sync.

- **A new household's Pantry tab opens with 89 rows it never entered, and nothing reads any of them** _[costs the user something / remove / one evening]_
  `SeedInstaller.installStaplePantryEntries`
  (Mise/App/Seeding/SeedInstaller.swift:328) still loops every catalogue item
  with `isStaple` and inserts a `PantryEntry` for each. The catalogue still
  carries 89 of them. So the first launch of a lent copy creates 89 pantry
  rows, 8 of which `startingStatus(for:)` (line 394) marks `.low`, which
  `PantryRow` tints orange. Nothing then reads them:
  `GroceryListStore.makeGenerator()` (lines 379-399) passes neither
  `pantryHave` nor `pantryRestock`, and `isStaple` itself is now read for
  exactly two purposes, seeding these rows and replicating the flag over the
  wire (SyncMapper.swift:146, :539).
  Evidence: Measured from Mise/Resources/canonical_items.json: 403 items, 89
  with `isStaple: true`. Of those, 8 fall in perishable aisles and are seeded
  `.low` (butter, eggs, milk, parmesan, frozen peas, garlic, scallions, yellow
  onion); 81 are seeded `.have`. Git history: 89 staples before 72e7071, 124
  after it, 89 after fd612d9 "Take back the thirty-five staples nobody asked
  for". The take-back restored the previous 89, it did not reach zero. So on
  day one the app asserts eight specific facts about a stranger's kitchen that
  it invented, colours them orange as if they need attention, and acts on none
  of them. This is the last surviving limb of the standing order.
  Fix: Delete `installStaplePantryEntries` and `withdrawStaplesNobodyWanted`,
  and drop `isStaple` from the catalogue resource, the model and the wire. A
  new household's Pantry then opens on its own empty state, which is the
  truth. If the pantry stays at all, it should start empty and fill only from
  what somebody typed.

- **The two pantry empty states promise the behaviour that was switched off for dropping the pasta** _[costs the user something / fix / one evening]_
  `GroceryListView.swift:45`, the first thing a new household reads about the
  hero feature: "Mise merges what the recipes share, leaves out what is
  already in your pantry, and sorts the rest by aisle."
  `PantryView.swift:103`: "Track what you keep on hand and Mise leaves it off
  the grocery list, so salt and olive oil stop showing up every week." Neither
  is true. The doc comments say it too (PantryView.swift:3-7,
  PantryStore.swift:6-8).
  Evidence: Commit 1094d6f "The pantry does not touch the list, in either
  direction". `GroceryListStore.makeGenerator()` at lines 379-399 carries a
  14-line comment explaining precisely why rule 4 is off, and the sentence in
  it is "Two dinners produced a list that did not mention spaghetti." So the
  app's own empty-state copy is advertising, to a brand-new user, the exact
  behaviour that produced a pasta dinner with no pasta on the list. A user who
  reads line 45 and believes it will under-buy on purpose.
  Fix: Rewrite both strings to what the app does: the list is the ingredients
  of the planned meals, merged and sorted by aisle, and you tick off what you
  already have. Delete the pantry clause from both. Fix the two doc comments
  in the same pass so the next reader is not told the old story.

- **No loading state on Plan, List, Recipes or Categorise, and Categorise asserts success before it has read anything** _[friction / fix / one evening]_
  Four screens render a confident empty state while `store == nil`, that is,
  before their `.task` has built the store and called `load()`.
  `CategoriseView.swift:12-20` is the worst: the `else` branch is a green
  checkmark and "Everything is categorized" / "Every ingredient in your
  recipes matches a grocery item, so the list can merge them properly." That
  is a positive claim about the whole library, shown before a single fetch.
  PlanView, GroceryListView and RecipesView do the same with a milder claim.
  Evidence: Two `ProgressView`s exist in the whole app: `PantryView.swift:21`
  and `SyncSettingsView.swift:30`. Pantry is the one tab with a loading state
  and it is the least important one. `AddByLinkView` has a real `.loading`
  case. Plan, List, Recipes and Categorise have none, so `store == nil` and
  "genuinely empty" are the same picture on all four.
  Fix: Add the third branch PantryView already has: `if store == nil {
  ProgressView() }` on Plan, List and Recipes. For Categorise, never show
  "Everything is categorized" until a load has succeeded, and while the store
  is nil show nothing rather than a claim.

- **29 error strings paste the raw Swift error at the user; the two messages written for humans are unreachable** _[friction / fix / one evening]_
  Twenty-nine of the app's `problem` assignments end in `\(error)`, so a tired
  person at 6pm gets "This week's plan could not be read." followed by a
  SwiftData error dump. Worse, `"\(error)"` on an enum uses
  `String(describing:)`, not `localizedDescription`, so a thrown
  `PlanError.noHousehold` renders as the five letters of its case name.
  `PlanStore.swift:152-157` and `GroceryListStore.swift:453-458` both define
  that case with `errorDescription` = "Mise has not finished setting up. Close
  the app and open it again." That is the only actionable error message in the
  app and it is dead at every call site.
  Evidence: 36 string literals in Mise/ contain `\(error)`; 29 of them are
  assignments to a `problem`/`loadProblem`/`startupProblem` that a view
  renders. The two `LocalizedError` enums whose messages this swallows are
  thrown from `PlanStore.householdID()` and `GroceryListStore.householdID()`,
  which is exactly the first-run case where seeding has not yet created the
  household, so the one message written for the first-run failure is the one
  guaranteed never to appear.
  Fix: Everywhere a `problem` is assigned, use `(error as?
  LocalizedError)?.errorDescription ?? "<plain sentence>"`, the pattern
  SyncStore.swift:147 and AddByLinkView.swift:141 already use. Drop the raw
  interpolation from the user-facing string entirely; if the dump is wanted
  for debugging, it belongs in the Details disclosure in Settings, not on the
  Plan screen.

- **The explanation for a short list never reaches the phone that shops** _[costs the user something / fix / one evening]_
  `mealsWithoutIngredients` is assigned in exactly one place,
  `GroceryListStore.regenerate()` at line 107. `load()` never sets it. So the
  "No ingredients recorded" section at GroceryListView.swift:150-160, which is
  the app's only account of why three planned meals produced one meal's worth
  of shopping, exists only in the memory of the store instance that pressed
  "Make the list".
  Evidence: grep for `mealsWithoutIngredients` returns 6 hits: the declaration
  (line 48), the one assignment (line 107), the view's three (lines 150-152),
  and the generator's own. Consequences, in order of how much they cost: the
  wife's phone receives the list over the wire and only ever calls `load()`,
  so she never sees the warning at all, and she is the one who shops and does
  not plan. And on the planning phone it is gone after the next relaunch while
  the short list remains.
  Fix: Persist it. The cheapest version is a field on `GroceryList` written
  during regenerate and read by `show(_:)`, which then also syncs to the other
  phone. The next-cheapest is for `load()` to recompute it from the current
  plan the way `regenerate()` does. Either way the warning should be a
  property of the list, not of the session that made it.

- **The app's own "the database changed under this screen" mechanism is wired to sync and nothing else** _[friction / fix / one evening]_
  `AppContainer.dataChanged()` (AppContainer.swift:120-122) bumps
  `dataVersion`, which all four tabs watch in order to reload. It has exactly
  one call site: `SyncStore.swift:370`, and only `if engine.lastReceived > 0`.
  Seeding does not call it. Writes made from another screen's store do not
  call it. On a phone with no sync configured, `dataVersion` never moves for
  the life of the install.
  Evidence: grep for `dataChanged()` returns the definition and one call. Two
  consequences follow. First run: `seedIfNeeded()` (AppContainer.swift:85-112)
  inserts 403 canonical items, 65 recipes, 625 ingredients, 347 steps and 89
  pantry entries synchronously on the main actor and tells no screen, so any
  tab whose `.task` wins the race against it shows an empty state that nothing
  will refresh. Steady state: `RecipesView.add` (RecipesView.swift, `private
  func add`) writes through its own `PlanStore` instance, so `PlanView`'s
  separate store at PlanView.swift:13 holds stale `entries` and nothing in the
  code reloads it. Returning to Plan after adding a dinner depends on SwiftUI
  re-running a `.task` in a `TabView` that keeps its tabs alive, which is not
  a documented guarantee and is the primary loop.
  Fix: Call `dataChanged()` at the end of `seedIfNeeded()`, and from any store
  write that another screen displays, starting with
  `PlanStore.add/remove/clear`. The mechanism and the comment explaining it
  (AppContainer.swift:44-48) are already right; they are just connected to one
  of several writers.

- **Five of the six Preferences rows are read by nothing but their own label** _[friction / remove / one evening]_
  `SettingsView.swift:35-48` shows Menu type, Restrictions, Dislikes,
  Servings, Units and Weeknight cap, with a footer promising "Changing these,
  rearranging your store aisles, and inviting someone else to the household
  are all still to come." Of the six, only Servings is read by any behaviour.
  Evidence: Traced each field across Mise/: `menuType` is written at
  SeedInstaller.swift:98 and read only at SettingsView.swift:37.
  `restrictions`: written at :99, read only at :38. `dislikedIngredients`:
  written at :100, read only at :39. `maxWeeknightMinutes`: read only at :42,
  never written outside the model default. `units`: written at :102, read
  nowhere. `weekStartsOn`: zero reads outside the model and the sync mapper.
  Only `defaultServings` has a real consumer (PlanStore.swift:149). This
  household is two of four eating fish but not meat, and the screen displays
  "Menu type: Pescetarian" and "Dislikes: olives" as if they were in force.
  Nothing filters a single recipe by either.
  Fix: Delete the five decorative rows and the footer that promises to make
  them editable, which would be building a second feature. Keep Servings, and
  move it next to where it is used. A read-only row that states a preference
  the app ignores is worse than no row: it is the app telling the household it
  is accommodating them when it is not.

- **Settings opens, for the lent household, on an import they can never use** _[friction / remove / one evening]_
  `SettingsView.swift:16-20` puts `importSection` first, above everything,
  with a comment saying it is "the only thing in Settings anyone comes here to
  do." For the second household it is the one thing they can never do: the
  import file is produced by `tools/mealime-import`, which runs on the owner's
  own machine against data the owner must not redistribute.
  Evidence: `importFooter` (SettingsView.swift:198-204) tells a stranger with
  zero waiting files to "Put a Mise recipe import file in Mise's folder" and
  that is the first paragraph of prose in Settings. CLAUDE.md:32-35 states the
  rule that makes this impossible for them. Meanwhile the thing that screen
  should lead with for a new household, "Categorize ingredients" at lines
  63-71, is four sections down and carries no count:
  `CategoriseStore.pending.count` exists and `uncategorisedIngredients()` is
  already a repository method (Repositories.swift:62), but `SettingsStore`
  loads three counts and not that one, so the app never says there is work
  waiting. That is the whole answer to "a recipe whose ingredients do not
  resolve": the fix exists, two taps deep, with nothing anywhere indicating it
  is needed.
  Fix: Demote the import section below Household, or hide it when `waiting` is
  empty and no import has ever run on this device. Add the uncategorised count
  to `SettingsStore.load()` and show it as a badge on the Categorize row, and
  suppress the row when the count is zero.

- **The recipe detail hero image cannot tell loading apart from failed, and shows a blank 200pt band for both** _[polish / fix / one evening]_
  `RecipeDetailView.swift:35-45` uses the two-closure `AsyncImage`, whose
  placeholder closure serves both the loading state and the failure state,
  with `Color.clear` in a fixed `.frame(height: 200)`. A recipe with an
  `imageURL` and no bytes therefore opens with an empty 200-point band, and if
  the fetch fails that band stays empty forever.
  Evidence: That case is the common one on the second phone, not an edge: the
  comment at RecipeThumbnail.swift:20-24 states that a recipe arriving over
  the wire has an address and no bytes because the wire does not send
  pictures, and separately that NYT images were never downloaded.
  `RecipeThumbnail` solves this correctly with its coloured-initial
  placeholder; `RecipeDetailView` does not reuse it and falls back to clear.
  Fix: Use `RecipeThumbnail`'s placeholder, or the
  `AsyncImage(url:transaction:content:)` form so `.failure` can collapse the
  section entirely rather than reserving 200 points for nothing. A recipe with
  no usable photo should start at its title.

- **The confetti fires for deleting the last item, and on the phone that is not shopping** _[polish / fix / one evening]_
  `GroceryListView.swift:108-115` triggers on `store?.remainingCount` crossing
  from above zero to zero. Nothing distinguishes the cause. Swipe-deleting the
  last unchecked row takes `remainingCount` to zero and sets off a three-
  second celebration; so does a 30-second sync round that receives the other
  person's final tick, on a phone sitting on a kitchen counter.
  Evidence: `remainingCount` is recomputed in `show(_:)` (line 339) and `show`
  is called from `load()`, which runs from `toggle()`, `delete()`, the
  `.task`, and the `dataVersion` onChange that fires after every sync receive.
  Only one of those four paths is the shopper finishing.
  Fix: Fire it only from the tick path: set a flag in `toggle()` when the
  toggle is the one that takes `remainingCount` to zero, and have the view
  watch that instead of the count. Low stakes, but it is a state nobody
  designed and the cheapest kind to get right.

- **The documented first-run recipe count is wrong in four places** _[polish / fix / one evening]_
  Three documents and the resource file's own note say a new household starts
  with 45 recipes. The file holds 65.
  Evidence: Counted from Mise/Resources/seed_recipes.json: 65 recipes, 625
  ingredient lines, 347 steps, 20 tagged `standby`. The file's own `note`
  field says "Section 5.1 asks for 40 to 60; this batch brings it to 45."
  CLAUDE.md:35 says 45. TESTERS.md:86 and TESTERS.md:149 both say 45, and
  TESTERS.md is the document the other household is handed.
  RecipesView.swift:3 says "427 recipes" and RecipesStore comments reference
  356 and 447; for a lent copy the number is 65.
  Fix: Update the four strings to 65. Worth doing in the same pass as anything
  else in TESTERS.md, because it is the one number the other household checks
  against what they see, and the Recipes tab is where they check it.
