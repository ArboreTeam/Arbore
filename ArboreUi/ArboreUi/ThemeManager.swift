import SwiftUI
import Foundation
import UIKit

class ThemeManager: ObservableObject {
    @Published var useSystemTheme: Bool {
        didSet { UserDefaults.standard.set(useSystemTheme, forKey: "useSystemTheme") }
    }
    @Published var manualDarkMode: Bool {
        didSet { UserDefaults.standard.set(manualDarkMode, forKey: "manualDarkMode") }
    }
    @Published var selectedColorScheme: String {
        didSet {
            UserDefaults.standard.set(selectedColorScheme, forKey: "selectedColorScheme")
        }
    }
    @Published var dynamicTypeSize: Double {
        didSet { UserDefaults.standard.set(dynamicTypeSize, forKey: "dynamicTypeSize") }
    }
    
    init() {
        self.useSystemTheme = UserDefaults.standard.object(forKey: "useSystemTheme") as? Bool ?? true
        self.manualDarkMode = UserDefaults.standard.bool(forKey: "manualDarkMode")
        self.selectedColorScheme = UserDefaults.standard.string(forKey: "selectedColorScheme") ?? "Default"
        self.dynamicTypeSize = UserDefaults.standard.double(forKey: "dynamicTypeSize") != 0.0 ? UserDefaults.standard.double(forKey: "dynamicTypeSize") : 1.0
    }
    
    var colorScheme: ColorScheme? { useSystemTheme ? nil : (manualDarkMode ? .dark : .light) }
    
    // Mapping du slider (0.8...1.5) vers DynamicTypeSize pour affecter toute l'app
    var mappedDynamicTypeSize: DynamicTypeSize {
        let v = dynamicTypeSize
        switch v {
        case ..<0.85: return .xSmall
        case ..<0.95: return .small
        case ..<1.05: return .medium
        case ..<1.15: return .large
        case ..<1.25: return .xLarge
        case ..<1.35: return .xxLarge
        case ..<1.45: return .xxxLarge
        case ..<1.55: return .accessibility1
        default: return .accessibility2
        }
    }
    
    // MARK: - Couleurs
    //
    // Les accesseurs couleur ont été retirés : il n'y a plus qu'un vocabulaire,
    // `ArboreDesign.Colors`, et les vues le lisent directement. `adjust()` et
    // ses matrices de daltonisme ont migré dans `ArboreDesign.Colors`, où elles
    // restent inactives — voir le commentaire qui les accompagne.

    // MARK: - Design Tokens — Spacing & Shape
    var cardCornerRadius: CGFloat { ArboreDesign.Radius.large }
    var heroCornerRadius: CGFloat { ArboreDesign.Radius.image }

    func pageTitle(size: CGFloat = 34) -> Font {
        .system(size: size, weight: .bold)
    }

    func sectionTitle(size: CGFloat = 22) -> Font {
        .system(size: size, weight: .semibold)
    }

    func cardTitle(size: CGFloat = 17) -> Font {
        .system(size: size, weight: .semibold)
    }

    func bodyText(size: CGFloat = 15) -> Font {
        .system(size: size, weight: .regular)
    }
}
