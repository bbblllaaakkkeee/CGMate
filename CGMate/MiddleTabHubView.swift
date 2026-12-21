//
//  MiddleTabHubView.swift
//  CGMate
//
//  Switchable middle-tab experience supporting 4 Liquid Glass layouts
//  (plus Classic Messages) configurable in Settings -> Middle Tab Layout.
//

import SwiftUI

struct MiddleTabHubView: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(MiddleTabStyle.storageKey) private var style: MiddleTabStyle = .actionHub
    @AppStorage(CGMatePlusKeys.nearbyPlaces) private var nearbyEnabled = true
    @AppStorage(CarbeticFeatureKeys.multiAngleScan) private var multiAngleEnabled = true
    @AppStorage(CarbeticFeatureKeys.recipeLookup) private var recipeEnabled = true
    private let nearbyManager = NearbyPlacesManager.shared
    @State private var selectedPlace: CGMateNearbyPlace?

    @State private var navigationPath = NavigationPath()
    @State private var showBarcodeScanner = false
    @State private var showMealLibrary = false
    @State private var showMultiAngleScan = false
    @State private var showRecipeLookup = false
    @State private var showHistorySheet = false
    @State private var showRecentlyCleared = false
    @State private var showStylePicker = false

    // Barcode / quick lookup result
    @State private var scannedItem: MealItem?
    @State private var lookupBusy = false
    @State private var lookupError: String?

    // Option C (2-Mode Split)
    @State private var splitMode: SplitSection = .food

    // Option D (Trio Co-Pilot tray)
    @State private var trayItems: [MealItem] = []

    // Option B (Instant Dock prompt)
    @State private var quickPrompt = ""

    enum SplitSection: String, CaseIterable, Identifiable {
        case food = "Food Lookup"
        case chats = "Conversations"
        var id: String { rawValue }
    }

    private var activeConversations: [Conversation] {
        appModel.conversations
            .filter { $0.deletedAt == nil }
            .sorted {
                ($0.messages.last?.timestamp ?? $0.createdAt) > ($1.messages.last?.timestamp ?? $1.createdAt)
            }
    }

    private var clearedConversations: [Conversation] {
        appModel.conversations
            .filter { $0.deletedAt != nil }
            .sorted {
                ($0.deletedAt ?? $0.createdAt) > ($1.deletedAt ?? $1.createdAt)
            }
    }

    var body: some View {
        if style == .classic {
            ConversationListView()
        } else {
            NavigationStack(path: $navigationPath) {
                Group {
                    switch style {
                    case .actionHub:
                        actionHubBody
                    case .instantDock:
                        instantDockBody
                    case .splitMode:
                        splitModeBody
                    case .trioCoPilot:
                        trioCoPilotBody
                    case .classic:
                        EmptyView()
                    }
                }
                .navigationTitle(style.navTitle)
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: UUID.self) { conversationID in
                    MessagesView(conversationID: conversationID)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if style == .instantDock {
                            Button {
                                showHistorySheet = true
                            } label: {
                                Label("History", systemImage: "clock.arrow.circlepath")
                            }
                        } else {
                            Button {
                                showStylePicker = true
                            } label: {
                                Image(systemName: "slider.horizontal.3")
                            }
                            .accessibilityLabel("Switch Layout")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            openNewChat(withCamera: false)
                        } label: {
                            Image(systemName: "square.and.pencil")
                        }
                        .accessibilityLabel("New Conversation")
                    }
                }
                .sheet(isPresented: $showBarcodeScanner) {
                    NavigationStack {
                        BarcodeScannerView { code in
                            showBarcodeScanner = false
                            Task { await lookupBarcode(code) }
                        }
                        .ignoresSafeArea()
                        .navigationTitle("Scan Barcode")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { showBarcodeScanner = false }
                            }
                        }
                    }
                }
                .sheet(isPresented: $showMealLibrary) {
                    MealLibraryView()
                }
                .sheet(isPresented: $showMultiAngleScan) {
                    MultiAngleMealScannerSheet { prompt, firstImage, extraImages in
                        appModel.startNewConversation()
                        if let id = appModel.activeConversationID {
                            navigationPath.append(id)
                            Task {
                                await appModel.sendMessage(prompt, imageData: firstImage, extraImages: extraImages)
                            }
                        }
                    }
                }
                .sheet(isPresented: $showRecipeLookup) {
                    RecipeLookupSheet()
                }
                .sheet(isPresented: $showHistorySheet) {
                    ConversationListView()
                }
                .sheet(isPresented: $showRecentlyCleared) {
                    RecentlyClearedConversationsSheet()
                }
                .confirmationDialog("Middle Tab Layout", isPresented: $showStylePicker, titleVisibility: .visible) {
                    ForEach(MiddleTabStyle.allCases) { option in
                        Button(option.displayName) {
                            withAnimation(.snappy) { style = option }
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                }
                .onAppear {
                    openSnapIfNeeded()
                    if nearbyEnabled && nearbyManager.places.isEmpty {
                        nearbyManager.scanNearby()
                    }
                }
                .onChange(of: appModel.pendingSnap) { _, pending in
                    if pending { openSnapIfNeeded() }
                }
            }
        }
    }

    // MARK: - Option A: Fuel & Chat (Action Hub)

    private var actionHubBody: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    actionTile(
                        title: "Snap Meal",
                        subtitle: "Photo carb & macro AI",
                        icon: "camera.fill",
                        tint: appModel.selectedTheme.color
                    ) {
                        openNewChat(withCamera: true)
                    }
                    actionTile(
                        title: "Scan Barcode",
                        subtitle: "OpenFoodFacts lookup",
                        icon: "barcode.viewfinder",
                        tint: .purple
                    ) {
                        showBarcodeScanner = true
                    }
                    actionTile(
                        title: "Saved Meals",
                        subtitle: "1-tap Copy & Trio",
                        icon: "star.fill",
                        tint: .green
                    ) {
                        showMealLibrary = true
                    }
                    actionTile(
                        title: "Ask CGMate",
                        subtitle: "New AI conversation",
                        icon: "sparkles",
                        tint: .orange
                    ) {
                        openNewChat(withCamera: false)
                    }
                }

                if multiAngleEnabled || recipeEnabled {
                    HStack(spacing: 8) {
                        if multiAngleEnabled {
                            glassPill("Multi-Angle Scan", icon: "camera.metering.multispot", tint: appModel.selectedTheme.color) {
                                showMultiAngleScan = true
                            }
                        }
                        if recipeEnabled {
                            glassPill("Recipe Link", icon: "link", tint: nil) {
                                showRecipeLookup = true
                            }
                        }
                    }
                }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if nearbyEnabled {
                Section {
                    nearbyPlacesStrip
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }

            if lookupBusy || lookupError != nil || scannedItem != nil {
                Section {
                    scannedItemBanner
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }

            Section {
                if activeConversations.isEmpty {
                    Text("No conversations yet. Tap Ask CGMate or Snap Meal to start.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(activeConversations) { convo in
                        NavigationLink(value: convo.id) {
                            ConversationRow(conversation: convo)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                withAnimation(.snappy) {
                                    appModel.deleteConversation(convo.id)
                                }
                            } label: {
                                Label("Clear", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Recent Conversations")
                    Spacer()
                    Button {
                        showRecentlyCleared = true
                    } label: {
                        Label(
                            clearedConversations.isEmpty
                                ? "Recently Cleared"
                                : "Recently Cleared (\(clearedConversations.count))",
                            systemImage: "trash"
                        )
                        .font(.caption.weight(.medium))
                        .textCase(nil)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, TabBarLayout.clearance, for: .scrollContent)
    }

    // MARK: - Option B: Ask CGMate (Instant Dock)

    private var instantDockBody: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    Spacer(minLength: 24)

                    Image(systemName: "sparkles")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(appModel.selectedTheme.color)
                        .frame(width: 60, height: 60)
                        .glassEffect(.regular.tint(appModel.selectedTheme.color), in: .rect(cornerRadius: 18))

                    VStack(spacing: 4) {
                        Text("What are you eating or asking?")
                            .font(.title3.bold())
                        Text("Snap a plate, scan a barcode, or start a chat.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)

                    if let bg = appModel.stats.latest {
                        Text("Current BG: \(GlucoseUnit.string(bg.sgv)) \(GlucoseUnit.label)")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .glassEffect(.regular, in: .capsule)
                    }

                    scannedItemBanner
                }
                .padding()
            }

            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    glassPill("Photo", icon: "camera.fill", tint: appModel.selectedTheme.color) {
                        openNewChat(withCamera: true)
                    }
                    glassPill("Barcode", icon: "barcode.viewfinder", tint: nil) {
                        showBarcodeScanner = true
                    }
                    glassPill("Library", icon: "books.vertical.fill", tint: nil) {
                        showMealLibrary = true
                    }
                }

                HStack(spacing: 8) {
                    TextField("Ask anything or describe a meal...", text: $quickPrompt)
                        .textFieldStyle(.plain)
                        .submitLabel(.send)
                        .onSubmit { submitQuickPrompt() }

                    Button {
                        submitQuickPrompt()
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .foregroundStyle(appModel.selectedTheme.color)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
            }
            .padding(.horizontal)
            .padding(.bottom, TabBarLayout.clearance + 8)
        }
    }

    // MARK: - Option C: Plate & Chat (2-Mode Split)

    private var splitModeBody: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $splitMode) {
                ForEach(SplitSection.allCases) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)

            if splitMode == .food {
                ScrollView {
                    VStack(spacing: 14) {
                        HStack(spacing: 10) {
                            glassPill("Photo AI", icon: "camera.fill", tint: appModel.selectedTheme.color) {
                                openNewChat(withCamera: true)
                            }
                            if multiAngleEnabled {
                                glassPill("3-Angle", icon: "camera.metering.multispot", tint: nil) {
                                    showMultiAngleScan = true
                                }
                            }
                            glassPill("Barcode", icon: "barcode.viewfinder", tint: nil) {
                                showBarcodeScanner = true
                            }
                            if recipeEnabled {
                                glassPill("Recipe", icon: "link", tint: nil) {
                                    showRecipeLookup = true
                                }
                            }
                        }

                        scannedItemBanner

                        if nearbyEnabled {
                            nearbyPlacesStrip
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Saved Meals (1-Tap Copy & Open Trio)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)

                            let meals = MealLibrary.shared.items.prefix(8)
                            if meals.isEmpty {
                                Text("Save meals from any photo estimate or Meal Library to see them here.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .padding()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .glassEffect(.regular, in: .rect(cornerRadius: 16))
                            } else {
                                ForEach(Array(meals)) { meal in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(meal.name)
                                                .font(.subheadline.weight(.semibold))
                                            Text("\(Int(meal.carbs.rounded()))g C • \(Int(meal.fat.rounded()))g F • \(Int(meal.protein.rounded()))g P")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button {
                                            TrioHandoff.send(
                                                carbs: meal.carbs,
                                                fat: meal.fat,
                                                protein: meal.protein,
                                                mealName: meal.name
                                            )
                                        } label: {
                                            Label(TrioHandoff.targetAppName, systemImage: "arrow.up.forward.app")
                                                .font(.caption.weight(.semibold))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                        }
                                        .buttonStyle(.plain)
                                        .glassEffect(.regular.tint(appModel.selectedTheme.color).interactive(), in: .capsule)
                                    }
                                    .padding(12)
                                    .glassEffect(.regular, in: .rect(cornerRadius: 16))
                                }
                            }
                        }
                    }
                    .padding()
                    .padding(.bottom, TabBarLayout.clearance)
                }
            } else {
                ConversationListView()
            }
        }
    }

    // MARK: - Option D: Trio Co-Pilot (Bolus Prep Tray)

    private var trayTotalCarbs: Double {
        trayItems.reduce(0) { $0 + $1.carbs }
    }

    private var trioCoPilotBody: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Live BG pill
                    if let bg = appModel.stats.latest {
                        HStack {
                            Text("Current Glucose")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(GlucoseUnit.string(bg.sgv)) \(GlucoseUnit.label)")
                                .font(.headline.monospacedDigit())
                        }
                        .padding(14)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16))
                    }

                    // Meal Tray
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Meal Prep Tray")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(Int(trayTotalCarbs.rounded())) g Carbs")
                                .font(.title3.monospacedDigit().bold())
                                .foregroundStyle(appModel.selectedTheme.color)
                        }

                        if trayItems.isEmpty {
                            Text("Scan a barcode or pick a saved meal to build your bolus carb total.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(trayItems) { item in
                                HStack {
                                    Text(item.foodName)
                                        .font(.subheadline)
                                    Spacer()
                                    Text("\(Int(item.carbs.rounded()))g")
                                        .font(.subheadline.monospacedDigit().weight(.semibold))
                                    Button {
                                        trayItems.removeAll { $0.id == item.id }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 4)
                            }
                        }

                        HStack(spacing: 8) {
                            glassPill("+ Photo", icon: "camera.fill", tint: appModel.selectedTheme.color) {
                                openNewChat(withCamera: true)
                            }
                            glassPill("+ Barcode", icon: "barcode.viewfinder", tint: nil) {
                                showBarcodeScanner = true
                            }
                            glassPill("+ Chat", icon: "bubble.left.fill", tint: nil) {
                                openNewChat(withCamera: false)
                            }
                        }
                    }
                    .padding(14)
                    .glassEffect(.regular, in: .rect(cornerRadius: 18))

                    scannedItemBanner

                    if !MealLibrary.shared.items.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Quick Add from Library")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)

                            ForEach(MealLibrary.shared.items.prefix(5)) { meal in
                                Button {
                                    trayItems.append(
                                        MealItem(
                                            foodName: meal.name,
                                            portionGrams: 100,
                                            carbs: meal.carbs,
                                            protein: meal.protein,
                                            fat: meal.fat,
                                            fiber: meal.fiber
                                        )
                                    )
                                } label: {
                                    HStack {
                                        Text(meal.name)
                                            .font(.subheadline)
                                        Spacer()
                                        Text("+\(Int(meal.carbs.rounded()))g")
                                            .font(.subheadline.monospacedDigit().weight(.semibold))
                                            .foregroundStyle(appModel.selectedTheme.color)
                                    }
                                    .padding(12)
                                    .glassEffect(.regular, in: .rect(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding()
                .padding(.bottom, TabBarLayout.clearance + 64)
            }

            if trayTotalCarbs > 0 {
                let trayFat = trayItems.reduce(0) { $0 + $1.fat }
                let trayProtein = trayItems.reduce(0) { $0 + $1.protein }
                let traySummary = trayItems.map(\.foodName).joined(separator: ", ")
                Button {
                    TrioHandoff.send(
                        carbs: trayTotalCarbs,
                        fat: trayFat,
                        protein: trayProtein,
                        mealName: traySummary.isEmpty ? "Meal" : traySummary
                    )
                } label: {
                    Label("Copy \(Int(trayTotalCarbs.rounded()))g & Open \(TrioHandoff.targetAppName)", systemImage: "arrow.up.forward.app")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(appModel.selectedTheme.color).interactive(), in: .rect(cornerRadius: 16))
                .padding(.horizontal)
                .padding(.bottom, TabBarLayout.clearance + 8)
            }
        }
    }

    // MARK: - Shared Components & Actions

    @ViewBuilder
    private var nearbyPlacesStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Nearby Food & Drink", systemImage: "mappin.and.ellipse")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                Button {
                    nearbyManager.scanNearby()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }

            if nearbyManager.isScanning {
                Text("Scanning nearby restaurants...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if nearbyManager.places.isEmpty {
                Button("Scan Nearby Restaurants") {
                    nearbyManager.scanNearby()
                }
                .font(.caption.weight(.medium))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(nearbyManager.places) { place in
                            let active = (selectedPlace?.id ?? nearbyManager.places.first?.id) == place.id
                            Button {
                                selectedPlace = place
                            } label: {
                                Text("\(place.name) • \(place.distanceLabel)")
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(
                                active ? .regular.tint(appModel.selectedTheme.color).interactive() : .regular.interactive(),
                                in: .capsule
                            )
                        }
                    }
                }

                if let activePlace = selectedPlace ?? nearbyManager.places.first {
                    let saved = nearbyManager.meals(at: activePlace)
                    if !saved.isEmpty {
                        ForEach(saved) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.mealName)
                                        .font(.caption.weight(.semibold))
                                    Text("\(Int(entry.carbs.rounded()))g C at \(activePlace.name)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    TrioHandoff.send(carbs: entry.carbs, mealName: entry.mealName)
                                } label: {
                                    Text(TrioHandoff.targetAppName)
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(.plain)
                                .glassEffect(.regular.tint(appModel.selectedTheme.color).interactive(), in: .capsule)
                            }
                            .padding(10)
                            .glassEffect(.regular, in: .rect(cornerRadius: 12))
                        }
                    }
                }
            }
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }

    @ViewBuilder
    private var scannedItemBanner: some View {
        if lookupBusy {
            HStack(spacing: 8) {
                ProgressView()
                Text("Looking up barcode...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
        } else if let lookupError {
            Text(lookupError)
                .font(.footnote)
                .foregroundStyle(.orange)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
        } else if let scannedItem {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(scannedItem.foodName)
                            .font(.subheadline.weight(.semibold))
                        Text("\(Int(scannedItem.carbs.rounded()))g C • \(Int(scannedItem.fat.rounded()))g F • \(Int(scannedItem.protein.rounded()))g P")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        self.scannedItem = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    if style == .trioCoPilot {
                        Button {
                            trayItems.append(scannedItem)
                            self.scannedItem = nil
                        } label: {
                            Label("Add to Tray", systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular, in: .rect(cornerRadius: 12))
                    }

                    Button {
                        TrioHandoff.send(
                            carbs: scannedItem.carbs,
                            fat: scannedItem.fat,
                            protein: scannedItem.protein,
                            mealName: scannedItem.foodName
                        )
                    } label: {
                        Label("Copy \(Int(scannedItem.carbs.rounded()))g & Open \(TrioHandoff.targetAppName)", systemImage: "arrow.up.forward.app")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(appModel.selectedTheme.color).interactive(), in: .rect(cornerRadius: 12))
                }

                if nearbyEnabled, let activePlace = selectedPlace ?? nearbyManager.places.first {
                    Button {
                        nearbyManager.saveMeal(
                            name: scannedItem.foodName,
                            carbs: scannedItem.carbs,
                            fat: scannedItem.fat,
                            protein: scannedItem.protein,
                            at: activePlace
                        )
                    } label: {
                        Label("Save to \(activePlace.name)", systemImage: "mappin.and.ellipse")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(appModel.selectedTheme.color)
                }
            }
            .padding(14)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
    }

    private func actionTile(title: String, subtitle: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular.tint(tint.opacity(0.35)).interactive(), in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    private func glassPill(_ title: String, icon: String, tint: Color?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .glassEffect(
            tint != nil ? .regular.tint(tint!).interactive() : .regular.interactive(),
            in: .capsule
        )
    }

    private func openNewChat(withCamera: Bool) {
        if withCamera {
            appModel.pendingCamera = true
        }
        appModel.startNewConversation()
        if let id = appModel.activeConversationID {
            navigationPath.append(id)
        }
    }

    private func openSnapIfNeeded() {
        guard appModel.pendingSnap else { return }
        appModel.pendingSnap = false
        openNewChat(withCamera: true)
    }

    private func submitQuickPrompt() {
        let text = quickPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            openNewChat(withCamera: false)
            return
        }
        quickPrompt = ""
        appModel.startNewConversation()
        if let id = appModel.activeConversationID {
            navigationPath.append(id)
            Task {
                await appModel.sendMessage(text)
            }
        }
    }

    private func lookupBarcode(_ code: String) async {
        lookupBusy = true
        lookupError = nil
        do {
            if let item = try await OpenFoodFactsClient().lookupProduct(barcode: code) {
                scannedItem = item
            } else {
                lookupError = "No product found for barcode \(code)."
            }
        } catch {
            lookupError = "Barcode lookup failed: \(error.localizedDescription)"
        }
        lookupBusy = false
    }
}

private struct RecentlyClearedConversationsSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss

    private var cleared: [Conversation] {
        appModel.conversations
            .filter { $0.deletedAt != nil }
            .sorted { ($0.deletedAt ?? $0.createdAt) > ($1.deletedAt ?? $1.createdAt) }
    }

    var body: some View {
        NavigationStack {
            List {
                if cleared.isEmpty {
                    ContentUnavailableView(
                        "No Recently Cleared Chats",
                        systemImage: "trash",
                        description: Text("Swipe left on any conversation to move it here.")
                    )
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(cleared) { convo in
                        ConversationRow(conversation: convo)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    withAnimation(.snappy) {
                                        appModel.restoreConversation(convo.id)
                                    }
                                } label: {
                                    Label("Restore", systemImage: "arrow.uturn.backward")
                                }
                                .tint(appModel.selectedTheme.color)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    withAnimation(.snappy) {
                                        appModel.permanentlyDeleteConversation(convo.id)
                                    }
                                } label: {
                                    Label("Delete Forever", systemImage: "trash.fill")
                                }
                                .tint(.red)
                            }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Recently Cleared")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                if !cleared.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Empty", role: .destructive) {
                            withAnimation(.snappy) {
                                for convo in cleared {
                                    appModel.permanentlyDeleteConversation(convo.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
