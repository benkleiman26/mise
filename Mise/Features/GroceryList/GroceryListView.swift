import SwiftUI

/// The hero screen. One list for the week, merged, aisle by aisle, in the order
/// the household walks the store. Section 5.3.
struct GroceryListView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store: GroceryListStore?
    @State private var isAddingItem = false
    @State private var newItem = ""
    @State private var showing: GroceryItem?
    @State private var isCelebrating = false

    /// Two states, said plainly: what is left to buy, or the whole list.
    private var showsEverything: Binding<Bool> {
        Binding(
            get: { store?.showsCompleted ?? false },
            set: { store?.showsCompleted = $0 }
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if let store, !store.isEmpty {
                    // The problem goes inside, as a banner above the rows,
                    // because a list that is still on screen is still worth
                    // shopping from and the refusal says so in as many words.
                    list(store)
                } else if let store, let problem = store.problem {
                    // Ahead of the two empty states, not inside one of them.
                    //
                    // The error used to be rendered inside `list(store)`,
                    // which only runs when there are rows to show, and a
                    // failed read clears the rows. So the one message written
                    // for the failure sat in the one branch the failure
                    // cannot reach, and what the screen showed instead was
                    // "Everything is ticked off", from counters the catch had
                    // left untouched.
                    ContentUnavailableView {
                        Label("Something went wrong", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(problem)
                    } actions: {
                        Button("Try again") { store.load() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if let store, store.hasList, store.completedCount > 0 {
                    // Not the same as having no list, and saying so matters:
                    // offering "Make the list" to somebody who has just
                    // finished the shop would throw away what they did.
                    ContentUnavailableView {
                        Label("Everything is ticked off", systemImage: "checkmark.circle")
                    } description: {
                        Text(store.completedCount == 1
                             ? "One item, bought."
                             : "All \(store.completedCount) items, bought.")
                    } actions: {
                        Button("Show completed items") { store.showsCompleted = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    ContentUnavailableView {
                        Label("No grocery list yet", systemImage: "checklist")
                    } description: {
                        Text("Plan some meals, then tap Make the list. Mise merges what the recipes share and sorts it by aisle.")
                    } actions: {
                        Button("Make the list") { store?.regenerate() }
                            .buttonStyle(.borderedProminent)
                            .disabled(!(store?.hasPlannedMeals ?? true))
                    }
                }
            }
            .navigationTitle("List")
            .toolbar {
                // Always here, never conditional.
                //
                // It used to appear only once something had been ticked, and
                // SwiftUI does not reliably re-evaluate a toolbar item behind
                // a condition: it was built while the store was still nil and
                // never came back. The only way to show the ticked items was
                // the button on the finished screen, which is one way, so the
                // list could be switched on and not off.
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Show", selection: showsEverything) {
                            Text("To buy").tag(false)
                            Text("All").tag(true)
                        }
                    } label: {
                        Label(
                            "Show",
                            systemImage: (store?.showsCompleted ?? false)
                                ? "line.3.horizontal.decrease.circle.fill"
                                : "line.3.horizontal.decrease.circle"
                        )
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newItem = ""
                        isAddingItem = true
                    } label: {
                        Label("Add an item", systemImage: "plus")
                    }
                }
            }
            .alert("Add an item", isPresented: $isAddingItem) {
                TextField("Dish soap, 2 lemons", text: $newItem)
                Button("Add") {
                    store?.addManual(newItem)
                    newItem = ""
                }
                Button("Cancel", role: .cancel) { newItem = "" }
            } message: {
                Text("Anything you add by hand stays on the list when you make it again.")
            }
            .sheet(item: $showing) { item in
                if let store {
                    GroceryItemDetail(item: item, store: store) { showing = nil }
                }
            }
        }
        .overlay {
            if isCelebrating { Confetti() }
        }
        // The last item, not an empty list: a week with nothing on it has not
        // been shopped for. And only on the way to zero, so re-showing the
        // ticked ones and hiding them again does not set it off twice.
        .onChange(of: store?.remainingCount) { was, now in
            guard let was, let now, was > 0, now == 0, !reduceMotion else { return }
            isCelebrating = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                isCelebrating = false
            }
        }
        .task {
            if store == nil {
                store = GroceryListStore(
                    lists: container.groceryLists,
                    plans: container.mealPlans,
                    recipes: container.recipes,
                    canonicalItems: container.canonicalItems,
                    pantry: container.pantry,
                    households: container.households
                )
            }
            store?.load()
        }
        // A sync that arrives while this screen is open changes the database
        // underneath a view built from an earlier fetch. Without this the
        // list keeps showing what it showed and the sync looks broken.
        .onChange(of: container.dataVersion) {
            store?.load()
        }
    }

    @ViewBuilder
    private func list(_ store: GroceryListStore) -> some View {
        List {
            // Loud enough to read. It was a grey footnote, which is how a
            // list that refused to rebuild looked exactly like a list that
            // had rebuilt.
            if let problem = store.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }

            // A recipe with no ingredients recorded puts a meal on the week
            // and nothing on the list. Saying nothing about it is how three
            // recipes planned become one recipe's worth of shopping with no
            // account of the other two.
            if !store.mealsWithoutIngredients.isEmpty {
                Section {
                    ForEach(store.mealsWithoutIngredients, id: \.self) { title in
                        Text(title).font(.footnote)
                    }
                } header: {
                    Label("No ingredients recorded", systemImage: "exclamationmark.triangle")
                } footer: {
                    Text("These are on the plan and added nothing here. The recipes came in as a title and a photo with no ingredient list, so there is nothing to shop for.")
                }
            }

            ForEach(store.sections) { section in
                Section {
                    ForEach(section.items, id: \.id) { item in
                        row(item, in: store)
                    }
                    .onDelete { offsets in
                        let doomed = offsets.map { section.items[$0] }
                        for item in doomed { store.delete(item) }
                    }
                } header: {
                    Text(section.title)
                }
            }

            Section {
                Button {
                    store.regenerate()
                } label: {
                    Label("Make the list again", systemImage: "arrow.clockwise")
                }
                .disabled(!store.hasPlannedMeals)
            } footer: {
                Text(store.hasPlannedMeals
                     ? "\(footerText(store)) Tap the right of a row to edit it or see which meals need it."
                     : "Nothing is planned for this week yet, so there is nothing to make a list from. "
                       + "Tap the right of a row to edit it or see which meals need it.")
            }
        }
    }

    /// Two halves. The left one ticks, the right one opens.
    ///
    /// It used to be a tap to tick and a long press to open, on the reasoning
    /// that ticking happens fifty times in a shop and asking what a line is
    /// for happens rarely. The reasoning was right and the gesture was wrong:
    /// a long press has nothing on screen to say it exists, and a long press
    /// that does not quite register is a tap, so every attempt to open an item
    /// ticked it off instead. The owner reported exactly that, twice.
    ///
    /// A chevron was added and did not fix it, because the chevron is a
    /// chevron-sized target in a row-sized gesture.
    ///
    /// So the row is split. The circle and the words tick it off, which is
    /// still the whole left side and still the thing done fifty times. The
    /// trailing strip, at least 72 points of it, opens the item. A child
    /// view's tap wins over its parent's, so the two do not fight.
    private func row(_ item: GroceryItem, in store: GroceryListStore) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(item.isChecked ? Color.accentColor : .secondary)
                    .imageScale(.large)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayName)
                        .strikethrough(item.isChecked)
                        .foregroundStyle(item.isChecked ? .secondary : .primary)
                    if let detail = amount(item) {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                // Animated, because the row is about to leave the list and a
                // row that vanishes without moving reads as a glitch.
                withAnimation { store.toggle(item) }
            }

            HStack(spacing: 6) {
                if item.isManual {
                    Image(systemName: "hand.raised")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 10)
            .padding(.leading, 12)
            .frame(minWidth: 72, alignment: .trailing)
            .contentShape(Rectangle())
            .onTapGesture { showing = item }
            .accessibilityLabel("Edit \(item.displayName)")
            .accessibilityHint("Shows which meals need it")
        }
    }

    private func amount(_ item: GroceryItem) -> String? {
        item.quantities.isEmpty ? nil : item.formatted
    }

    private func footerText(_ store: GroceryListStore) -> String {
        let remaining = store.remainingCount
        let made = store.generatedAt.map { date in
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            return "Made \(formatter.localizedString(for: date, relativeTo: .now))."
        } ?? ""

        let left = remaining == 0
            ? "Everything is ticked off."
            : remaining == 1 ? "1 item left." : "\(remaining) items left."

        let ticked = store.completedCount == 0 || store.showsCompleted
            ? ""
            : store.completedCount == 1
                ? "1 ticked off, not shown."
                : "\(store.completedCount) ticked off, not shown."

        return [left, ticked, made].filter { !$0.isEmpty }.joined(separator: " ")
    }
}


/// One line on the list, and everything a person wants to do to it.
///
/// It was read only, which made it a dead end: the one place in the app that
/// shows what a line is and why it is there, with no way to fix a name the
/// parser got wrong, an amount that is not what the shop sells, or an aisle
/// that is wrong because nothing in the grocery table had heard of acai.
///
/// Edits are collected here and written once, on Done. Writing per keystroke
/// would stamp the record twelve times for one correction and hand the other
/// phone twelve changes to take.
/// Why a line is here when nothing in the week asked for it.
private func reasonWithoutAMeal(_ item: GroceryItem) -> String {
    if item.isManual { return "You added this one yourself." }
    return "Nothing in this week's plan, so this came from an earlier list."
}

private struct GroceryItemDetail: View {
    let item: GroceryItem
    let store: GroceryListStore
    let onDone: () -> Void

    @State private var name = ""
    @State private var amount = ""
    @State private var aisle: Aisle = .other
    @State private var hasRead = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Item", text: $name)
                    TextField("Amount", text: $amount)
                        .textInputAutocapitalization(.never)
                    Picker("Aisle", selection: $aisle) {
                        ForEach(Aisle.allCases, id: \.self) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    // A pushed list rather than a floating menu. Eighteen
                    // aisles in a menu opens somewhere in the middle, scrolled,
                    // with no top or bottom in sight, and reads as a short list
                    // that is missing the one you wanted.
                    .pickerStyle(.navigationLink)
                } footer: {
                    // Says what the amount field actually accepts rather than
                    // what would be nice: it reads a number and a unit, so
                    // "a bunch" clears it instead of meaning anything.
                    Text(item.canonicalItemID == nil
                         ? "An amount needs a number: 2, 500 g, 1 bunch."
                         : "An amount needs a number: 2, 500 g, 1 bunch. Changing the aisle moves this item for good, on every list and on the other phone.")
                }

                Section("Needed for") {
                    let meals = store.meals(for: item)
                    if meals.isEmpty {
                        // Three ways a line can have no meal behind it, and
                        // they are not the same fact. Saying "an earlier list"
                        // about the standing order was wrong and read as the
                        // app inventing groceries.
                        Text(reasonWithoutAMeal(item))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(meals, id: \.self) { meal in
                            Text(meal)
                        }
                    }
                }

                Section {
                    Button(role: .destructive) {
                        store.delete(item)
                        onDone()
                    } label: {
                        Text("Remove from the list")
                    }
                }
            }
            .navigationTitle(name.isEmpty ? item.displayName : name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onDone() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        store.update(item, name: name, amount: amount, aisle: aisle)
                        onDone()
                    }
                }
            }
            .onAppear {
                // Once. A reappear after the keyboard moves would otherwise
                // throw away what has been typed.
                guard !hasRead else { return }
                hasRead = true
                name = item.displayName
                amount = item.quantities.isEmpty ? "" : item.formatted
                aisle = item.aisle
            }
        }
        // Large as well, because half a screen with a keyboard over it leaves
        // room for about one field.
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    GroceryListView()
        .environment(AppContainer(inMemory: true))
}
