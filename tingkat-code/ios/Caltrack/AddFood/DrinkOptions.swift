import CaltrackCore
import SwiftUI

/// How a kopi or teh was ordered.
struct DrinkSection<Servings: View>: View {
    @Binding var order: DrinkOrder
    @ViewBuilder var servings: Servings
    /// The largest text sizes only have room for the shorter labels.
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var short

    var body: some View {
        Section {
            Picker("Drink", selection: $order.base) { ForEach(DrinkOrder.Base.allCases, id: \.self) { Text($0.rawValue.capitalized) } }
            Picker("Milk", selection: $order.milk) { ForEach(DrinkOrder.Milk.allCases, id: \.self) { Text(short ? $0.shortTitle : $0.title) } }
            Picker("Sugar", selection: $order.sugar) { ForEach(order.sugars, id: \.self) { Text($0.title) } }
            Toggle("Iced (Peng)", isOn: $order.iced)
            Picker("Size", selection: $order.large) {
                Text((short ? "" : "Regular, ") + "\(order.ml(large: false).whole) ml").tag(false)
                Text((short ? "" : "Large, ") + "\(order.ml(large: true).whole) ml").tag(true)
            }
            servings
        } footer: {
            if order.milk == .condensed { Text("Condensed milk is already sweet, so kosong needs C or O.") }
        }
    }
}

extension DrinkOrder.Milk {
    fileprivate var title: String {
        switch self { case .condensed: "Condensed"; case .evaporated: "Evaporated (C)"; case .none: "None (O)" }
    }

    fileprivate var shortTitle: String {
        switch self { case .condensed: "Condensed"; case .evaporated: "Evaporated"; case .none: "None" }
    }
}

extension DrinkOrder.Sugar {
    fileprivate var title: String {
        switch self { case .normal: "Normal"; case .less: "Siew dai"; case .none: "Kosong" }
    }
}

/// The credit the Health Promotion Board asks for wherever its figures are used.
struct HPBSource: View {
    var title = "Source"

    var body: some View {
        Section {
            Link("Health Promotion Board, SG FoodID", destination: Kopitiam.link)
        } header: {
            Text(title)
        } footer: {
            Text("Contains information from Singapore Food Insights Database (SG FoodID) accessed on \(Kopitiam.shared.accessed.date.formatted(date: .long, time: .omitted)) from Health Promotion Board, which is made available under the terms found at the link above. It is provided “as is” and has inherent limitations, with no warranty that it is accurate or complete.")
        }
    }
}
