import SwiftUI
import UIKit

// MARK: - iOS 15.6 Compatibility (deployment target lowered from 16.0)
// Every iOS 16+ API the app uses is routed through these helpers:
// iOS 16+ keeps the native implementation, iOS 15.6 gets the closest fallback.

// MARK: Task.sleep(for:) -> nanoseconds (Duration is iOS 16+; iOS 15 only has nanoseconds)

/// Throwing variants that rethrow cancellation like `Task.sleep(for:)` does.
enum CompatSleep {
    static func milliseconds(_ ms: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(max(0, ms) * 1_000_000))
    }

    static func seconds(_ s: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(max(0, s) * 1_000_000_000))
    }
}

// MARK: Scroll / sheet / toolbar modifiers

extension View {
    /// iOS 16+ `.scrollIndicators(.hidden)`; plain no-op on iOS 15 (indicators stay visible there).
    @ViewBuilder
    func compatScrollIndicatorsHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollIndicators(.hidden)
        } else {
            self
        }
    }

    /// iOS 16+ `.scrollDismissesKeyboard(.immediately)`; ends editing on drag via UIKit on iOS 15.
    @ViewBuilder
    func compatScrollDismissesKeyboard() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.immediately)
        } else {
            self.simultaneousGesture(
                DragGesture(minimumDistance: 8).onChanged { _ in
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            )
        }
    }

    /// iOS 16+ `.scrollDismissesKeyboard(.interactively)`; same drag fallback on iOS 15.
    @ViewBuilder
    func compatScrollDismissesKeyboardInteractively() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.interactively)
        } else {
            self.simultaneousGesture(
                DragGesture(minimumDistance: 8).onChanged { _ in
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            )
        }
    }

    /// iOS 16+ `.scrollContentBackground(.hidden)`; no-op on iOS 15 (List chrome styled by appearance instead).
    @ViewBuilder
    func compatScrollContentBackgroundHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }

    /// iOS 16+ `.toolbar(.hidden, for: .navigationBar)`; deprecated `navigationBarHidden` on iOS 15.
    @ViewBuilder
    func compatToolbarHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbar(.hidden, for: .navigationBar)
        } else {
            self.navigationBarHidden(true)
        }
    }

    /// iOS 16+ `.toolbar(.hidden, for: .tabBar)`; no-op on iOS 15 (system TabBar is unused; app draws its own).
    @ViewBuilder
    func compatTabBarHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbar(.hidden, for: .tabBar)
        } else {
            self
        }
    }

    /// iOS 16+ `.toolbarColorScheme(_:for: .navigationBar)`; no-op on iOS 15.
    @ViewBuilder
    func compatToolbarColorScheme(_ colorScheme: ColorScheme?) -> some View {
        if #available(iOS 16.0, *) {
            self.toolbarColorScheme(colorScheme, for: .navigationBar)
        } else {
            self
        }
    }

    /// iOS 16+ View-level `.fontWeight(_:)`; on iOS 15 no-ops (glyphs stay at inherited weight).
    @ViewBuilder
    func compatFontWeight(_ weight: Font.Weight) -> some View {
        if #available(iOS 16.0, *) {
            self.fontWeight(weight)
        } else {
            self
        }
    }

    /// iOS 16+ `.presentationDetents(_:)`; iOS 15 shows the sheet at the system default height.
    @ViewBuilder
    func compatPresentationDetents(_ detents: CompatDetents) -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents(detents.native)
        } else {
            self
        }
    }

    /// iOS 16+ `.presentationDragIndicator(_:)`; no-op on iOS 15.
    @ViewBuilder
    func compatPresentationDragIndicator(_ visibility: Visibility = .visible) -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDragIndicator(visibility)
        } else {
            self
        }
    }
}

// MARK: Sheet detents (PresentationDetent type itself is iOS 16+)

/// Version-neutral detent set so `Set<PresentationDetent>` can stay out of iOS-15-visible signatures.
struct CompatDetents: ExpressibleByArrayLiteral, Equatable {
    enum Kind: Equatable { case medium, large, height(CGFloat) }
    let kinds: [Kind]

    init(kinds: [Kind]) { self.kinds = kinds }
    init(arrayLiteral elements: Kind...) { self.kinds = elements }
    static let medium = CompatDetents(kinds: [.medium])
    static let large = CompatDetents(kinds: [.large])
    static let mediumLarge = CompatDetents(kinds: [.medium, .large])
    static func height(_ h: CGFloat) -> CompatDetents { CompatDetents(kinds: [.height(h)]) }

    @available(iOS 16.0, *)
    var native: Set<PresentationDetent> {
        Set(kinds.map { k -> PresentationDetent in
            switch k {
            case .medium: return .medium
            case .large: return .large
            case .height(let h): return .height(h)
            }
        })
    }
}

// MARK: Share sheet (replaces ShareLink / SharePreview)

struct CompatShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

extension View {
    /// Version-neutral share: UIActivityViewController on all supported OS versions
    /// (ShareLink + SharePreview are iOS 16+).
    func compatShare(isPresented: Binding<Bool>, items: @escaping () -> [Any]) -> some View {
        sheet(isPresented: isPresented) {
            CompatShareSheet(items: items())
                .ignoresSafeArea()
        }
    }
}

// MARK: Navigation stack (NavigationStack / NavigationPath / navigationDestination are iOS 16+)

/// Drop-in `NavigationStack` replacement.
/// - Unbound: iOS 16+ uses `NavigationStack {}`; iOS 15 uses `NavigationView` with the stack style
///   (supports navigationTitle / toolbar / navigationBarHidden, which is all unbound stacks rely on).
/// - Bound to `[Route]`: iOS 16+ uses `NavigationStack(path:)` (accepts a Hashable array directly);
///   iOS 15 uses a UINavigationController bridge driven by the same array.
struct CompatNavigationStack<Content: View>: View {
    private enum Storage {
        case plain(() -> Content)
        case bound(Binding<[Route]>, () -> Content)
    }
    private let storage: Storage

    var body: some View {
        switch storage {
        case .plain(let make):
            if #available(iOS 16.0, *) {
                NavigationStack(root: make)
            } else {
                NavigationView(content: make)
                    .navigationViewStyle(.stack)
            }
        case .bound(let path, let make):
            BoundRoutesStack(path: path, content: make)
        }
    }

    init(@ViewBuilder content: @escaping () -> Content) {
        self.storage = .plain(content)
    }

    /// Path-bound variant: pushes are route-driven so both OS branches stay in sync.
    init(path: Binding<[Route]>, @ViewBuilder content: @escaping () -> Content) {
        self.storage = .bound(path, content)
    }
}

/// Route-driven stack container shared by both OS branches.
private struct BoundRoutesStack<Content: View>: View {
    @Binding var path: [Route]
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack(path: $path) { content() }
        } else {
            LegacyNavStack(path: $path, root: content)
        }
    }
}

// MARK: Route resolution shared by both stacks (extracted from View.routes())

/// Route → view. Used by `View.routes()` (iOS 16+) and the iOS 15 UIKit bridge.
@MainActor
enum RouteResolver {
    @ViewBuilder
    static func view(for r: Route) -> some View {
        switch r {
        case .series(let s): DramaDetailView(series: s)
        case .board(let b): BoardListView(board: b)
        case .play(let s, let i): VerticalPlayerView(series: s, startIndex: i)
        case .actor(let a): ActorView(actor: a)
        case .search: SearchView(pushed: true)
        case .searchFromSource(let source): SearchView(pushed: true, initialSource: source)
        case .searchFor(let q, let src): SearchView(pushed: true, initialQuery: q, initialSource: src)
        case .actorRank: ActorRankView()
        case .favorites: LibraryListView(kind: .favorites)
        case .history: LibraryListView(kind: .history)
        case .sources: SourcesView()
        case .licenses: LicensesView()
        case .channels: ChannelFeedView()
        case .tgManage: TGManageView()
        case .tgRules: TGRulesView()
        case .tgSearch(let c): TGSearchView(channel: c)
        case .downloads: DownloadsView()
        case .tdlib: TDLibSettingsView()
        case .mangaHome: MangaHomeView()
        case .musicHome: MusicHomeView(isRootTab: false)
        case .musicSettings: MusicSettingsView()
        case .musicArtist(let ref): MusicArtistDetailView(ref: ref)
        case .musicAlbum(let ref): MusicAlbumDetailView(ref: ref)
        case .musicChart(let c):
            MusicTrackListView(title: c.name, subtitle: c.updatedLabel, sourceLabel: c.displaySourceLabel, tracks: c.tracks, canClone: true)
        case .musicPlaylist(let p):
            MusicTrackListView(
                title: p.name,
                subtitle: p.subtitle,
                sourceLabel: p.pluginId.flatMap { PluginStore.snapshot($0)?.manifest.name } ?? p.source?.label ?? "本地歌单",
                tracks: p.tracks,
                canClone: p.isCloud,
                remoteSource: p.source,
                remotePlaylistId: p.remoteId,
                remotePluginId: p.pluginId,
                playlistId: p.id
            )
        case .musicDailyRec(let list):
            MusicDailyRecView(initialTracks: list)
        case .manga(let m): MangaDetailView(item: m)
        case .mangaLibrary: MangaLibraryView()
        case .tdChat(let id, let t): TDChatView(chatId: id, title: t)
        case .plugins: PluginsView()
        case .contentFilter: ContentFilterSettingsView()
        case .tvboxConfig: TVBoxConfigView()
        case .webdav: WebDAVSyncView()
        }
    }
}

// MARK: iOS 15 UINavigationController bridge

/// Drives a UINavigationController from the `[Route]` path array. The full route list is
/// available in `updateUIViewController`, so pushes/pops are reconciled directly without a queue.
private struct LegacyNavStack<Content: View>: UIViewControllerRepresentable {
    @Binding var path: [Route]
    @ViewBuilder var root: () -> Content

    func makeCoordinator() -> Coordinator { Coordinator(path: $path) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let nc = UINavigationController(rootViewController: UIHostingController(rootView: root()))
        nc.setNavigationBarHidden(true, animated: false)
        nc.delegate = context.coordinator
        return nc
    }

    func updateUIViewController(_ nc: UINavigationController, context: Context) {
        context.coordinator.reconcile(nc: nc, path: path) { r in
            UIHostingController(rootView: RouteResolver.view(for: r))
        }
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate {
        @Binding var path: [Route]
        /// True while a programmatic pop runs; didShow must not trim the path twice.
        var programmaticPop = false

        init(path: Binding<[Route]>) { self._path = path }

        func reconcile(nc: UINavigationController, path: [Route], makeVC: (Route) -> UIViewController) {
            guard nc.transitionCoordinator == nil else { return }
            let current = nc.viewControllers.count
            let desired = path.count + 1
            if desired > current {
                // Push only the new tail, in order.
                for i in current..<desired {
                    nc.pushViewController(makeVC(path[i - 1]), animated: current > 1)
                }
            } else if desired < current {
                programmaticPop = true
                nc.popToViewController(nc.viewControllers[desired - 1], animated: true) { [weak self] _ in
                    self?.programmaticPop = false
                }
            }
        }

        /// Interactive pop / back button: trim the path to what UIKit actually shows.
        func navigationController(_ nc: UINavigationController, didShow vc: UIViewController, animated: Bool) {
            guard !programmaticPop else { return }
            let shown = nc.viewControllers.count - 1
            if path.count > shown {
                path.removeLast(path.count - shown)
            }
        }
    }
}

extension UINavigationController {
    /// Pop-to-VC with completion; iOS 15 has no completion-based overload.
    func popToViewController(_ vc: UIViewController, animated: Bool, completion: @escaping ([UIViewController]?) -> Void) {
        let popped = popToViewController(vc, animated: animated)
        if animated, let coordinator = transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { _ in completion(popped) }
        } else {
            completion(popped)
        }
    }
}


// MARK: - iOS 15 fallback for flex "explore controls" layout (LayoutValueKey is iOS 16+)

/// Version-neutral layout values carried through SwiftUI environment on iOS 15.
private struct CompatControlBasisKey: EnvironmentKey { static let defaultValue: Double = -1 }
private struct CompatControlGrowKey: EnvironmentKey { static let defaultValue: Double = 0 }
private struct CompatControlWrapKey: EnvironmentKey { static let defaultValue: Bool = false }
extension EnvironmentValues {
    var compatControlBasis: Double {
        get { self[CompatControlBasisKey.self] } set { self[CompatControlBasisKey.self] = newValue }
    }
    var compatControlGrow: Double {
        get { self[CompatControlGrowKey.self] } set { self[CompatControlGrowKey.self] = newValue }
    }
    var compatControlWrap: Bool {
        get { self[CompatControlWrapKey.self] } set { self[CompatControlWrapKey.self] = newValue }
    }
}

extension View {
    /// Sets flex hints for both OS versions: LayoutValue on iOS 16+, environment on iOS 15.
    @ViewBuilder
    func compatLayoutValues(basis: Double, grow: Double, wrap: Bool) -> some View {
        if #available(iOS 16.0, *) {
            self.layoutValue(key: ExploreBasisKey.self, value: basis)
                .layoutValue(key: ExploreGrowKey.self, value: grow)
                .layoutValue(key: ExploreWrapKey.self, value: wrap)
        } else {
            self.environment(\.compatControlBasis, basis)
                .environment(\.compatControlGrow, grow)
                .environment(\.compatControlWrap, wrap)
        }
    }
}

/// Wrapper matching `ExploreControlsLayout(spacing:)`.
struct ExploreControlsCompat<Content: View>: View {
    var spacing: CGFloat = 6
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 16.0, *) {
            ExploreControlsLayout(spacing: spacing) { content() }
        } else {
            // iOS 15: adaptive grid; flex basis/grow are hints a grid can't fully reproduce,
            // but controls remain usable and readable.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: spacing)], spacing: spacing) {
                content()
            }
        }
    }
}


// MARK: - navigationDestination(isPresented:) (iOS 16+)

extension View {
    /// iOS 16+ `navigationDestination(isPresented:)`; iOS 15 uses `fullScreenCover`.
    @ViewBuilder
    func compatNavigationDestination<Dest: View>(isPresented: Binding<Bool>, @ViewBuilder destination: @escaping () -> Dest) -> some View {
        if #available(iOS 16.0, *) {
            self.navigationDestination(isPresented: isPresented, destination: destination)
        } else {
            self.fullScreenCover(isPresented: isPresented, content: destination)
        }
    }
}


// MARK: - NavigationLink(value:) + navigationDestination(for:) (iOS 16+)

/// iOS 16+ `NavigationLink(value:)` drop-in.
/// - iOS 16+: renders the native value link (pushed by `navigationDestination(for:)`).
/// - iOS 15: renders a Button that sets `selection`; the parent pairs it with
///   `.compatNavigationDestination(for: $selection)` to present the detail as a sheet.
struct CompatValueLink<Value: Hashable, Label: View>: View {
    let value: Value
    @Binding var selection: Value?
    @ViewBuilder var label: () -> Label

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationLink(value: value) { label() }
        } else {
            Button { selection = value } label: { label() }.buttonStyle(.plain)
        }
    }
}

extension View {
    /// Pairs with `CompatValueLink`: native navigationDestination on iOS 16+, sheet(item:) on iOS 15.
    @ViewBuilder
    func compatNavigationDestination<V: Identifiable & Hashable, Dest: View>(
        for selection: Binding<V?>, @ViewBuilder destination: @escaping (V) -> Dest
    ) -> some View {
        if #available(iOS 16.0, *) {
            self.navigationDestination(for: V.self) { v in destination(v) }
        } else {
            self.sheet(item: selection) { v in destination(v) }
        }
    }
}


// MARK: - More iOS 16+ SwiftUI helpers

/// Route-based navigation link. iOS 16 uses the native value link; iOS 15 pushes
/// through the global Router, which the compat navigation stack binds to its path.
struct CompatRouteLink<Value: Hashable, Label: View>: View {
    let value: Value
    @ViewBuilder var label: () -> Label

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationLink(value: value, label: label)
        } else if let route = value as? Route {
            Button { Router.push(route) } label: { label() }
                .buttonStyle(.plain)
        } else {
            // Non-Route value links need explicit destinations; those call sites use CompatValueLink.
            Button(action: {}) { label() }.buttonStyle(.plain)
        }
    }
}

extension View {
    /// iOS 16+ `.scrollDisabled(_:)`; no-op on iOS 15.
    @ViewBuilder
    func compatScrollDisabled(_ disabled: Bool) -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDisabled(disabled)
        } else {
            self
        }
    }

    /// iOS 16+ `.persistentSystemOverlays(_:)`; no-op on iOS 15.
    @ViewBuilder
    func compatPersistentSystemOverlaysHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.persistentSystemOverlays(.hidden)
        } else {
            self
        }
    }

    /// iOS 16+ View-level `.kerning(_:)`; no-op on iOS 15 (use Text.kerning there if needed).
    @ViewBuilder
    func compatKerning(_ amount: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            self.kerning(amount)
        } else {
            self
        }
    }

    /// iOS 16+ `.onTapGesture(coordinateSpace:perform:)`; iOS 15 reports `.zero`.
    @ViewBuilder
    func compatTapAtPoint(_ perform: @escaping (CGPoint) -> Void) -> some View {
        if #available(iOS 16.0, *) {
            self.onTapGesture(coordinateSpace: .local, perform: perform)
        } else {
            self.onTapGesture { perform(.zero) }
        }
    }
}

/// iOS 16+ `ShapeStyle.shadow(.drop(...))`; iOS 15 keeps the plain style.
extension ShapeStyle {
    func compatShapeShadow(color: Color, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> AnyShapeStyle {
        if #available(iOS 16.0, *) {
            AnyShapeStyle(self.shadow(.drop(color: color, radius: radius, x: x, y: y)))
        } else {
            AnyShapeStyle(self)
        }
    }
}
