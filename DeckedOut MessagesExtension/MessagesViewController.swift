//
//  MessagesViewController.swift
//  DeckedOut MessagesExtension
//
//  Created by Sawyer Christensen on 6/19/25.
//

import UIKit
import Messages
import SwiftUI

class MessagesViewController: MSMessagesAppViewController {
    
    private var menuViewModel: MenuViewModel? //what keeps track of if the menu is compact/extended
    private var transcriptHeight: CGFloat = 200 //default fallback transcript live layout height. should never be 200. if it does, be suspicious...
    private var activeGameEngine: GameEngine?
    
    // MARK: – View Life-Cycle
    override func viewDidLoad() {
        super.viewDidLoad()
        PageFelt.lay(on: view) //the page is the felt, and every screen is laid on it clear
        // Before any view goes up, so nothing can start audio under the default category and stop the player's own music.
        AudioEngine.claimAmbientSession()
        setupFeedbackSystems()
        updateAccessibilityModal(for: presentationStyle)
        NotificationCenter.default.addObserver(self, selector: #selector(sceneWillDeactivate(_:)), name: UIScene.willDeactivateNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Fallback for first launch via App Store "Open" — willBecomeActive(with:) may not fire before the view is shown, leaving the screen blank. Only present if nothing is already loaded and we're not in a transcript instance or about to open into a game.
        if presentationStyle != .transcript
            && children.isEmpty
            && activeGameEngine == nil
            && activeConversation?.selectedMessage == nil {
            presentMenuView(for: presentationStyle)
        }
    }

    @objc private func sceneWillDeactivate(_ notification: Notification) { //for detecting scene closues on ipad
        guard let scene = notification.object as? UIScene,
              scene == view.window?.windowScene else { return }
        SoundManager.instance.stopBackgroundMusic(owner: self)
    }
    
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        //the screen the extension is on, for how far the menu's submenus slide (`HostScreen`)
        if let screen = view.window?.windowScene?.screen, HostScreen.shared.size != screen.bounds.size {
            HostScreen.shared.size = screen.bounds.size
        }
        let currentWidth = hostedWidth //the width the table is laid out at, which in a small card isn't the card's — see layoutFittedView()
        if let engine = activeGameEngine, engine.extensionWidth != currentWidth {
            engine.extensionWidth = currentWidth
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutFittedView() //the card changes size with rotation, the keyboard, compact/expanded, and a Duo opening or closing
    }

    private func setupFeedbackSystems() {
        _ = HapticManager.instance //init Haptic engine on main thread (required)

        Task { @MainActor in //init audio just off the synchronous launch path, but on the main thread
            _ = SoundManager.instance //starts the audio engine (session, decoding every effect) on its own queue, so the first sound plays instantly
        }

        /*Task.detached(priority: .utility) { //authenticate Game Center on background thread
            GameCenterManager.shared.authenticate()
            GameCenterManager.shared.syncAchievementsWithWinCounts()
        }*/
    }

    
    // MARK: - Conversation Handling
    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        // A theme bought in the sister app on this device lands in the shared App Group silently —
        // there's no notification for it, so re-read on every activation. Must be above the guard.
        StoreManager.shared.refreshSisterEntitlements()
        if presentationStyle != .transcript { WinTracker.shared.sync() } // wins from the player's other devices
        Task { await StoreManager.shared.loadProductsIfMissing() }
        guard let message = conversation.selectedMessage, // Do we have a message? Can we decode it?
            let gameInfo = extractGameInfo(from: message) else { //No message to decode, the user is opening the main menu
            if presentationStyle != .transcript && children.isEmpty {
                presentMenuView(for: presentationStyle, conversation: conversation)
            } else if let menuViewModel = menuViewModel {
                // The menu may have been presented during viewWillAppear before the conversation
                // was available, baking in a stale is1v1. Correct it now that we have the conversation.
                menuViewModel.is1v1 = isOneOnOneChat(conversation: conversation)
            }
            return
        }

        let isFromMe = !conversation.remoteParticipantIdentifiers.contains(message.senderParticipantIdentifier)

        if presentationStyle == .transcript {
            presentTranscriptView(for: gameInfo.type, stateData: gameInfo.data, isFromMe: isFromMe, localParticipantID: conversation.localParticipantIdentifier)
        } else {
            loadGameStateToMemory(from: message, conversation: conversation)
            // Becoming active again with the game still on screen — willResignActive stopped the
            // music on the way out, and willTransition won't fire to bring it back.
            if isShowingGameView { SoundManager.instance.startBackgroundMusic(owner: self) }
        }
    }

    override func contentSizeThatFits(_ size: CGSize) -> CGSize { //only triggers within a transcript view child of MSMessagesAppViewController
        return CGSize(width: size.width, height: transcriptHeight)
    }

    override func willResignActive(with conversation: MSConversation) { //immediate closing changes
        // Transcript instances resign constantly — a live-layout bubble is built and torn down for
        // every message sent or received — and they'd otherwise silence the game running above them.
        if presentationStyle != .transcript {
            SoundManager.instance.stopBackgroundMusic(owner: self)
        }
        super.willResignActive(with: conversation)
    }

    override func didResignActive(with conversation: MSConversation) { //after closing animation
        activeGameEngine?.saveMidTurnState(conversationID: conversation.localParticipantIdentifier.uuidString)
        super.didResignActive(with: conversation)
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        guard presentationStyle != .transcript else { return } // Transcript instances must never load game state or wire the send callback
        loadGameStateToMemory(from: message, conversation: conversation)
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        super.didReceive(message, conversation: conversation)
        guard presentationStyle != .transcript else { return } // Transcript instances must never load game state or wire the send callback
        loadGameStateToMemory(from: message, conversation: conversation)
    }

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.willTransition(to: presentationStyle)
        isTransitioning = true //the fit holds still while Messages animates the space, and is redone once it settles
        isSettling = false //the change's own settle takes over
        transitions += 1
        updateAccessibilityModal(for: presentationStyle)

        let isGameLoaded = activeGameEngine != nil
        let isShowingMenu = children.first is UIHostingController<MainMenuView>

        if !isGameLoaded && isShowingMenu { // Menu resizing
            withAnimation(.easeInOut(duration: 0.3)) {
                menuViewModel?.presentationStyle = presentationStyle }
            return
        }

        if presentationStyle == .expanded {
            if isGameLoaded { // A game IS loaded but game isn't on screen yet -> Show it.
                if let conversation = activeConversation, let selectedMessage = conversation.selectedMessage { // Make sure it's the game the user tapped
                    loadGameStateToMemory(from: selectedMessage, conversation: conversation, isExplicitChange: true)
                }
                presentGameView()
            } else {  // Expanded, but no game loaded -> Show Menu
                presentMenuView(for: presentationStyle)
            }
        } else { // view is compact -> Always Menu
            presentMenuView(for: presentationStyle)
        }
    }
    
    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        // Fitted again for the space the new style ends up with — a beat after Messages says it's
        // done, since the sheet is still settling into its last few points when it does, and a fit
        // worked out then would shrink a phone's screen for a frame. A second report of the same
        // change waits on from itself: a Duo's launch can report its drawer done twice, the first
        // while it's still sliding in short of its height, and a fit worked out from then shrank
        // the menu for a moment and grew it back.
        transitions += 1
        let transition = transitions
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, transition == transitions else { return }
            isTransitioning = false
            needsRefit = true
            keepsNextSettle = true
            view.setNeedsLayout()
        }
    }
    
    // MARK: - View Presentation
    private func presentTranscriptView(for gameType: GameType, stateData: Data, isFromMe: Bool, localParticipantID: UUID) {
        let rootView = decideTranscriptView(for: gameType, stateData: stateData, isFromMe: isFromMe, localParticipantID: localParticipantID)
        let transcriptViewController = UIHostingController(rootView: rootView)
        presentView(transcriptViewController)
    }

    @ViewBuilder
    private func decideTranscriptView(for gameType: GameType?, stateData: Data, isFromMe: Bool, localParticipantID: UUID) -> some View {
        switch gameType {
            
        case .ginRummy, .none: //.none is for users recieving a game from pre-2.0 users
            // Try V2 (groupchat multiplayer) first, then fall back to V1
            if let v2State = try? JSONDecoder().decode(GinRummyV2GameState.self, from: stateData) {
                if v2State.seats.contains(GinRummyManager.unclaimedSeat) {
                    GinTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    GinTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            // Legacy pre-3.0 Game State
            } else if let decodedState = try? JSONDecoder().decode(GinRummyGameState.self, from: stateData) {
                if decodedState.turnNumber == 0 { // Game invite
                    GinTranscriptInvite(
                        inviterCardBackOverride: decodedState.senderCardBack,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // 1v1 mid-game transcript view
                    GinTranscriptLegacy(
                        gameState: decodedState,
                        isFromMe: isFromMe,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.") // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }

            
        case .crazy8s:
            // Try V2 (groupchat multiplayer) first, then fall back to V1
            if let v2State = try? JSONDecoder().decode(Crazy8sV2GameState.self, from: stateData) {
                if v2State.seats.contains(Crazy8sManager.unclaimedSeat) {
                    Crazy8sTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    Crazy8sTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            // Legacy pre-3.0 Game State
            } else if let legacyState = try? JSONDecoder().decode(Crazy8sLegacyGameState.self, from: stateData) {
                if legacyState.turnNumber == 0 { // Game invite view
                    Crazy8sTranscriptInvite(
                        inviterCardBackOverride: legacyState.senderCardBack,
                        legacyVariant: legacyState.variant,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // 1v1 mid-game transcript view
                    Crazy8sTranscriptLegacy(
                        gameState: legacyState,
                        isFromMe: isFromMe,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
   
            
        case .golf:
            // Try V2 (groupchat multiplayer) first, then fall back to V1
            if let v2State = try? JSONDecoder().decode(GolfV2GameState.self, from: stateData) {
                if v2State.seats.contains(GolfManager.unclaimedSeat) {
                    GolfTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    GolfTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            // Legacy pre-3.0 Game State
            } else if let decodedState = try? JSONDecoder().decode(GolfGameState.self, from: stateData) {
                if decodedState.turnNumber == 0 { // Game invite
                    GolfTranscriptInvite(
                        inviterCardBackOverride: decodedState.senderCardBack,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // 1v1 mid-game transcript view
                    GolfTranscriptLegacy(
                        gameState: decodedState,
                        isFromMe: isFromMe,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }

        case .cribbage:
            // Try V2 (groupchat multiplayer) first, then fall back to V1
            if let v2State = try? JSONDecoder().decode(CribbageV2GameState.self, from: stateData) {
                if v2State.seats.contains(CribbageManager.unclaimedSeat) {
                    CribbageTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    CribbageTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else if let decodedState = try? JSONDecoder().decode(CribbageGameState.self, from: stateData) {
                if decodedState.turnNumber == 0 { // Game invite
                    CribbageTranscriptInvite(
                        inviterCardBackOverride: decodedState.senderCardBack,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // 1v1 mid-game transcript view
                    CribbageTranscriptLegacy(
                        gameState: decodedState,
                        isFromMe: isFromMe,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
        case .hearts: //V2 only: there is no 1v1 Hearts, so no legacy fallback
            if let v2State = try? JSONDecoder().decode(HeartsV2GameState.self, from: stateData) {
                if v2State.seats.contains(HeartsManager.unclaimedSeat) {
                    HeartsTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    HeartsTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
        case .idiot: //V2 only, even for two players: there is no legacy fallback
            if let v2State = try? JSONDecoder().decode(IdiotV2GameState.self, from: stateData) {
                if v2State.seats.contains(IdiotManager.unclaimedSeat) {
                    IdiotTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    IdiotTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
        case .scopa: //V2 only, even for two players: there is no legacy fallback
            if let v2State = try? JSONDecoder().decode(ScopaV2GameState.self, from: stateData) {
                if v2State.seats.contains(ScopaManager.unclaimedSeat) {
                    ScopaTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    ScopaTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
        case .euchre: //V2 only: there is no 1v1 Euchre, so no legacy fallback
            if let v2State = try? JSONDecoder().decode(EuchreV2GameState.self, from: stateData) {
                if v2State.seats.contains(EuchreManager.unclaimedSeat) {
                    EuchreTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    EuchreTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
        case .spades: //V2 only: there is no 1v1 Spades, so no legacy fallback
            if let v2State = try? JSONDecoder().decode(SpadesV2GameState.self, from: stateData) {
                if v2State.seats.contains(SpadesManager.unclaimedSeat) {
                    SpadesTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    SpadesTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
        case .whot: //V2 only, even for two players: there is no legacy fallback
            if let v2State = try? JSONDecoder().decode(WhotV2GameState.self, from: stateData) {
                if v2State.seats.contains(WhotManager.unclaimedSeat) {
                    WhotTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    WhotTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
        case .yaniv: //V2 only, even for two players: there is no legacy fallback
            if let v2State = try? JSONDecoder().decode(YanivV2GameState.self, from: stateData) {
                if v2State.seats.contains(YanivManager.unclaimedSeat) {
                    YanivTranscriptInvite( // Game invite view
                        gameState: v2State,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    YanivTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture {
                        self.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }
        case .unknown:
            Text("New game! \nUpdate your app to play!")
                .font(.system(.headline, design: .serif, weight: .semibold))
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity)
                .background(FeltBackgroundView())
        }
    }
    
    private func presentMenuView(for presentationStyle: MSMessagesAppPresentationStyle, conversation: MSConversation? = nil) {
        // During willBecomeActive(with:) the conversation is only available as the passed-in
        // parameter — self.activeConversation is still nil — so callers forward it explicitly.
        let resolvedConversation = conversation ?? activeConversation
        let viewModel = MenuViewModel(presentationStyle: presentationStyle, is1v1: isOneOnOneChat(conversation: resolvedConversation))
        self.menuViewModel = viewModel

        let menuView = MainMenuView(viewModel: viewModel) { [weak self] gameType, selectedSize in
            guard let self = self, let conversation = self.activeConversation else { return }
            self.createGame(conversation: conversation, gameType: gameType, handSize: selectedSize)
        }

        presentView(UIHostingController(rootView: menuView))
        SoundManager.instance.stopBackgroundMusic(owner: self)
    }

    /// The menu is the only non-game thing this controller ever presents outside a transcript, so
    /// "showing something that isn't the menu" is the game.
    private var isShowingGameView: Bool { !children.isEmpty && !(children.first is UIHostingController<MainMenuView>) }
    
    private func presentGameView() {
        guard let engine = activeGameEngine else { return }
        let gameViewController: UIViewController
        
        if let ginManager = engine as? GinRummyManager {
            if self.children.first is UIHostingController<GinRootView> { return }
            gameViewController = UIHostingController(rootView: GinRootView(game: ginManager))
            
        } else if let crazy8sManager = engine as? Crazy8sManager {
            if self.children.first is UIHostingController<Crazy8sRootView> { return }
            gameViewController = UIHostingController(rootView: Crazy8sRootView(game: crazy8sManager))
            
        } else if let golfManager = engine as? GolfManager {
            if self.children.first is UIHostingController<GolfRootView> { return }
            gameViewController = UIHostingController(rootView: GolfRootView(game: golfManager))

        } else if let cribbageManager = engine as? CribbageManager {
            if self.children.first is UIHostingController<CribbageRootView> { return }
            gameViewController = UIHostingController(rootView: CribbageRootView(game: cribbageManager))

        } else if let spadesManager = engine as? SpadesManager {
            if self.children.first is UIHostingController<SpadesRootView> { return }
            gameViewController = UIHostingController(rootView: SpadesRootView(game: spadesManager))

        } else if let heartsManager = engine as? HeartsManager {
            if self.children.first is UIHostingController<HeartsRootView> { return }
            gameViewController = UIHostingController(rootView: HeartsRootView(game: heartsManager))

        } else if let euchreManager = engine as? EuchreManager {
            if self.children.first is UIHostingController<EuchreRootView> { return }
            gameViewController = UIHostingController(rootView: EuchreRootView(game: euchreManager))

        } else if let idiotManager = engine as? IdiotManager {
            if self.children.first is UIHostingController<IdiotRootView> { return }
            gameViewController = UIHostingController(rootView: IdiotRootView(game: idiotManager))

        } else if let scopaManager = engine as? ScopaManager {
            if self.children.first is UIHostingController<ScopaRootView> { return }
            gameViewController = UIHostingController(rootView: ScopaRootView(game: scopaManager))

        } else if let whotManager = engine as? WhotManager {
            if self.children.first is UIHostingController<WhotRootView> { return }
            gameViewController = UIHostingController(rootView: WhotRootView(game: whotManager))

        } else if let yanivManager = engine as? YanivManager {
            if self.children.first is UIHostingController<YanivRootView> { return }
            gameViewController = UIHostingController(rootView: YanivRootView(game: yanivManager))

        } else {
            return
        }
        
        presentView(gameViewController)
        engine.extensionWidth = hostedWidth //once the table is up: it's fitted to its own height, not the menu's
        SoundManager.instance.startBackgroundMusic(owner: self)
    }
    
    private func presentView(_ viewController: UIViewController) {
        //remove all existing child view controllers
        removeAllChildViewControllers()
        
        //add the new view controller
        self.addChild(viewController)
        viewController.view.frame = self.view.bounds
        viewController.view.backgroundColor = .clear //a hosting view is white: the felt is the page under it (`PageFelt`)
        self.view.addSubview(viewController.view)

        if fitsHostedViewToDesignSize {
            // Sized and scaled by hand in layoutFittedView() — edge constraints would pin the
            // view's bounds to the card's, which is exactly the size it must NOT be laid out at
            // when the card is smaller than the design.
            viewController.view.translatesAutoresizingMaskIntoConstraints = true
            viewController.view.autoresizingMask = []
            needsRefit = true //a table and the menu are fitted to different heights
            layoutFittedView()
        } else {
            viewController.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                viewController.view.topAnchor.constraint(equalTo: self.view.topAnchor),
                viewController.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
                viewController.view.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
                viewController.view.trailingAnchor.constraint(equalTo: self.view.trailingAnchor)
            ])
        }

        viewController.didMove(toParent: self)
    }

    // MARK: - Fitting the phone layout to a smaller space
    //
    // Every interactive screen — menu, submenus, tables, rules — was designed against an iPhone's
    // Messages sheet, and on most iPhones it's what they get. Anywhere else the space can be
    // smaller: Messages hosts the extension on an iPad in a floating card whose size has nothing to do
    // with the device (393x703 on one 11" iPad, 320x481 on another, different again in landscape), an
    // iPhone Duo's sheets are shorter shut and on its side, and a small iPhone's are shorter too. Laid
    // out straight into a space smaller than the design, the screens don't reflow — they overflow: the
    // title runs edge to edge, the hand climbs over the buttons, the top and bottom of a table are cut
    // off.
    //
    // So a space smaller than the design has the hosted view laid out at the size it was designed for
    // and then scaled, as one piece, down to fit. Nothing inside has to know: every screen sees at
    // least the space it was made for. Decided by the space alone, never the device, and it only ever
    // scales DOWN — a space at least as large as the design is laid out 1:1, as it always was.

    /// The space an expanded table needs: the narrowest iPhone's width, and room for Golf's two grids
    /// of cards with the deck between them, the tallest table. No taller than that, so every iPhone
    /// whose sheet already holds it (793 points on an iPhone 15 or 16) keeps its tables at full size.
    /// (PocketPoker's tables need more: 812.)
    private static let tableDesignSize = CGSize(width: 375, height: 790)
    /// The space the expanded menu needs, which is less: held to a table's, it would be drawn smaller
    /// than it has to be on an iPad or an iPhone Duo.
    private static let menuDesignSize = CGSize(width: 375, height: 700)
    /// The space a compact screen needs: the drawer an iPhone gives it, over the height of the keyboard and its
    /// suggestions bar. A keyboard without the bar (Malay's, or any with Predictive Text off) leaves a drawer 44
    /// points shorter, where the menu's title would go under the handle.
    private static let compactDesignSize = CGSize(width: 375, height: 335)

    /// Whether Messages is moving between compact and expanded. The space can pass through sizes on
    /// the way, and arrives a moment before Messages says it's done, so the fit isn't worked out
    /// afresh from it: a phone would see its screens shrink and grow back mid-change. It's fitted for
    /// where the change is heading instead (`heading(to:)`), and worked out exactly once it settles.
    private var isTransitioning = false
    /// Counts transitions and Messages' reports of their ends, so a fit waiting on one that's been
    /// overtaken — by the next change, or by another report of this one's end — waits on.
    private var transitions = 0
    /// The scale `layoutFittedView` last applied.
    private var appliedFitScale: CGFloat = 1
    /// The space's width when the scale was last worked out, nil until it first is.
    private var fittedWidth: CGFloat?
    /// Set once Messages has finished moving the space, so the next layout works the scale out afresh.
    private var needsRefit = true
    /// The space each presentation style last settled at, and the window it was in: where a change
    /// to that style is heading the next time.
    private var settledSpaces: [MSMessagesAppPresentationStyle: (space: CGSize, window: CGSize)] = [:]
    /// Set once a compact/expanded change or a settle (`isSettling`) has finished, so the space the
    /// next layout settles at is kept for later launches too (`SettledSheets`). Only those: a
    /// launch's first layouts pass through other sizes on the way in (a Duo's drawer starts out the
    /// size of the whole window), and keeping one of those would mislead the next launch.
    private var keepsNextSettle = false
    /// Whether the space is still arriving after a change outside a compact/expanded one that a drag
    /// can't make: to a new width (a rotation, a Duo opening or closing), or from the size of the
    /// whole window, a launch's stand-in for the sheet. Messages doesn't always say: a Duo's launch
    /// can report its drawer done while it's still the whole window, then bring it in at 266 points
    /// and grow it to 300 without a word, and a fit worked out at the 266 was held for good once the
    /// height alone changed. Until the space has held still a moment, the fit is for where this
    /// width last settled, or for each size as it comes if it's never been seen.
    private var isSettling = false
    /// The space the settle last saw, and a count of its changes, so it ends after the last one.
    private var settlingSpace: CGSize = .zero
    private var settlingMoves = 0
    /// Whether the space was the whole window when the scale was last worked out.
    private var fittedWholeWindow = false

    /// Never a transcript bubble — those are sized by `contentSizeThatFits`.
    private var fitsHostedViewToDesignSize: Bool { presentationStyle != .transcript }

    /// Whether the next layout works the scale out from the space it's given, rather than holding
    /// it: not mid-change or mid-settle, and either one has just ended or the width is new.
    private var refitsFromSpace: Bool {
        !isTransitioning && !isSettling && (needsRefit || fittedWidth != view.bounds.width)
    }

    /// How far the hosted view is scaled down to fit; 1 when the space already fits the design.
    ///
    /// Worked out from the space only when it has settled: on the first layout, once a
    /// compact/expanded change is over, and once the space has held still after a change Messages
    /// didn't report (`isSettling`). During a change it's the fit for where the change is heading,
    /// from its first frame — holding the old style's scale instead drew an expanded screen at the
    /// compact drawer's 1:1 into a Duo's sheet, too big for it, until the fit caught up a quarter
    /// of a second later and it shrank. Otherwise a change in height alone keeps the scale — that's
    /// the sheet being dragged, which Messages doesn't report as a transition until the finger lets
    /// go. Refitting to every height on the way down would shrink the whole screen, felt and all,
    /// and open bands at the sides; held, the sheet slides down over a screen that stays pinned to
    /// its top, as it always did.
    private var fitScale: CGFloat {
        guard fitsHostedViewToDesignSize else { return 1 }
        if isTransitioning { return fit(heading(to: presentationStyle)) }
        if isSettling { return fit(settledSpace(presentationStyle) ?? view.bounds.size) }
        if !refitsFromSpace { return appliedFitScale }
        return fit(view.bounds.size)
    }

    /// The design scaled down, if need be, to fit `space`, for the current presentation style.
    private func fit(_ space: CGSize) -> CGFloat {
        guard space.width > 0, space.height > 0 else { return 1 }
        let design = presentationStyle == .compact ? Self.compactDesignSize
            : isShowingGameView ? Self.tableDesignSize : Self.menuDesignSize
        return min(1, space.width / design.width, space.height / design.height)
    }

    /// The space a change to `style` is heading for, at the width the space has now: where that
    /// style last settled in this window, in this launch or an earlier one, or the very first time,
    /// the most it can be. An expanded sheet reaches up to the window's top inset and no further (on
    /// most iPhones that's taller than the design, so they're never scaled mid-change, kept or not);
    /// a compact drawer is taken to be the design's height. The guess is a few points
    /// off where Messages leaves a margin above the sheet, as on a Duo shut (670 of 678), which the
    /// fit corrects once the change settles — only ever the first time, since that's then kept.
    private func heading(to style: MSMessagesAppPresentationStyle) -> CGSize {
        if let settled = settledSpace(style) { return settled }
        guard let window = view.window else { return view.bounds.size }
        switch style {
        case .compact: return CGSize(width: view.bounds.width, height: Self.compactDesignSize.height)
        default: return CGSize(width: view.bounds.width, height: window.bounds.height - window.safeAreaInsets.top)
        }
    }

    /// Where `style` last settled at the space's width in this window, in this launch or an earlier
    /// one; nil if it hasn't.
    private func settledSpace(_ style: MSMessagesAppPresentationStyle) -> CGSize? {
        let width = view.bounds.width
        guard let window = view.window else { return nil }
        if let height = SettledSheets.height(style, window: window.bounds.size, width: width) {
            return CGSize(width: width, height: height)
        }
        if let settled = settledSpaces[style], settled.window == window.bounds.size, settled.space.width == width {
            return settled.space
        }
        return nil
    }

    /// Starts or extends the settle that follows a change of the space Messages didn't report
    /// (`isSettling`): it ends, and the fit is worked out from the space, a quarter of a second after
    /// the space last changed.
    private func settle(_ space: CGSize) {
        if !isSettling {
            guard !isTransitioning, !needsRefit, let fittedWidth else { return }
            let leftWholeWindow = fittedWholeWindow && space != view.window?.bounds.size
            guard fittedWidth != space.width || leftWholeWindow else { return }
            isSettling = true
            settlingSpace = .zero
        }
        guard space != settlingSpace else { return }
        settlingSpace = space
        settlingMoves += 1
        let move = settlingMoves
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, move == settlingMoves, isSettling, !isTransitioning else { return }
            isSettling = false
            needsRefit = true
            keepsNextSettle = true
            view.setNeedsLayout()
        }
    }

    /// The width the hosted screen is actually laid out at: the space's, in design points.
    private var hostedWidth: CGFloat { view.bounds.width / fitScale }

    private func layoutFittedView() {
        guard fitsHostedViewToDesignSize, let hosted = children.first?.view,
              hosted.translatesAutoresizingMaskIntoConstraints else { return }
        let space = view.bounds
        if space.width > 0, space.height > 0 { settle(space.size) }
        let scale = fitScale
        if refitsFromSpace, space.width > 0, space.height > 0 {
            fittedWidth = space.width
            fittedWholeWindow = space.size == view.window?.bounds.size
            needsRefit = false
            if let window = view.window {
                settledSpaces[presentationStyle] = (space.size, window.bounds.size)
                // Not the whole window: that's a launch's stand-in for the sheet, never a sheet,
                // and where a sheet does fill it the guess is the window anyway.
                if keepsNextSettle, space.size != window.bounds.size {
                    SettledSheets.keep(space.size, presentationStyle, window: window.bounds.size)
                }
            }
            keepsNextSettle = false
        }
        appliedFitScale = scale
        // bounds + center rather than frame: frame is undefined once a transform is applied.
        let bounds = CGRect(x: 0, y: 0, width: space.width / scale, height: space.height / scale)
        let center = CGPoint(x: space.midX, y: space.midY)
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        if hosted.bounds != bounds { hosted.bounds = bounds }
        if hosted.center != center { hosted.center = center }
        if hosted.transform != transform { hosted.transform = transform }
    }

    private func removeAllChildViewControllers() {
        if presentedViewController != nil { dismiss(animated: false) } //the rules, which would stay up without the screen that opened them
        for child in self.children {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
    }
    
    private func updateAccessibilityModal(for presentationStyle: MSMessagesAppPresentationStyle) {
        view.accessibilityViewIsModal = (presentationStyle == .expanded) //in order to block the imessage elements underneath the view from being recognized/assigned numbers
    }
    
    // MARK: - Game Sending
    private func createGame(conversation: MSConversation, gameType: GameType, handSize: Int = 7) {
        let session = MSSession()
        let message = MSMessage(session: session)
        let templateLayout = MSMessageTemplateLayout()
        
        //define template loadout view for non-iOS or iPadOS devices (macOS, visionOS, etc)
        templateLayout.image = UIImage(named: "CardGamesDefault")
        
        switch gameType {
        case .ginRummy:
            GinRummyManager.shared.handSize = handSize
            self.activeGameEngine = GinRummyManager.shared
            templateLayout.image = UIImage(named: "GinDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Gin!", comment: "Gin invite caption/summary") //need to use NSLocalizedString here because it is not in a SwiftUI view and therefore automatically included in the localizable catalog. this adds it manually
        case .crazy8s:
            //Pick the rule variant from the creator's region (German → Mau Mau). The chosen
            //variant is baked into the game state below, so every recipient plays by it regardless of their own region.
            Crazy8sManager.shared.variant = Crazy8sVariant.forCurrentRegion()
            self.activeGameEngine = Crazy8sManager.shared
            templateLayout.image = UIImage(named: "Crazy8sDefault")
            templateLayout.caption = String(localized: "Let's Play \(Crazy8sManager.shared.variant.displayName)!", comment: "Crazy 8s invite caption/summary, %@ is the game/variant name")
        case .golf:
            self.activeGameEngine = GolfManager.shared
            templateLayout.image = UIImage(named: "GolfDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Golf!", comment: "Golf invite caption/summary")
        case .cribbage:
            self.activeGameEngine = CribbageManager.shared
            templateLayout.image = UIImage(named: "CribbageDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Cribbage!", comment: "Cribbage invite caption/summary")
        case .spades: //always a four-seat lobby, so no 1v1 gate
            self.activeGameEngine = SpadesManager.shared
            templateLayout.image = UIImage(named: "SpadesDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Spades!", comment: "Spades invite caption/summary")
        case .hearts: //likewise
            self.activeGameEngine = HeartsManager.shared
            templateLayout.image = UIImage(named: "HeartsDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Hearts!", comment: "Hearts invite caption/summary")
        case .euchre: //likewise
            self.activeGameEngine = EuchreManager.shared
            templateLayout.image = UIImage(named: "EuchreDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Euchre!", comment: "Euchre invite caption/summary")
        case .idiot: //always a 2-5 seat lobby, so no 1v1 gate. The creator's region picks the rules (Vändtia in Sweden), as createNewGameState does
            self.activeGameEngine = IdiotManager.shared
            templateLayout.image = UIImage(named: "IdiotDefault")
            templateLayout.caption = IdiotVariant.forCurrentRegion().inviteCaption
        case .scopa: //always a 2-4 seat lobby, so no 1v1 gate
            self.activeGameEngine = ScopaManager.shared
            templateLayout.image = UIImage(named: "ScopaDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Scopa!", comment: "Scopa invite caption/summary")
        case .whot: //always a 2-5 seat lobby, so no 1v1 gate
            self.activeGameEngine = WhotManager.shared
            templateLayout.image = UIImage(named: "WhotDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Whot!", comment: "Whot invite caption/summary")
        case .yaniv: //always a 2-5 seat lobby, so no 1v1 gate
            self.activeGameEngine = YanivManager.shared
            templateLayout.image = UIImage(named: "YanivDefault")
            templateLayout.caption = NSLocalizedString("Let's Play Yaniv!", comment: "Yaniv invite caption/summary")
        case .unknown:
            fatalError("Cannot create a game with an unknown type")
        }
        
        message.layout = templateLayout
        message.summaryText = templateLayout.caption
        
        setupEngineListener()

        // Build a stable seat list from unique participants. In self-text chats,
        // there may be only one unique identifier, but we still want a 2-seat game.
        let seats = normalizedSeats(for: conversation)
        guard let stateData = activeGameEngine?.createNewGameState(seats: seats) else {
            print("Error: Could not generate starting game state for \(gameType)")
            return
        }
        let jsonString = stateData.base64EncodedString()
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "is1v1", value: String(activeGameEngine?.is1v1 ?? true)),
            URLQueryItem(name: "gameType", value: gameType.rawValue),
            URLQueryItem(name: "gameState", value: jsonString)]
        message.url = components.url
        
        //set the template view as the backup to our live layout transcript view
        let liveLayout = MSMessageLiveLayout(alternateLayout: templateLayout)
        message.layout = liveLayout
        
        requestPresentationStyle(.compact)
        
        conversation.insert(message) { error in //could change to send later(?)!
            if let error = error {
                print("Error inserting message: \(error.localizedDescription)")
            }
        }
        
        self.activeGameEngine = nil //set it back to nil to fix view transition bug. If we don't, willTransition thinks theres an active game when it hasn't been sent yet. activeGameEngine gets reactivated in didReceive/didSelect anyway
    }
    
    func sendGameMove(gameType: GameType, stateData: Data) {
        // Further package the game state
        let stateDataJSONString = stateData.base64EncodedString()
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "is1v1", value: String(activeGameEngine?.is1v1 ?? true)),
            URLQueryItem(name: "gameType", value: gameType.rawValue),
            URLQueryItem(name: "gameState", value: stateDataJSONString)]
        
        // Create the message & attach data
        let conversation = activeConversation!
        //print("conversation:", conversation)
        let selectedMessage = conversation.selectedMessage!
        //print("selectedMessage:", selectedMessage)
        let session = selectedMessage.session!
        //print("session:", session)
        let message = MSMessage(session: session)
        //print("message:", message)
        message.url = components.url
        
        // Set basic template appearance
        let templateLayout = MSMessageTemplateLayout() //this will be overridden later with transcript view, this is just for non-live-layout platforms
        
        if activeGameEngine?.isGameOver == true {
            templateLayout.image = UIImage(named: "CardGameWon") //set as default here, override with game specific images later
            
            switch gameType {
            case .ginRummy:
                //templateLayout.image = UIImage(named: "GinGameWon")
                if let ginManager = activeGameEngine as? GinRummyManager,
                   let roundWinType = ginManager.currentRoundWinType {
                    switch roundWinType {
                    case .gin:
                        templateLayout.caption = NSLocalizedString("I won in Gin!", comment: "Gin template win caption/summary")
                    case .knock:
                        templateLayout.caption = NSLocalizedString("I won by knock in Gin!", comment: "Gin template win caption/summary for knocking")
                    case .undercut:
                        templateLayout.caption = NSLocalizedString("You won by undercut in Gin!", comment: "Gin template win caption/summary for undercut")
                    }
                } else {
                    templateLayout.caption = NSLocalizedString("I won in Gin!", comment: "Gin template win caption/summary")
                }
            case .crazy8s:
                templateLayout.caption = String(localized: "I won in \(Crazy8sManager.shared.variant.displayName)!", comment: "Crazy 8s template win caption/summary, %@ is the game/variant name")
            case .golf:
                if activeGameEngine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Golf!", comment: "Golf template win caption/summary")
                } else {
                    templateLayout.caption = NSLocalizedString("You won in Golf!", comment: "Golf template win caption/summary")
                }
            case .cribbage:
                if activeGameEngine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Cribbage!", comment: "Cribbage template win caption/summary")
                } else {
                    templateLayout.caption = NSLocalizedString("You won in Cribbage!", comment: "Cribbage template win caption/summary")
                }
            case .spades:
                if activeGameEngine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Spades!", comment: "Spades template win caption/summary")
                } else {
                    templateLayout.caption = NSLocalizedString("You won in Spades!", comment: "Spades template win caption/summary")
                }
            case .hearts:
                if activeGameEngine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Hearts!", comment: "Hearts template win caption/summary")
                } else {
                    templateLayout.caption = NSLocalizedString("You won in Hearts!", comment: "Hearts template win caption/summary")
                }
            case .euchre:
                if activeGameEngine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Euchre!", comment: "Euchre template win caption/summary")
                } else {
                    templateLayout.caption = NSLocalizedString("You won in Euchre!", comment: "Euchre template win caption/summary")
                }
            case .idiot: //the seat that goes out second to last ends the game, so the sender is never the Idiot
                templateLayout.caption = IdiotManager.shared.variant.gameOverCaption(senderWon: activeGameEngine?.playerHasWon == true)
            case .scopa:
                if activeGameEngine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Scopa!", comment: "Scopa template win caption/summary")
                } else {
                    templateLayout.caption = NSLocalizedString("You won in Scopa!", comment: "Scopa template win caption/summary")
                }
            case .whot:
                if activeGameEngine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Whot!", comment: "Whot template win caption/summary")
                } else {
                    templateLayout.caption = NSLocalizedString("You won in Whot!", comment: "Whot template win caption/summary")
                }
            case .yaniv:
                if activeGameEngine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Yaniv!", comment: "Yaniv template win caption/summary")
                } else {
                    templateLayout.caption = NSLocalizedString("You won in Yaniv!", comment: "Yaniv template win caption/summary")
                }
            case .unknown:
                templateLayout.caption = NSLocalizedString("I won!", comment: "Default template win caption/summary")
            }
            
            message.summaryText = templateLayout.caption //message summary always same as caption in win case
            
        } else { //its a normal non-winning game move
            templateLayout.image = UIImage(named: "CardGamesDefault")  //set as default here, override with game-specific images later
            
            switch gameType {
            case .ginRummy:
                templateLayout.image = UIImage(named: "GinDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Gin!", comment: "Gin Rummy template message caption")
            case .crazy8s:
                templateLayout.image = UIImage(named: "Crazy8sDefault")
                templateLayout.caption = String(localized: "Your turn in \(Crazy8sManager.shared.variant.displayName)!", comment: "Crazy 8s template message caption, %@ is the game/variant name")
            case .golf:
                templateLayout.image = UIImage(named: "GolfDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Golf!", comment: "Golf template message caption")
            case .cribbage:
                templateLayout.image = UIImage(named: "CribbageDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Cribbage!", comment: "Cribbage template message caption")
            case .spades:
                templateLayout.image = UIImage(named: "SpadesDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Spades!", comment: "Spades template message caption")
            case .hearts:
                templateLayout.image = UIImage(named: "HeartsDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Hearts!", comment: "Hearts template message caption")
            case .euchre:
                templateLayout.image = UIImage(named: "EuchreDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Euchre!", comment: "Euchre template message caption")
            case .idiot:
                templateLayout.image = UIImage(named: "IdiotDefault")
                templateLayout.caption = IdiotManager.shared.variant.turnCaption
            case .scopa:
                templateLayout.image = UIImage(named: "ScopaDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Scopa!", comment: "Scopa template message caption")
            case .whot:
                templateLayout.image = UIImage(named: "WhotDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Whot!", comment: "Whot template message caption")
            case .yaniv:
                templateLayout.image = UIImage(named: "YanivDefault")
                templateLayout.caption = NSLocalizedString("Your turn in Yaniv!", comment: "Yaniv template message caption")
            case .unknown:
                templateLayout.caption = NSLocalizedString("Your turn!", comment: "Default template message caption (never gets shown)")
            }

            if let cribbageManager = activeGameEngine as? CribbageManager, let moveSummary = cribbageManager.lastMoveSummary {
                message.summaryText = moveSummary //cribbage has no discard pile; it summarizes the turn itself
            } else if let discardedCard = activeGameEngine?.discardPile.last {
                message.summaryText = String(localized: "Discarded \(discardedCard.rank.localizedName) of \(discardedCard.suit.localizedName)")
            } else {
                message.summaryText = templateLayout.caption
            }
        }
        
        // Override templateLayout with transcript view
        let liveLayout = MSMessageLiveLayout(alternateLayout: templateLayout)
        message.layout = liveLayout
        
        // ...aaaand send!
        conversation.send(message) { error in
            if let error = error {
                print(error.localizedDescription)
            }
            else {
                //sent with no errors
                self.activeGameEngine?.clearMidTurnState(conversationID: conversation.localParticipantIdentifier.uuidString)
            }
        }

        // Assistive tech users don't generate a "recent touch interaction" with their move, so conversation.send only stages the message in the input field instead of sending it. Collapsing to compact surfaces the input field with the Send button so the user knows to send manually. Voice Control has no public detection API, so we check related assistive tech as a proxy.
        if UIAccessibility.isVoiceOverRunning
            || UIAccessibility.isSwitchControlRunning
            || UIAccessibility.isAssistiveTouchRunning
            || UIAccessibility.isSpeakScreenEnabled
            || UIAccessibility.isSpeakSelectionEnabled {
            requestPresentationStyle(.compact)
        }
    }
    
    private func sendJoinMessage(session: MSSession, conversation: MSConversation, gameType: GameType, is1v1: Bool, stateData: Data) {
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "is1v1", value: String(is1v1)),
            URLQueryItem(name: "gameType", value: gameType.rawValue),
            URLQueryItem(name: "gameState", value: stateData.base64EncodedString())]

        let message = MSMessage(session: session)
        message.url = components.url

        let templateLayout = MSMessageTemplateLayout()
        switch gameType {
        case .ginRummy:
            templateLayout.image = UIImage(named: "GinDefault")
            templateLayout.caption = NSLocalizedString("Joined Gin!", comment: "Gin join caption/summary")
        case .crazy8s:
            templateLayout.image = UIImage(named: "Crazy8sDefault")
            templateLayout.caption = String(localized: "Joined \(Crazy8sManager.shared.variant.displayName)!", comment: "Crazy 8s join caption/summary, %@ is the game/variant name")
        case .golf:
            templateLayout.image = UIImage(named: "GolfDefault")
            templateLayout.caption = NSLocalizedString("Joined Golf!", comment: "Golf join caption/summary")
        case .cribbage:
            templateLayout.image = UIImage(named: "CribbageDefault")
            templateLayout.caption = NSLocalizedString("Joined Cribbage!", comment: "Cribbage join caption/summary")
        case .spades:
            templateLayout.image = UIImage(named: "SpadesDefault")
            templateLayout.caption = NSLocalizedString("Joined Spades!", comment: "Spades join caption/summary")
        case .hearts:
            templateLayout.image = UIImage(named: "HeartsDefault")
            templateLayout.caption = NSLocalizedString("Joined Hearts!", comment: "Hearts join caption/summary")
        case .euchre:
            templateLayout.image = UIImage(named: "EuchreDefault")
            templateLayout.caption = NSLocalizedString("Joined Euchre!", comment: "Euchre join caption/summary")
        case .idiot:
            templateLayout.image = UIImage(named: "IdiotDefault")
            templateLayout.caption = IdiotManager.shared.variant.joinCaption
        case .scopa:
            templateLayout.image = UIImage(named: "ScopaDefault")
            templateLayout.caption = NSLocalizedString("Joined Scopa!", comment: "Scopa join caption/summary")
        case .whot:
            templateLayout.image = UIImage(named: "WhotDefault")
            templateLayout.caption = NSLocalizedString("Joined Whot!", comment: "Whot join caption/summary")
        case .yaniv:
            templateLayout.image = UIImage(named: "YanivDefault")
            templateLayout.caption = NSLocalizedString("Joined Yaniv!", comment: "Yaniv join caption/summary")
        default:
            templateLayout.image = UIImage(named: "CardGamesDefault")
            templateLayout.caption = NSLocalizedString("Joined the game!", comment: "Default join caption/summary (Placeholder, should never show)")
        }
        message.summaryText = templateLayout.caption

        let liveLayout = MSMessageLiveLayout(alternateLayout: templateLayout)
        message.layout = liveLayout

        conversation.send(message)

        // Assistive tech users don't generate a "recent touch interaction" with their join, so conversation.send only stages the message in the input field instead of sending it. Collapsing to compact surfaces the input field with the Send button so the user knows to send manually. Voice Control has no public detection API, so we check related assistive tech as a proxy.
        if UIAccessibility.isVoiceOverRunning
            || UIAccessibility.isSwitchControlRunning
            || UIAccessibility.isAssistiveTouchRunning
            || UIAccessibility.isSpeakScreenEnabled
            || UIAccessibility.isSpeakSelectionEnabled {
            requestPresentationStyle(.compact)
        }
    }
    
    // A chat is "1v1" when there are at most two unique participants. This covers a normal
    // one-on-one conversation (local + one remote) and texting yourself for testing (only the
    // local participant). Three or more unique participants means a group chat. Mirrors the
    // seat logic used to build game state in normalizedSeats(for:).
    private func isOneOnOneChat(conversation: MSConversation?) -> Bool {
        guard let conversation = conversation else { return true }
        return normalizedSeats(for: conversation).count == 2
    }

    private func normalizedSeats(for conversation: MSConversation) -> [UUID] {
        var uniqueSeats: [UUID] = []
        for participantID in [conversation.localParticipantIdentifier] + conversation.remoteParticipantIdentifiers {
            if !uniqueSeats.contains(participantID) {
                uniqueSeats.append(participantID)
            }
        }

        // If the user is texting themselves, keep gameplay as a 2-seat match.
        if uniqueSeats.count == 1, let localID = uniqueSeats.first {
            return [localID, localID]
        }

        return uniqueSeats
    }

    // MARK: - Helper Functions
    private func extractGameInfo(from message: MSMessage) -> (type: GameType, data: Data, is1v1: Bool)? {
        guard let url = message.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }

        // Extract the state data first (both old and new apps will always have this)
        guard let stateString = components.queryItems?.first(where: { $0.name == "gameState" })?.value,
              let stateData = Data(base64Encoded: stateString) else { return nil }

        // Look for the game type. If present, set it. If unrecognized (outdated client), default to unknown.
        // If missing, default to Gin Rummy (legacy support for users still on 1.x)
        let gameType: GameType
        if let typeString = components.queryItems?.first(where: { $0.name == "gameType" })?.value {
            gameType = GameType(rawValue: typeString) ?? .unknown
        } else {
            gameType = .ginRummy
        }

        // "isSinglePlayer" fallback removed (accepted trade-off: any surviving group-chat
        // message from the pre-"is1v1" window, 2026-05-10 to 2026-06-16, will now fail to
        // load as a group game). Absent = legacy 1.x message or that stale window, defaults to 1v1 (true).
        let is1v1String = components.queryItems?.first(where: { $0.name == "is1v1" })?.value
        let is1v1 = Bool(is1v1String ?? "true") ?? true

        return (type: gameType, data: stateData, is1v1: is1v1)
    }
    
    private func loadGameStateToMemory(from message: MSMessage, conversation: MSConversation, isExplicitChange: Bool = false) {
        guard let gameInfo = extractGameInfo(from: message) else { return }

        switch gameInfo.type {
        case .ginRummy:
            self.activeGameEngine = GinRummyManager.shared
        case .crazy8s:
            self.activeGameEngine = Crazy8sManager.shared
        case .golf:
            self.activeGameEngine = GolfManager.shared
        case .cribbage:
            self.activeGameEngine = CribbageManager.shared
        case .spades:
            self.activeGameEngine = SpadesManager.shared
        case .hearts:
            self.activeGameEngine = HeartsManager.shared
        case .euchre:
            self.activeGameEngine = EuchreManager.shared
        case .idiot:
            self.activeGameEngine = IdiotManager.shared
        case .scopa:
            self.activeGameEngine = ScopaManager.shared
        case .whot:
            self.activeGameEngine = WhotManager.shared
        case .yaniv:
            self.activeGameEngine = YanivManager.shared
        case .unknown:
            print("Received unsupported or unknown game type")
            return
        }

        setupEngineListener()

        let senderID = message.senderParticipantIdentifier
        let isFromMe = !conversation.remoteParticipantIdentifiers.contains(senderID)
        activeGameEngine?.loadState(
            from: gameInfo.data,
            isPlayersTurn: !isFromMe,
            localParticipantID: conversation.localParticipantIdentifier,
            is1v1: gameInfo.is1v1,
            conversationID: conversation.localParticipantIdentifier.uuidString,
            isExplicitChange: isExplicitChange)
    }
    
    private func setupEngineListener() {
        self.activeGameEngine?.onTurnCompleted = { [weak self] stateData, gameType in
            self?.sendGameMove(gameType: gameType, stateData: stateData)
        }
        if let groupEngine = activeGameEngine as? any GroupChatCapable {
            groupEngine.onJoinCompleted = { [weak self] stateData, gameType in
                guard let self = self,
                      let conversation = self.activeConversation,
                      let selectedMessage = conversation.selectedMessage,
                      let session = selectedMessage.session else { return }
                self.sendJoinMessage(session: session, conversation: conversation, gameType: gameType, is1v1: groupEngine.is1v1, stateData: stateData)
            }
        }
    }
}


/// The screen the extension is showing on, as its window's scene has it — never `UIScreen.main`,
/// which on a device with two screens (an iPhone Duo) can be the other one. For how far the menu's
/// submenus slide. The felt is the page's own colour (`PageFelt`), whatever size that is.
@Observable
final class HostScreen {
    static let shared = HostScreen()
    /// Zero until the extension's view is first in a window.
    var size: CGSize = .zero

    /// `size`, or until it's known, a big phone's — more than enough to cover.
    var sizeOrPhone: CGSize { size == .zero ? CGSize(width: 440, height: 956) : size }
}

/// The sizes Messages settled its sheets at, kept between launches in the extension's own defaults,
/// so the first compact/expanded change after a launch is fitted for where it's really heading
/// rather than for a guess (`MessagesViewController.heading(to:)`). Keyed by style, window and
/// width — a phone, a Duo shut or open, an iPad's card each settle at their own — and only ever
/// written once a change has settled, so it's always the latest size Messages really gave.
@MainActor
private enum SettledSheets {
    private static let key = "fit.settledSheets"
    private static var heights = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]

    private static func id(_ style: MSMessagesAppPresentationStyle, window: CGSize, width: CGFloat) -> String {
        "\(style.rawValue) \(window.width)x\(window.height) \(width)"
    }

    static func height(_ style: MSMessagesAppPresentationStyle, window: CGSize, width: CGFloat) -> CGFloat? {
        heights[id(style, window: window, width: width)].map { CGFloat($0) }
    }

    static func keep(_ space: CGSize, _ style: MSMessagesAppPresentationStyle, window: CGSize) {
        let id = id(style, window: window, width: space.width)
        guard heights[id] != Double(space.height) else { return }
        heights[id] = Double(space.height)
        UserDefaults.standard.set(heights, forKey: key)
    }
}

enum GameType: String, Codable {
    case ginRummy
    case crazy8s
    case golf
    case cribbage //the raw value is sent in every message URL: never rename it
    case spades //likewise
    case hearts
    case euchre
    case idiot
    case scopa
    case whot
    case yaniv
    case unknown
}

// MARK: - Game State Protocols
protocol BasicGameState: Codable {
    var sessionID: UUID { get }
    var deck: [Card] { get }
    var discardPile: [Card] { get }
    var turnNumber: Int { get }
}

protocol V2GameState: BasicGameState {
    var seats: [UUID] { get }
    var hands: [[Card]] { get }
    var currentSeatIndex: Int { get }
}

// MARK: - Game Engine Protocols
protocol GameEngine: AnyObject {
    var onTurnCompleted: ((Data, GameType) -> Void)? { get set }
    var playerHand: [Card] { get }  // Used to check if a game is loaded
    var isGameOver: Bool { get }    // Used for setting iMessage captions
    var playerHasWon: Bool { get }  // Used for setting iMessage captions
    var discardPile: [Card] { get } // Used for setting iMessage summary text
    var is1v1: Bool { get }
    var extensionWidth: CGFloat { get set }

    func createNewGameState(seats: [UUID]) -> Data?
    func loadState(from data: Data, isPlayersTurn: Bool, localParticipantID: UUID, is1v1: Bool, conversationID: String, isExplicitChange: Bool)
    func saveMidTurnState(conversationID: String)
    func clearMidTurnState(conversationID: String)
}

protocol GroupChatCapable: GameEngine {
    static var unclaimedSeat: UUID { get }
    var isJoiningPhase: Bool { get }
    var onJoinCompleted: ((Data, GameType) -> Void)? { get set }
    var joinWasOverwritten: Bool { get }
    
    func joinGame(shouldBroadcast: Bool)
}
