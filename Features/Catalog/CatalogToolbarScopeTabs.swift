import SwiftUI

enum CatalogScopeTab: CaseIterable, Identifiable, Hashable {
    case all, formula, cask, npm

    var id: Self { self }

    var scope: CatalogScope {
        switch self {
        case .all: .all
        case .formula, .cask: .homebrew
        case .npm: .npm
        }
    }

    var subtype: LibraryHomebrewSubtype {
        switch self {
        case .formula: .formula
        case .cask: .cask
        case .all, .npm: .all
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .all: "All"
        case .formula: "Formula"
        case .cask: "Cask"
        case .npm: "NPM"
        }
    }
}

struct CatalogScopeTabActions {
    let selected: CatalogScopeTab
    let select: (CatalogScopeTab) -> Void
}

struct CatalogToolbarScopeTabs: View {
    let actions: CatalogScopeTabActions

    var body: some View {
        GlassCategoryPicker(
            selection: Binding(get: { actions.selected }, set: { actions.select($0) }),
            label: "Library Scope"
        ) { $0.title }
    }
}
