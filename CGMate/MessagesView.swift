//
//  MessagesView.swift
//  CGMate
//
//  Created by Blake K on 7/28/26.
//



import SwiftUI
import PhotosUI
import VisionKit

struct MessagesView: View {
    @Environment(AppModel.self) private var appModel
    let conversationID: UUID
    
    @State private var inputText: String = ""
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var selectedImagesData: [Data] = []
    @State private var showCamera = false
    @State private var showBarcodeScanner = false
    @State private var labelMode = false
    @State private var menuMode = false
    @State private var showLookup = false
    @State private var sendTick = 0
    @State private var dictation = SpeechDictation()
    @State private var dictationPrefix = ""
    
    var conversation: Conversation? {
        appModel.conversations.first { $0.id == conversationID }
    }
    
    var messages: [ChatMessage] {
        conversation?.messages ?? []
    }
    
    var body: some View {
        VStack(spacing: 0) {
            messageListView
            Divider()
            inputBarView
        }
        .navigationTitle(conversation?.title ?? "Conversation")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .light), trigger: sendTick)
        .onChange(of: selectedPhotos) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task {
                var loaded: [Data] = []
                for item in newItems.prefix(3) {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data),
                       let resized = ImageResizer.resizeForUpload(uiImage) {
                        loaded.append(resized)
                    }
                }
                selectedImagesData = loaded
            }
        }
        .task {
            if appModel.pendingCamera {
                appModel.pendingCamera = false
                try? await Task.sleep(for: .milliseconds(500))
                showCamera = true
            }
        }
        .sheet(isPresented: $showLookup) { MealLookupSheet() }
        .onChange(of: appModel.labelFallbackRequest) { _, requested in
            guard requested else { return }
            appModel.labelFallbackRequest = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                labelMode = true
                menuMode = false
                showCamera = true
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            cameraCoverView
        }
        .sheet(isPresented: $showBarcodeScanner) {
            barcodeSheetView
        }
        .onAppear {
            appModel.activeConversationID = conversationID
            appModel.isInConversation = true
        }
        .onDisappear {
            appModel.isInConversation = false
        }
    }
    
    private var messageListView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if messages.isEmpty {
                    emptyConversationStarter
                        .padding(.top, 36)
                        .padding(.horizontal)
                }
                LazyVStack(spacing: 8) {
                    ForEach(messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                            .transition(.asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .opacity
                            ))
                    }
                }
                .padding()
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: messages.count)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in
                scrollToLastMessage(with: proxy)
            }
            .onChange(of: messages.last?.isThinking) { _, _ in
                scrollToLastMessage(with: proxy)
            }
        }
    }
    
    private var emptyConversationStarter: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.metering.center.weighted")
                .font(.system(size: 32))
                .foregroundStyle(appModel.selectedTheme.color)
            Text("Snap a meal or ask about your glucose")
                .font(.subheadline.weight(.semibold))
            Text("Attach 1–3 angles for better portion accuracy, scan a nutrition label, or paste a recipe link.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Button {
                    labelMode = false
                    menuMode = false
                    showCamera = true
                } label: {
                    Label("Snap Meal", systemImage: "camera")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(appModel.selectedTheme.color.opacity(0.16), in: Capsule())
                }
                if LabelScan.enabled {
                    Button {
                        labelMode = true
                        menuMode = false
                        showCamera = true
                    } label: {
                        Label("Scan Label", systemImage: "text.viewfinder")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.secondary.opacity(0.16), in: Capsule())
                    }
                }
                Button {
                    Task { await appModel.sendMessage("How is my glucose trend looking today?") }
                } label: {
                    Label("My Trend", systemImage: "waveform.path.ecg")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.secondary.opacity(0.16), in: Capsule())
                }
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    private var inputBarView: some View {
        VStack(spacing: 8) {
            if !selectedImagesData.isEmpty {
                selectedImagesPreview
                if labelMode {
                    Text("Reading as a nutrition label")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if menuMode {
                    Text("Reading as a restaurant menu")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if MealPrefs.quickNotes && !labelMode && !menuMode {
                    QuickNoteChips(text: $inputText)
                }
            }
            
            if let voiceError = dictation.errorMessage {
                Text(voiceError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
            }
            
            HStack(spacing: 10) {
                attachmentMenu
                
                TextField("Message", text: $inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.gray.opacity(0.15))
                    .clipShape(Capsule())
                    .lineLimit(1...5)
                
                Button {
                    if !dictation.isListening {
                        dictationPrefix = inputText.isEmpty ? "" : inputText + " "
                    }
                    dictation.toggle()
                } label: {
                    Image(systemName: dictation.isListening ? "mic.circle.fill" : "mic.circle")
                        .font(.system(size: 28))
                        .foregroundStyle(dictation.isListening ? .red : appModel.selectedTheme.color)
                        .symbolEffect(.pulse, isActive: dictation.isListening)
                }
                
                Button {
                    dictation.stop()
                    sendCurrentMessage()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(canSend ? appModel.selectedTheme.color : .gray.opacity(0.4))
                }
                .disabled(!canSend)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .padding(.top, 8)
        .onChange(of: dictation.transcript) { _, newValue in
            if !newValue.isEmpty { inputText = dictationPrefix + newValue }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: dictation.isListening)
    }
    
    private var selectedImagesPreview: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(selectedImagesData.enumerated()), id: \.offset) { idx, data in
                    if let uiImage = UIImage(data: data) {
                        ZStack(alignment: .topTrailing) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 60, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            Button {
                                selectedImagesData.remove(at: idx)
                                if selectedImagesData.isEmpty {
                                    selectedPhotos = []
                                    labelMode = false
                                    menuMode = false
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.white, .black.opacity(0.7))
                            }
                            .offset(x: 4, y: -4)
                        }
                    }
                }
                if selectedImagesData.count > 1 {
                    Text("\(selectedImagesData.count) angles")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.secondary.opacity(0.18), in: Capsule())
                }
                if selectedImagesData.count < 3 {
                    Button { showCamera = true } label: {
                        Image(systemName: "plus.viewfinder")
                            .font(.title3)
                            .frame(width: 48, height: 60)
                            .background(.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            .padding(.horizontal)
        }
    }
    
    private var attachmentMenu: some View {
        Menu {
            Button {
                labelMode = false
                menuMode = false
                showCamera = true
            } label: {
                Label("Take Photo", systemImage: "camera")
            }
            
            PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 3, matching: .images) {
                Label("Choose Photos (up to 3 angles)", systemImage: "photo.on.rectangle")
            }
            
            if LabelScan.enabled {
                Button {
                    labelMode = true
                    menuMode = false
                    showCamera = true
                } label: {
                    Label("Scan Nutrition Label", systemImage: "text.viewfinder")
                }
            }
            if MealPrefs.menuScan {
                Button {
                    menuMode = true
                    labelMode = false
                    showCamera = true
                } label: {
                    Label("Scan Menu", systemImage: "menucard")
                }
            }
            if MealPrefs.lookup {
                Button {
                    showLookup = true
                } label: {
                    Label("Look Up Food or Recipe", systemImage: "magnifyingglass")
                }
            }
            
            Button {
                showBarcodeScanner = true
            } label: {
                Label("Scan Barcode", systemImage: "barcode.viewfinder")
            }
        } label: {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 28))
                .foregroundStyle(appModel.selectedTheme.color)
        }
    }
    
    private var cameraCoverView: some View {
        CameraPicker { image in
            if let resized = ImageResizer.resizeForUpload(image), selectedImagesData.count < 3 {
                selectedImagesData.append(resized)
            }
        }
        .ignoresSafeArea()
    }
    
    private var barcodeSheetView: some View {
        Group {
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                BarcodeScannerSheet { barcode in
                    Task { await appModel.sendBarcodeMessage(barcode) }
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Barcode scanning isn't supported on this device.")
                        .multilineTextAlignment(.center)
                        .padding()
                }
            }
        }
    }
    
    private func scrollToLastMessage(with proxy: ScrollViewProxy) {
        if let last = messages.last {
            withAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }
    
    var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespaces).isEmpty || !selectedImagesData.isEmpty
    }
    
    func sendCurrentMessage() {
        let text = inputText
        let images = selectedImagesData
        let primaryImage = images.first
        let extra = images.count > 1 ? Array(images.dropFirst()) : []
        if labelMode && primaryImage != nil { appModel.nextPhotoIsLabel = true }
        if menuMode && primaryImage != nil { MealPrompt.pendingMode = .menu }
        labelMode = false
        menuMode = false
        inputText = ""
        selectedImagesData = []
        selectedPhotos = []
        sendTick += 1
        
        Task {
            await appModel.sendMessage(text.isEmpty ? "What can you tell me about this meal?" : text, imageData: primaryImage, extraImages: extra)
        }
    }
}

struct MessageBubble: View {
    @Environment(AppModel.self) private var appModel
    let message: ChatMessage
    
    var body: some View {
        HStack {
            if message.isFromUser { Spacer(minLength: 40) }
            
            VStack(alignment: message.isFromUser ? .trailing : .leading, spacing: 4) {
                if message.isThinking {
                    ThinkingBubble()
                } else if message.mealCarbs != nil || message.mealItems != nil {
                    MealCard(message: message)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        if let imageData = message.imageData, let uiImage = UIImage(data: imageData) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 200)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        if !message.text.isEmpty {
                            Text(message.text)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(message.isFromUser ? appModel.selectedTheme.color : Color.gray.opacity(0.2))
                    .foregroundStyle(message.isFromUser ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .contextMenu {
                        Button { UIPasteboard.general.string = message.text } label: { Label("Copy", systemImage: "doc.on.doc") }
                        ShareLink(item: message.text) { Label("Share", systemImage: "square.and.arrow.up") }
                    }
                }
            }
            
            if !message.isFromUser { Spacer(minLength: 40) }
        }
    }
}

struct ThinkingBubble: View {
    @State private var animate = false
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { i in
                Circle()
                    .fill(.gray.opacity(0.5))
                    .frame(width: 7, height: 7)
                    .offset(y: animate ? -4 : 0)
                    .animation(
                        .easeInOut(duration: 0.5)
                        .repeatForever()
                        .delay(Double(i) * 0.15),
                        value: animate
                    )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.gray.opacity(0.2))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .onAppear { animate = true }
    }
}

struct MealCard: View {
    @Environment(AppModel.self) private var appModel
    let message: ChatMessage
    private let baseItems: [MealItem]
    @State private var items: [MealItem]
    @State private var portionScale: Double = 1.0
    @State private var isEditing = false
    @State private var logTick = 0
    @State private var savedFavorite = false
    @State private var logged = false
    @State private var copiedForTrio = false
    @State private var logError: String?
    
    init(message: ChatMessage) {
        self.message = message
        let initialItems = message.mealItems ?? [
            MealItem(
                foodName: message.mealName ?? "Meal Estimate",
                portionGrams: 0,
                carbs: message.mealCarbs ?? 0,
                protein: message.mealProtein ?? 0,
                fat: message.mealFat ?? 0,
                fiber: message.mealFiber ?? 0
            )
        ]
        self.baseItems = initialItems
        _isEditing = State(initialValue: message.text == MealMenu.marker)
        _items = State(initialValue: initialItems)
    }
    
    var totalCarbs: Double { items.reduce(0) { $0 + $1.carbs } }
    var totalProtein: Double { items.reduce(0) { $0 + $1.protein } }
    var totalFat: Double { items.reduce(0) { $0 + $1.fat } }
    var totalFiber: Double { items.reduce(0) { $0 + $1.fiber } }
    var totalFPU: Double { (totalFat * 9.0 + totalProtein * 4.0) / 100.0 }

    private var absorptionSpeed: (label: String, color: Color) {
        if totalFPU >= 2.0 || totalFat >= 20 {
            return ("Slow / Extended", .orange)
        } else if totalFPU >= 0.8 || totalFat >= 8 {
            return ("Medium", .blue)
        } else {
            return ("Fast", .green)
        }
    }

    private var carbRangeText: String? {
        guard totalCarbs >= 4 else { return nil }
        let low = max(0, Int((totalCarbs * 0.85).rounded()))
        let high = Int((totalCarbs * 1.15).rounded())
        return "\(low)–\(high)g"
    }

    private func applyPortionScale(_ scale: Double) {
        portionScale = scale
        items = baseItems.map { base in
            MealItem(
                foodName: base.foodName,
                portionGrams: (base.portionGrams * scale).rounded(),
                carbs: (base.carbs * scale * 10).rounded() / 10,
                protein: (base.protein * scale * 10).rounded() / 10,
                fat: (base.fat * scale * 10).rounded() / 10,
                fiber: (base.fiber * scale * 10).rounded() / 10
            )
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow
            
            if !isEditing { MealPlainSummary(items: items) }

            HStack(spacing: 6) {
                Label(String(format: "%.1f FPU · %@", totalFPU, absorptionSpeed.label), systemImage: "timer")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(absorptionSpeed.color)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(absorptionSpeed.color.opacity(0.14), in: Capsule())

                if let carbRangeText {
                    Text("Range \(carbRangeText)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 6) {
                Text("Ate:")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                ForEach([(0.5, "½"), (0.75, "¾"), (1.0, "1×"), (1.5, "1½")], id: \.0) { scale, label in
                    Button(label) {
                        applyPortionScale(scale)
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        abs(portionScale - scale) < 0.01 ? appModel.selectedTheme.color : Color.secondary.opacity(0.15),
                        in: Capsule()
                    )
                    .foregroundStyle(abs(portionScale - scale) < 0.01 ? .white : .primary)
                    .disabled(logged)
                }
            }

            ForEach(isEditing ? $items : .constant([])) { $item in
                MealItemRow(item: $item, isEditing: isEditing, canDelete: items.count > 1) {
                    items.removeAll { $0.id == item.id }
                }
                .padding(.vertical, 4)
                
                if item.id != items.last?.id {
                    Divider()
                }
            }
            
            if isEditing {
                addItemButton
            }
            
            if items.count > 1 {
                totalsRow
            }
            
            MealExtras(message: message, items: $items)
            
            logMealButton
            
            Button {
                MealLibrary.shared.saveFavorite(from: items)
                savedFavorite = true
            } label: {
                Label(savedFavorite ? "Saved to Favorites" : "Save to Favorites", systemImage: savedFavorite ? "star.fill" : "star")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .disabled(savedFavorite)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .frame(maxWidth: 280)
        .animation(.snappy, value: isEditing)
        .sensoryFeedback(.success, trigger: logTick)
    }
    
    private var headerRow: some View {
        HStack(spacing: 8) {
            if let imageData = message.imageData, let uiImage = UIImage(data: imageData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            Text(message.text == MealMenu.marker ? "Menu Dishes (\(items.count))" : (items.count > 1 ? "Meal Items (\(items.count))" : "Meal Estimate"))
                .font(.headline)
            Spacer()
            Button {
                isEditing.toggle()
            } label: {
                Image(systemName: isEditing ? "checkmark.circle.fill" : "pencil.circle")
            }
        }
    }
    
    private var addItemButton: some View {
        Button {
            items.append(MealItem(foodName: "New item", portionGrams: 0, carbs: 0, protein: 0, fat: 0, fiber: 0))
        } label: {
            Label("Add Item", systemImage: "plus.circle")
                .font(.subheadline)
        }
    }
    
    private var totalsRow: some View {
        VStack(spacing: 10) {
            Divider()
            HStack {
                Text("Total")
                    .font(.subheadline.bold())
                Spacer()
                HStack(spacing: 12) {
                    MealStat(label: "Carbs", value: totalCarbs, unit: "g")
                    MealStat(label: "Protein", value: totalProtein, unit: "g")
                    MealStat(label: "Fat", value: totalFat, unit: "g")
                    MealStat(label: "Fiber", value: totalFiber, unit: "g")
                }
            }
            MealAbsorptionBadge(carbs: totalCarbs, fat: totalFat, protein: totalProtein, fiber: totalFiber)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
    
    private var logMealButton: some View {
        VStack(spacing: 6) {
            Button {
                let names = String(items.map { $0.foodName }.joined(separator: ", ").prefix(60))
                logTick += 1
                logError = nil
                Task {
                    do {
                        try await appModel.logMeal(name: names, carbs: MealPrefs.loggedCarbs(totalCarbs, fiber: totalFiber), protein: totalProtein, fat: totalFat, fiber: totalFiber, insulin: nil, photo: message.imageData)
                        logged = true
                        MealHooks.afterLog(name: names, original: message.mealItems ?? [], final: items)
                    } catch {
                        logError = "Couldn't log: \(error.localizedDescription)"
                    }
                }
            } label: {
                Label(logged ? "Logged" : "Log This Meal", systemImage: logged ? "checkmark" : "plus")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(appModel.selectedTheme.color)
            .disabled(logged)

            let carbsToSend = MealPrefs.loggedCarbs(totalCarbs, fiber: totalFiber)
            let mealNames = String(items.map { $0.foodName }.joined(separator: ", ").prefix(60))
            Button {
                TrioHandoff.send(
                    carbs: carbsToSend,
                    fat: totalFat,
                    protein: totalProtein,
                    mealName: mealNames.isEmpty ? "Meal" : mealNames
                )
                copiedForTrio = true
            } label: {
                Label(
                    copiedForTrio
                        ? "Copied \(Int(carbsToSend.rounded()))g — Opening \(TrioHandoff.targetAppName)"
                        : "Copy \(Int(carbsToSend.rounded()))g & Open \(TrioHandoff.targetAppName)",
                    systemImage: "arrow.up.forward.app"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(appModel.selectedTheme.color).interactive(), in: .rect(cornerRadius: 14))
            if let logError {
                Text(logError).font(.caption).foregroundStyle(.red)
            }
            PendingUploadsNote()
        }
    }
}

struct MealItemRow: View {
    @Binding var item: MealItem
    let isEditing: Bool
    let canDelete: Bool
    let onDelete: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if isEditing {
                    TextField("Food name", text: $item.foodName)
                        .font(.subheadline.bold())
                        .textFieldStyle(.plain)
                } else {
                    Text(item.foodName)
                        .font(.subheadline.bold())
                }
                Spacer()
                if isEditing && canDelete {
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                    }
                }
            }
            
            if isEditing {
                MealStepper(label: "Carbs", value: $item.carbs, unit: "g")
                MealStepper(label: "Protein", value: $item.protein, unit: "g")
                MealStepper(label: "Fat", value: $item.fat, unit: "g")
                MealStepper(label: "Fiber", value: $item.fiber, unit: "g")
            } else {
                HStack(spacing: 12) {
                    MealStat(label: "Carbs", value: item.carbs, unit: "g")
                    MealStat(label: "Protein", value: item.protein, unit: "g")
                    MealStat(label: "Fat", value: item.fat, unit: "g")
                    MealStat(label: "Fiber", value: item.fiber, unit: "g")
                }
            }
        }
    }
}

struct MealStat: View {
    let label: String
    let value: Double
    let unit: String
    
    var body: some View {
        VStack(spacing: 2) {
            Text(String(format: "%.0f", value))
                .font(.title3.bold())
                .contentTransition(.numericText())
            Text("\(label) (\(unit))")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

struct MealStepper: View {
    let label: String
    @Binding var value: Double
    let unit: String
    
    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
            Spacer()
            Stepper(value: $value, in: 0...500, step: 1) {
                Text("\(Int(value))\(unit)")
                    .font(.subheadline.bold())
            }
        }
    }
}
