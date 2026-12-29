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
    /// The Messages session of each game loaded since launch, by the game's own session id, so a move always goes
    /// out in its own game's session whatever message happens to be selected (or none).
    private var messageSessions: [UUID: MSSession] = [:]
    /// Who is in the conversation this controller last served, to notice being handed a different one.
    private var conversationKey: String?
    /// Moves of games with no "send again" that were dropped before reaching Messages, by the game's session id.
    /// The next message loaded for that game is loaded afresh, which gives the player the turn back.
    private var droppedMoves: Set<UUID> = []
    
    // MARK: – View Life-Cycle
    override func viewDidLoad() {
        super.viewDidLoad()
        PageFelt.lay(on: view) //the page is the felt, and every screen is laid on it clear
        // Before any view goes up, so nothing can start audio under the default category and stop the player's own music.
        AudioEngine.claimAmbientSession()
        setupFeedbackSystems()
        updateAccessibilityModal(for: presentationStyle)
        NotificationCenter.default.addObserver(self, selector: #selector(sceneWillDeactivate(_:)), name: UIScene.willDeactivateNotification, object: nil)
        if #available(iOS 27.1, *) { //opening or shutting an iPhone Duo changes these a moment after the space
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) { (self: Self, _) in self.view.setNeedsLayout() }
        }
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
        if presentationStyle != .transcript { noteConversation(conversation) }
        // A theme bought in the sister app on this device lands in the shared App Group silently —
        // there's no notification for it, so re-read on every activation. Must be above the guard.
        StoreManager.shared.refreshSisterEntitlements()
        if presentationStyle != .transcript { WinTracker.shared.sync() } // wins from the player's other devices
        #if DEBUG && targetEnvironment(simulator)
        if presentationStyle != .transcript { TableSim.shared.attach(self) } // a whole chat on one simulator: see TableSim.swift
        #endif
        Task { await StoreManager.shared.loadProductsIfMissing() }
        guard let message = conversation.selectedMessage, // Do we have a message? Can we decode it?
            let gameInfo = extractGameInfo(from: message) else { //No message to decode, the user is opening the main menu
            if presentationStyle != .transcript && children.isEmpty {
                presentMenuView(for: presentationStyle, conversation: conversation)
            } else if let menuViewModel = menuViewModel {
                // The menu may have been presented during viewWillAppear before the conversation
                // was available, baking in a stale is1v1. Correct it now that we have the conversation.
                menuViewModel.is1v1 = isOneOnOneChat(conversation: conversation)
                menuViewModel.chatSize = normalizedSeats(for: conversation).count
            }
            return
        }

        let isFromMe = !conversation.remoteParticipantIdentifiers.contains(message.senderParticipantIdentifier)

        if presentationStyle == .transcript {
            if gameInfo.type == .unknown {
                presentUpdateNoticeBubble(for: message)
            } else {
                presentTranscriptView(for: gameInfo.type, stateData: gameInfo.data, isFromMe: isFromMe, localParticipantID: conversation.localParticipantIdentifier)
            }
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

    /// Nothing this controller remembers about one conversation is true of another. If Messages hands it a different
    /// one, the sessions it kept are dropped (a move must never be posted into the wrong chat), and a game left on
    /// screen from the old conversation gives way to the menu unless the new one has a message selected to load.
    private func noteConversation(_ conversation: MSConversation) {
        let key = ([conversation.localParticipantIdentifier.uuidString]
                   + conversation.remoteParticipantIdentifiers.map(\.uuidString).sorted()).joined(separator: ",")
        defer { conversationKey = key }
        guard let last = conversationKey, last != key else { return }
        messageSessions.removeAll()
        droppedMoves.removeAll()
        guard conversation.selectedMessage == nil else { return }
        activeGameEngine = nil
        if isShowingGameView { presentMenuView(for: presentationStyle, conversation: conversation) }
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

        if presentationStyle == .expanded, let conversation = activeConversation, let message = conversation.selectedMessage,
           presentUpdateNotice(for: message, conversation: conversation) { return }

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
            // Expanding again loads the game afresh, so what the player had picked is saved first, as it is on the way out
            // of Messages. (Only for the games built on TableSession so far: S4 in docs/audit/released-games.md.)
            if isShowingGameView, activeGameEngine is SessionHolding, let conversation = activeConversation {
                activeGameEngine?.saveMidTurnState(conversationID: conversation.localParticipantIdentifier.uuidString)
            }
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
        let transcriptViewController = UIHostingController(rootView: rootView.bubbleShade())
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
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    GinTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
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
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
                    }
                } else { // 1v1 mid-game transcript view
                    GinTranscriptLegacy(
                        gameState: decodedState,
                        isFromMe: isFromMe,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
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
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    Crazy8sTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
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
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
                    }
                } else { // 1v1 mid-game transcript view
                    Crazy8sTranscriptLegacy(
                        gameState: legacyState,
                        isFromMe: isFromMe,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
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
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
                    }
                } else { // The user has joined! Display groupchat transcript view
                    GolfTranscriptV2(
                        gameState: v2State,
                        localParticipantID: localParticipantID,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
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
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
                    }
                } else { // 1v1 mid-game transcript view
                    GolfTranscriptLegacy(
                        gameState: decodedState,
                        isFromMe: isFromMe,
                        onHeightChange: { [weak self] height in
                            self?.transcriptHeight = height
                        }
                    )
                    .onTapGesture { [weak self] in
                        self?.requestPresentationStyle(.expanded)
                    }
                }
            } else {
                Text("Error loading match data.")  // Fallback UI in case the data is corrupted or decoding fails (should never trigger)
                    .padding()
            }

        case .cribbage: //the bubble decides for itself what to show: Games/Cribbage/TranscriptViews/CribbageTranscript.swift
            CribbageTranscript(
                stateData: stateData,
                isFromMe: isFromMe,
                localParticipantID: localParticipantID,
                onHeightChange: { [weak self] height in
                    self?.transcriptHeight = height
                }
            )
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }
        case .hearts: //the bubble decides for itself what to show: Games/Hearts/TranscriptViews/HeartsTranscript.swift
            HeartsTranscript(
                stateData: stateData,
                isFromMe: isFromMe,
                localParticipantID: localParticipantID,
                onHeightChange: { [weak self] height in
                    self?.transcriptHeight = height
                }
            )
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }
        case .idiot: //the bubble decides for itself what to show: Games/Idiot/TranscriptViews/IdiotTranscript.swift
            IdiotTranscript(
                stateData: stateData,
                isFromMe: isFromMe,
                localParticipantID: localParticipantID,
                onHeightChange: { [weak self] height in
                    self?.transcriptHeight = height
                }
            )
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }
        case .scopa: //the bubble decides for itself what to show: Games/Scopa/TranscriptViews/ScopaTranscript.swift
            ScopaTranscript(
                stateData: stateData,
                isFromMe: isFromMe,
                localParticipantID: localParticipantID,
                onHeightChange: { [weak self] height in
                    self?.transcriptHeight = height
                }
            )
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }
        case .euchre: //the bubble decides for itself what to show: Games/Euchre/TranscriptViews/EuchreTranscript.swift
            EuchreTranscript(
                stateData: stateData,
                isFromMe: isFromMe,
                localParticipantID: localParticipantID,
                onHeightChange: { [weak self] height in
                    self?.transcriptHeight = height
                }
            )
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }
        case .spades: //the bubble decides for itself what to show: Games/Spades/TranscriptViews/SpadesTranscript.swift
            SpadesTranscript(
                stateData: stateData,
                isFromMe: isFromMe,
                localParticipantID: localParticipantID,
                onHeightChange: { [weak self] height in
                    self?.transcriptHeight = height
                }
            )
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }
        case .whot: //the bubble decides for itself what to show: Games/Whot/TranscriptViews/WhotTranscript.swift
            WhotTranscript(
                stateData: stateData,
                isFromMe: isFromMe,
                localParticipantID: localParticipantID,
                onHeightChange: { [weak self] height in
                    self?.transcriptHeight = height
                }
            )
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }
        case .yaniv: //the bubble decides for itself what to show: Games/Yaniv/TranscriptViews/YanivTranscript.swift
            YanivTranscript(
                stateData: stateData,
                isFromMe: isFromMe,
                localParticipantID: localParticipantID,
                onHeightChange: { [weak self] height in
                    self?.transcriptHeight = height
                }
            )
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }
        case .unknown: //its bubble needs the message itself: presentUpdateNoticeBubble
            UpdateNoticeView(gameName: nil, gameCard: nil)
        }
    }

    // MARK: - Games This Version Doesn't Have
    private func presentUpdateNoticeBubble(for message: MSMessage) {
        let game = rebuiltGame(in: message)
        presentView(UIHostingController(rootView: UpdateNoticeView(gameName: game?.displayTitle, gameCard: game?.logoImage, onHeightChange: { [weak self] height in
                self?.transcriptHeight = height
            })
            .bubbleShade()
            .onTapGesture { [weak self] in
                self?.requestPresentationStyle(.expanded)
            }))
    }

    /// The bubble of a game this version doesn't have was tapped: say so on the whole screen. Without this the last game
    /// played would open in its place, or the menu. False if the message is one this version can play.
    private func presentUpdateNotice(for message: MSMessage, conversation: MSConversation) -> Bool {
        guard let gameInfo = extractGameInfo(from: message), gameInfo.type == .unknown else { return false }
        activeGameEngine?.saveMidTurnState(conversationID: conversation.localParticipantIdentifier.uuidString) //nothing else will: it's let go of here
        activeGameEngine = nil
        SoundManager.instance.stopBackgroundMusic(owner: self)
        let game = rebuiltGame(in: message)
        presentView(screen(UpdateNoticeView(gameName: game?.displayTitle, gameCard: game?.logoImage, isFullScreen: true)))
        return true
    }

    /// Where a Crazy 8s payload says which rules it's played by: 4.1's shared format keeps it in `table`, as Idiot's is,
    /// the older ones at the top. This version's notice can't be changed once it's out, so 4.1 has to keep to these.
    private struct VariantProbe: Decodable {
        struct Table: Decodable { let variant: Crazy8sVariant? }
        let table: Table?
        let variant: Crazy8sVariant?
    }

    /// The game a message is for as the menu has it, name and card, if it's one of those rebuilt in 4.1.
    private func rebuiltGame(in message: MSMessage) -> MenuGame? {
        guard let url = message.url,
              let wireName = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "gameType" })?.value,
              let game = GameType.rebuiltGame(named: wireName) else { return nil }
        switch game {
        case .ginRummy: return MenuGame(type: .ginRummy, title: "Gin Rummy")
        case .golf: return MenuGame(type: .golf, title: "Golf")
        case .crazy8s: //by the name of the rules it's played by, if the payload says which
            let probe = extractGameInfo(from: message).flatMap { try? JSONDecoder().decode(VariantProbe.self, from: $0.data) }
            return MenuGame(type: .crazy8s, title: "Crazy 8s", crazy8sVariant: probe?.table?.variant ?? probe?.variant ?? .crazy8s)
        default: return nil
        }
    }
    
    private func presentMenuView(for presentationStyle: MSMessagesAppPresentationStyle, conversation: MSConversation? = nil) {
        // During willBecomeActive(with:) the conversation is only available as the passed-in
        // parameter — self.activeConversation is still nil — so callers forward it explicitly.
        let resolvedConversation = conversation ?? activeConversation
        let viewModel = MenuViewModel(presentationStyle: presentationStyle, is1v1: isOneOnOneChat(conversation: resolvedConversation),
                                      chatSize: resolvedConversation.map { normalizedSeats(for: $0).count } ?? 2)
        self.menuViewModel = viewModel

        let menuView = MainMenuView(viewModel: viewModel) { [weak self] gameType, selectedSize in
            guard let self = self, let conversation = self.activeConversation else { return }
            self.createGame(conversation: conversation, gameType: gameType, handSize: selectedSize)
        }

        presentView(screen(menuView))
        SoundManager.instance.stopBackgroundMusic(owner: self)
    }

    /// The menu and the update notice are the only non-game things this controller ever presents outside
    /// a transcript, so "showing something that isn't one of them" is the game.
    private var isShowingGameView: Bool {
        !children.isEmpty && !(children.first is UIHostingController<MainMenuView>) && !(children.first is UIHostingController<UpdateNoticeView>)
    }
    
    private func presentGameView() {
        guard let engine = activeGameEngine else { return }
        let gameViewController: UIViewController
        
        if let ginManager = engine as? GinRummyManager {
            if self.children.first is UIHostingController<GinRootView> { return }
            gameViewController = screen(GinRootView(game: ginManager))
            
        } else if let crazy8sManager = engine as? Crazy8sManager {
            if self.children.first is UIHostingController<Crazy8sRootView> { return }
            gameViewController = screen(Crazy8sRootView(game: crazy8sManager))
            
        } else if let golfManager = engine as? GolfManager {
            if self.children.first is UIHostingController<GolfRootView> { return }
            gameViewController = screen(GolfRootView(game: golfManager))

        } else if let cribbageManager = engine as? CribbageManager {
            if self.children.first is UIHostingController<CribbageRootView> { return }
            gameViewController = screen(CribbageRootView(game: cribbageManager))

        } else if let spadesManager = engine as? SpadesManager {
            if self.children.first is UIHostingController<SpadesRootView> { return }
            gameViewController = screen(SpadesRootView(game: spadesManager))

        } else if let heartsManager = engine as? HeartsManager {
            if self.children.first is UIHostingController<HeartsRootView> { return }
            gameViewController = screen(HeartsRootView(game: heartsManager))

        } else if let euchreManager = engine as? EuchreManager {
            if self.children.first is UIHostingController<EuchreRootView> { return }
            gameViewController = screen(EuchreRootView(game: euchreManager))

        } else if let idiotManager = engine as? IdiotManager {
            if self.children.first is UIHostingController<IdiotRootView> { return }
            gameViewController = screen(IdiotRootView(game: idiotManager))

        } else if let scopaManager = engine as? ScopaManager {
            if self.children.first is UIHostingController<ScopaRootView> { return }
            gameViewController = screen(ScopaRootView(game: scopaManager))

        } else if let whotManager = engine as? WhotManager {
            if self.children.first is UIHostingController<WhotRootView> { return }
            gameViewController = screen(WhotRootView(game: whotManager))

        } else if let yanivManager = engine as? YanivManager {
            if self.children.first is UIHostingController<YanivRootView> { return }
            gameViewController = screen(YanivRootView(game: yanivManager))

        } else {
            return
        }
        
        presentView(gameViewController)
        engine.extensionWidth = hostedWidth //once the table is up: it's fitted to its own height, not the menu's
        SoundManager.instance.startBackgroundMusic(owner: self)
    }
    
    /// A screen of the extension's, in the controller that hosts it. Nothing in it is typed into, so it makes no
    /// room for a keyboard. Left to, it made some for the chat's: opened over one, the menu is laid out in the
    /// whole window at first, keyboard and all, and about every other time it never heard that the keyboard had
    /// gone, and stayed pushed up out of the drawer, its title and buttons over the top edge.
    private func screen<Screen: View>(_ rootView: Screen) -> UIHostingController<Screen> {
        let controller = UIHostingController(rootView: rootView)
        controller.safeAreaRegions = .container
        return controller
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
    /// The space a table needs on a shut iPhone Duo's side, the one phone on its side with room for one (`TableShape`).
    /// Gin, Crazy 8s and Golf draw their cards at one size and stack three rows of them; the other tables adapt.
    private static let sidewaysTableDesignSize = CGSize(width: 375, height: 540)
    private static let sidewaysStackedTableDesignSize = CGSize(width: 375, height: 620)
    /// The space a table needs on an open Duo, the one that's drawn larger than on a phone to fill it, and on one half
    /// folded, where each half has to hold its part of the table.
    private static let openTableDesignSize = CGSize(width: 520, height: 790)
    private static let openStackedTableDesignSize = CGSize(width: 520, height: 640) // Gin's and Crazy 8s'
    private static let openGolfDesignSize = CGSize(width: 600, height: 650) // its cards already fill the width
    private static let foldedTableDesignSize = CGSize(width: 600, height: 800)
    private static let foldedStackedTableDesignSize = CGSize(width: 520, height: 750) // Gin's and Crazy 8s'
    private static let largestTableScale: CGFloat = 1.3
    /// The space a table needs on a shut Duo held upright. Gin and Crazy 8s need less than Golf, and larger groups more.
    private static func narrowTableDesignSize(for game: Any?) -> CGSize {
        if let golf = game as? GolfManager, golf.seats.count > 2 { return CGSize(width: 375, height: 820) }
        guard let seats = (game as? GinRummyManager)?.seats ?? (game as? Crazy8sManager)?.seats else { return tableDesignSize }
        return CGSize(width: 375, height: seats.count > 3 ? 660 : 620)
    }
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
    /// How an iPhone Duo stood when the scale was last worked out.
    private var fittedDuo = DuoStance()
    private struct DuoStance: Equatable { var isShut = false, isHalfFolded = false }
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
        return fittingSpace.map(fit) ?? appliedFitScale
    }

    /// The space the screen is fitted to; nil while the last fit is held.
    private var fittingSpace: CGSize? {
        if isTransitioning { return drawerSpace ?? heading(to: presentationStyle) }
        if isSettling { return drawerSpace ?? settledSpace(presentationStyle) ?? view.bounds.size }
        return refitsFromSpace ? view.bounds.size : nil
    }

    /// The space Messages' drawer ends up with, from the first frame it's a drawer; nil for anything else.
    ///
    /// Its height isn't one to keep and go by: it's the keyboard's, so 328 points opened over one on an iPhone 17,
    /// 301 over one with no suggestions bar and 335 over none, and the menu fits the first two smaller. Fitted
    /// to the wrong one, or to the whole window that stands in for the drawer at a launch, the menu was drawn too
    /// large and shrank a quarter of a second after it had come up.
    private var drawerSpace: CGSize? {
        guard presentationStyle == .compact, let window = view.window else { return nil }
        var space = view.bounds.size
        // Not the sheet on its way down from expanded, which is compact before it has moved.
        guard space.height > 0, space.height < 0.6 * window.bounds.height else { return nil }
        if isDrawerArriving { space.height += homeIndicatorHeight }
        return space
    }

    /// Whether the drawer is still coming in. It does so short of its height by the home indicator's, in a window
    /// that has no safe area yet, and gets the two together.
    private var isDrawerArriving: Bool {
        guard presentationStyle == .compact, homeIndicatorHeight > 0, let window = view.window else { return false }
        return window.safeAreaInsets == .zero && view.bounds.height < 0.6 * window.bounds.height
    }

    /// What an iPhone keeps at the foot of the screen for the home indicator, for while the window doesn't say. Those
    /// with a home button, the only ones with a 16:9 screen, keep nothing. (On its side none has a drawer.)
    private var homeIndicatorHeight: CGFloat {
        guard let window = view.window?.bounds.size, window.width > 0 else { return 0 }
        return abs(window.height / window.width - 16 / 9) < 0.01 ? 0 : 34
    }

    /// Whether this is a launch's first moments, with the whole window standing in for the drawer. The menu keeps out
    /// of sight for them: Messages has them on screen for a frame or two, the menu laid out down the whole of it.
    private var isBeforeDrawer: Bool {
        guard !hasDrawer, presentationStyle == .compact, let window = view.window else { return false }
        return view.bounds.size == window.bounds.size
    }
    /// Set for good once the window has a safe area, which it gets with the drawer, or if that takes too long.
    private var hasDrawer = false
    private var isWaitingForDrawer = false

    private func waitForDrawer() {
        if let window = view.window, window.safeAreaInsets != .zero { hasDrawer = true }
        guard isBeforeDrawer, !isWaitingForDrawer else { return }
        isWaitingForDrawer = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.hasDrawer = true
            self?.view.setNeedsLayout()
        }
    }

    /// The design scaled down, if need be, to fit `space`, for the current presentation style.
    private func fit(_ space: CGSize) -> CGFloat {
        guard space.width > 0, space.height > 0 else { return 1 }
        guard presentationStyle != .compact, isShowingGameView else {
            let design = presentationStyle == .compact ? Self.compactDesignSize : Self.menuDesignSize
            return min(1, space.width / design.width, space.height / design.height)
        }
        let isGolf = activeGameEngine is GolfManager
        var width = space.width, largest: CGFloat = 1
        let design: CGSize
        switch pose(in: space) {
        case .upright: design = Self.tableDesignSize
        case .narrow:
            width -= max(view.safeAreaInsets.left, view.safeAreaInsets.right) //the system keeps this side for bars
            design = Self.narrowTableDesignSize(for: activeGameEngine)
        case .sideways: design = activeGameEngine is SessionHolding ? Self.sidewaysTableDesignSize : Self.sidewaysStackedTableDesignSize
        case .open: (design, largest) = (isGolf ? Self.openGolfDesignSize : activeGameEngine is SessionHolding ? Self.openTableDesignSize : Self.openStackedTableDesignSize, Self.largestTableScale)
        case .folded: (design, largest) = (activeGameEngine is SessionHolding || isGolf ? Self.foldedTableDesignSize : Self.foldedStackedTableDesignSize, Self.largestTableScale)
        }
        return min(largest, width / design.width, space.height / design.height)
    }

    /// How the sheet stands (`TablePose`), for a table on it. The menu, whose drawer has a pose too, is only told of a shut Duo.
    private func pose(in space: CGSize) -> TablePose {
        guard presentationStyle != .compact || !isShowingGameView else { return .upright }
        if isShutDuo { return space.width > space.height ? .sideways : .narrow } //450 x 670, or 662 x 458 on its side
        guard isShowingGameView else { return .upright }
        if isHalfFolded { return .folded }
        // Open: 653 x 869, or 653 x 661 on its side. A large iPhone on its side is as wide but compact in height, and an
        // iPad's card is narrower.
        let isRegular = traitCollection.horizontalSizeClass == .regular && traitCollection.verticalSizeClass == .regular
        return isRegular && space.width > 0.7 * space.height ? .open : .upright
    }

    /// Whether this is an iPhone Duo's outer screen, the only one with an edge the system keeps for vertical bars.
    private var isShutDuo: Bool {
        guard #available(iOS 27.1, *) else { return false }
        return traitCollection.verticalBarEdge != .unspecified
    }

    /// Whether an iPhone Duo is half folded with the crease across the screen.
    private var isHalfFolded: Bool {
        guard #available(iOS 27.1, *) else { return false }
        return view.reservedRegions(kind: .division).contains { $0.frame.width > $0.frame.height }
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
        default:
            // An iPad's card, and an open Duo's, is a window of its own, filled to the top whatever its safe area.
            if view.bounds.size == window.bounds.size { return view.bounds.size }
            // A phone on its side has nothing at the top to stay clear of, and its sheet stops 20 points short of it.
            let top = max(window.safeAreaInsets.top, traitCollection.verticalSizeClass == .compact ? 20 : 0)
            return CGSize(width: view.bounds.width, height: window.bounds.height - top)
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
            guard !isTransitioning else { return }
            if !isDrawerArriving || space == settlingSpace { //a drawer still coming in is always waited for, once
                guard !needsRefit, let fittedWidth else { return }
                let leftWholeWindow = fittedWholeWindow && space != view.window?.bounds.size
                guard fittedWidth != space.width || leftWholeWindow else { return }
            }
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

    private var seenStatus: (place: (CGSize, CGFloat), height: CGFloat) = ((.zero, 0), 0)

    private func layoutFittedView() {
        guard fitsHostedViewToDesignSize, let hosted = children.first?.view,
              hosted.translatesAutoresizingMaskIntoConstraints else { return }
        let space = view.bounds
        waitForDrawer()
        if space.width > 0, space.height > 0 { settle(space.size) }
        let duo = DuoStance(isShut: isShutDuo, isHalfFolded: isHalfFolded)
        if duo != fittedDuo { //it can change in the same space
            fittedDuo = duo
            if isShowingGameView { needsRefit = true } //the menu's fit is the space's alone
        }
        let scale = fitScale
        if let space = fittingSpace ?? (isShowingGameView ? nil : view.bounds.size) {
            let pose = pose(in: space)
            if hosted.traitCollection[TablePoseTrait.self] != pose { hosted.traitOverrides[TablePoseTrait.self] = pose }
            // What's drawn larger is drawn finer, too, or it would be blurry. A whole number: with any other, SwiftUI's
            // rounding makes a view a hair narrower than what is in it, and a `ViewThatFits` takes its shorter form.
            let pixels = (traitCollection.displayScale * max(1, scale)).rounded(.up)
            if hosted.traitCollection.displayScale != pixels { hosted.traitOverrides.displayScale = pixels }
        }
        if refitsFromSpace, space.width > 0, space.height > 0 {
            fittedWidth = space.width
            fittedWholeWindow = space.size == view.window?.bounds.size
            needsRefit = false
            // Not the whole window: that's a launch's stand-in for the sheet, never a sheet, and where a sheet does
            // fill it the guess is the window anyway.
            if let window = view.window, space.size != window.bounds.size {
                settledSpaces[presentationStyle] = (space.size, window.bounds.size)
                if keepsNextSettle { SettledSheets.keep(space.size, presentationStyle, window: window.bounds.size) }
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
        let alpha: CGFloat = isBeforeDrawer ? 0 : 1
        if hosted.alpha != alpha { hosted.alpha = alpha }
        // The system gives a scaled view its insets unscaled. The side it keeps for bars matters: a table's buttons are there.
        let hasSideButtons = isShutDuo && isShowingGameView
        let shrunk = hasSideButtons ? 1 / scale - 1 : 0
        let insets = UIEdgeInsets(top: 0, left: view.safeAreaInsets.left * shrunk, bottom: 0, right: view.safeAreaInsets.right * shrunk)
        if children[0].additionalSafeAreaInsets != insets { children[0].additionalSafeAreaInsets = insets }
        let status = hasSideButtons ? statusHeight / scale : 0
        if hosted.traitCollection[StatusHeightTrait.self] != status { hosted.traitOverrides[StatusHeightTrait.self] = status }
    }

    /// How far down the sheet, all the way up, the camera and the time come at a shut iPhone Duo's side. Held on its
    /// side one way up, it has them at the bottom.
    private var statusHeight: CGFloat {
        guard #available(iOS 27.1, *), let window = view.window else { return 0 }
        let height = window.reservedRegions(kind: .occlusion).map(\.frame).filter { $0.minY < window.bounds.height / 3 }.map(\.maxY).max() ?? 0
        let place = (window.bounds.size, view.safeAreaInsets.left)
        // The most there has been: the time goes for a moment while the phone is turned or folded.
        if height > seenStatus.height || place != seenStatus.place { seenStatus = (place, height) }
        let sheet = settledSpace(.expanded) ?? view.bounds.size //not what it is while it's dragged
        return max(0, seenStatus.height - (window.bounds.height - sheet.height))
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
        let templateLayout = MSMessageTemplateLayout() //what a device without the app shows (a Mac, a phone that hasn't installed it)
        
        switch gameType {
        case .ginRummy:
            GinRummyManager.shared.handSize = handSize
            self.activeGameEngine = GinRummyManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Gin!", comment: "Gin invite caption/summary") //need to use NSLocalizedString here because it is not in a SwiftUI view and therefore automatically included in the localizable catalog. this adds it manually
        case .crazy8s:
            //Pick the rule variant from the creator's region (German → Mau Mau). The chosen
            //variant is baked into the game state below, so every recipient plays by it regardless of their own region.
            Crazy8sManager.shared.variant = Crazy8sVariant.forCurrentRegion()
            self.activeGameEngine = Crazy8sManager.shared
            templateLayout.caption = String(localized: "Let's Play \(Crazy8sManager.shared.variant.displayName)!", comment: "Crazy 8s invite caption/summary, %@ is the game/variant name")
        case .golf:
            self.activeGameEngine = GolfManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Golf!", comment: "Golf invite caption/summary")
        case .cribbage:
            self.activeGameEngine = CribbageManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Cribbage!", comment: "Cribbage invite caption/summary")
        case .spades: //four seats: only offered where the chat has four people (MainMenuView)
            self.activeGameEngine = SpadesManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Spades!", comment: "Spades invite caption/summary")
        case .hearts: //likewise
            self.activeGameEngine = HeartsManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Hearts!", comment: "Hearts invite caption/summary")
        case .euchre: //likewise
            self.activeGameEngine = EuchreManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Euchre!", comment: "Euchre invite caption/summary")
        case .idiot: //two people play head to head, a group fills 3-5 seats. The creator's region picks the rules (Vändtia in Sweden), as createNewGameState does
            self.activeGameEngine = IdiotManager.shared
            templateLayout.caption = IdiotVariant.forCurrentRegion().inviteCaption
        case .scopa: //two people play head to head, a group fills its seats
            self.activeGameEngine = ScopaManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Scopa!", comment: "Scopa invite caption/summary")
        case .whot: //two people play head to head, a group fills its seats
            self.activeGameEngine = WhotManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Whot!", comment: "Whot invite caption/summary")
        case .yaniv: //two people play head to head, a group fills its seats
            self.activeGameEngine = YanivManager.shared
            templateLayout.caption = NSLocalizedString("Let's Play Yaniv!", comment: "Yaniv invite caption/summary")
        case .unknown:
            fatalError("Cannot create a game with an unknown type")
        }
        
        message.layout = templateLayout
        message.summaryText = templateLayout.caption
        
        if let engine = activeGameEngine { setupListeners(for: engine) }

        // Build a stable seat list from unique participants. In self-text chats,
        // there may be only one unique identifier, but we still want a 2-seat game.
        let seats = normalizedSeats(for: conversation)
        guard let stateData = activeGameEngine?.createNewGameState(seats: seats) else {
            print("Error: Could not generate starting game state for \(gameType)")
            return
        }
        templateLayout.image = BubblePicture.draw(gameType, stateData: stateData)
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

        #if DEBUG && targetEnvironment(simulator)
        if TableSim.shared.isActive { //the invite goes to the simulated chat instead of the compose field
            self.activeGameEngine = nil
            TableSim.shared.post(kind: "invite", url: message.url, caption: templateLayout.caption, summary: message.summaryText)
            return
        }
        #endif
        
        requestPresentationStyle(.compact)
        
        conversation.insert(message) { error in //could change to send later(?)!
            if let error = error {
                print("Error inserting message: \(error.localizedDescription)")
            }
        }
        
        self.activeGameEngine = nil //set it back to nil to fix view transition bug. If we don't, willTransition thinks theres an active game when it hasn't been sent yet. activeGameEngine gets reactivated in didReceive/didSelect anyway
    }
    
    func sendGameMove(gameType: GameType, stateData: Data) {
        // The game being sent, which is not always the one that loaded last: a message for another game in the same
        // conversation may have arrived since, and its flags and captions are not this move's.
        let engine = engine(for: gameType) ?? activeGameEngine

        // Further package the game state
        let stateDataJSONString = stateData.base64EncodedString()
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "is1v1", value: String(engine?.is1v1 ?? true)),
            URLQueryItem(name: "gameType", value: gameType.rawValue),
            URLQueryItem(name: "gameState", value: stateDataJSONString)]
        
        // Create the message & attach data
        guard let conversation = activeConversation else { //the extension resigned before a deferred send fired
            print("Error: no conversation to send the move to")
            moveWasDropped(stateData, engine: engine)
            return
        }
        // The game's own session, so this move replaces its bubble (and no other game's).
        #if DEBUG && targetEnvironment(simulator)
        let isSimulated = TableSim.shared.isActive //TableSim's chat has no selected message to take the session from
        let ownSession = isSimulated ? MSSession() : messageSession(for: stateData, in: conversation)
        #else
        let ownSession = messageSession(for: stateData, in: conversation)
        #endif
        guard let session = ownSession else {
            print("Error: no session to send the move in")
            moveWasDropped(stateData, engine: engine)
            return
        }
        let message = MSMessage(session: session)
        if let gameSession = Self.payloadSessionID(stateData) { PlayTracker.recordMove(in: gameType, sessionID: gameSession) }
        //print("message:", message)
        message.url = components.url
        
        // Set basic template appearance
        let templateLayout = MSMessageTemplateLayout() //this will be overridden later with transcript view, this is just for non-live-layout platforms
        templateLayout.image = BubblePicture.draw(gameType, stateData: stateData) //the table as anyone may see it: hands from the back only
        
        if engine?.isGameOver == true {
            
            switch gameType {
            case .ginRummy:
                if let ginManager = engine as? GinRummyManager,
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
                let name = Crazy8sManager.shared.variant.displayName
                if engine?.playerHasWon == true {
                    templateLayout.caption = String(localized: "I won in \(name)!", comment: "Crazy 8s template win caption/summary, %@ is the game/variant name")
                } else if engine?.is1v1 == true { //the sender's turn made the other player play their last card
                    templateLayout.caption = String(localized: "You won in \(name)!", comment: "Crazy 8s template win caption/summary when the sender's turn made the other player play their last card, %@ is the game/variant name")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .golf:
                if engine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Golf!", comment: "Golf template win caption/summary")
                } else if engine?.is1v1 == true {
                    templateLayout.caption = NSLocalizedString("You won in Golf!", comment: "Golf template win caption/summary")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .cribbage:
                if engine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Cribbage!", comment: "Cribbage template win caption/summary")
                } else if engine?.is1v1 == true {
                    templateLayout.caption = NSLocalizedString("You won in Cribbage!", comment: "Cribbage template win caption/summary")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .spades:
                if engine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Spades!", comment: "Spades template win caption/summary")
                } else if engine?.is1v1 == true {
                    templateLayout.caption = NSLocalizedString("You won in Spades!", comment: "Spades template win caption/summary")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .hearts:
                if engine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Hearts!", comment: "Hearts template win caption/summary")
                } else if engine?.is1v1 == true {
                    templateLayout.caption = NSLocalizedString("You won in Hearts!", comment: "Hearts template win caption/summary")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .euchre:
                if engine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Euchre!", comment: "Euchre template win caption/summary")
                } else if engine?.is1v1 == true {
                    templateLayout.caption = NSLocalizedString("You won in Euchre!", comment: "Euchre template win caption/summary")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .idiot: //the seat that goes out second to last ends the game, so the sender is never the Idiot
                templateLayout.caption = IdiotManager.shared.variant.gameOverCaption(senderWon: engine?.playerHasWon == true)
            case .scopa:
                if engine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Scopa!", comment: "Scopa template win caption/summary")
                } else if engine?.is1v1 == true {
                    templateLayout.caption = NSLocalizedString("You won in Scopa!", comment: "Scopa template win caption/summary")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .whot:
                if engine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Whot!", comment: "Whot template win caption/summary")
                } else if engine?.is1v1 == true {
                    templateLayout.caption = NSLocalizedString("You won in Whot!", comment: "Whot template win caption/summary")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .yaniv:
                if engine?.playerHasWon == true {
                    templateLayout.caption = NSLocalizedString("I won in Yaniv!", comment: "Yaniv template win caption/summary")
                } else if engine?.is1v1 == true {
                    templateLayout.caption = NSLocalizedString("You won in Yaniv!", comment: "Yaniv template win caption/summary")
                } else { //a group reads this, and most of it didn't win
                    templateLayout.caption = NSLocalizedString("Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
                }
            case .unknown:
                templateLayout.caption = NSLocalizedString("I won!", comment: "Default template win caption/summary")
            }
            
            if let caption = (engine as? MoveSummarizing)?.gameOverCaption {
                templateLayout.caption = caption //the game words its own ending
            }
            message.summaryText = templateLayout.caption //message summary always same as caption in win case
            
        } else { //its a normal non-winning game move
            
            switch gameType {
            case .ginRummy:
                templateLayout.caption = NSLocalizedString("Your turn in Gin!", comment: "Gin Rummy template message caption")
            case .crazy8s:
                templateLayout.caption = String(localized: "Your turn in \(Crazy8sManager.shared.variant.displayName)!", comment: "Crazy 8s template message caption, %@ is the game/variant name")
            case .golf:
                templateLayout.caption = NSLocalizedString("Your turn in Golf!", comment: "Golf template message caption")
            case .cribbage:
                templateLayout.caption = NSLocalizedString("Your turn in Cribbage!", comment: "Cribbage template message caption")
            case .spades:
                templateLayout.caption = NSLocalizedString("Your turn in Spades!", comment: "Spades template message caption")
            case .hearts:
                templateLayout.caption = NSLocalizedString("Your turn in Hearts!", comment: "Hearts template message caption")
            case .euchre:
                templateLayout.caption = NSLocalizedString("Your turn in Euchre!", comment: "Euchre template message caption")
            case .idiot:
                templateLayout.caption = IdiotManager.shared.variant.turnCaption
            case .scopa:
                templateLayout.caption = NSLocalizedString("Your turn in Scopa!", comment: "Scopa template message caption")
            case .whot:
                templateLayout.caption = NSLocalizedString("Your turn in Whot!", comment: "Whot template message caption")
            case .yaniv:
                templateLayout.caption = NSLocalizedString("Your turn in Yaniv!", comment: "Yaniv template message caption")
            case .unknown:
                templateLayout.caption = NSLocalizedString("Your turn!", comment: "Default template message caption (never gets shown)")
            }

            if let moveSummary = (engine as? MoveSummarizing)?.outgoingMoveSummary {
                message.summaryText = moveSummary //the game summarizes the turn itself
            } else if gameType == .crazy8s, (engine as? Crazy8sManager)?.userDidDiscard == false {
                message.summaryText = templateLayout.caption //a passed turn: the card on top is someone else's
            } else if let discardedCard = engine?.discardPile.last {
                message.summaryText = String(localized: "Discarded \(discardedCard.rank.localizedName) of \(discardedCard.suit.localizedName)")
            } else {
                message.summaryText = templateLayout.caption
            }
        }
        
        // Override templateLayout with transcript view
        let liveLayout = MSMessageLiveLayout(alternateLayout: templateLayout)
        message.layout = liveLayout
        
        #if DEBUG && targetEnvironment(simulator)
        if isSimulated {
            engine?.clearMidTurnState(conversationID: conversation.localParticipantIdentifier.uuidString) //as a send that went through does
            TableSim.shared.post(kind: "move", url: message.url, caption: templateLayout.caption, summary: message.summaryText)
            return
        }
        #endif

        // ...aaaand send!
        let participantID = conversation.localParticipantIdentifier.uuidString
        conversation.send(message) { error in
            DispatchQueue.main.async { //Messages calls back on a background queue
                if let error = error {
                    print(error.localizedDescription)
                    (engine as? MoveResending)?.moveWasNotSent(stateData) //nothing reached the conversation: the game offers to send it again
                } else {
                    //sent with no errors
                    engine?.clearMidTurnState(conversationID: participantID)
                    // With assistive tech on, the move may only be waiting in the input field for its Send button. There is no
                    // telling that apart from sent here (the check below is a guess from settings, and a player who has one
                    // of them on and taps the screen sends at once), so it counts as sent until Messages says the user
                    // deleted it: didCancelSending.
                    (engine as? MoveResending)?.moveWasSent(stateData)
                }
            }
        }

        if isStagedForManualSend {
            requestPresentationStyle(.compact)
        }
    }

    /// A move that got no further than this controller: there was no conversation or no session to send it in.
    private func moveWasDropped(_ stateData: Data, engine: GameEngine?) {
        if let resending = engine as? MoveResending {
            resending.moveWasNotSent(stateData) //the game says so, and offers to send it again
        } else if let gameSession = Self.payloadSessionID(stateData) {
            droppedMoves.insert(gameSession) //the game shows the move as made: the next load of it starts the turn over
        }
    }

    // Assistive tech users don't generate a "recent touch interaction" with their move, so conversation.send only stages the message in the input field instead of sending it. Collapsing to compact surfaces the input field with the Send button so the user knows to send manually. Voice Control has no public detection API, so we check related assistive tech as a proxy.
    private var isStagedForManualSend: Bool {
        UIAccessibility.isVoiceOverRunning
            || UIAccessibility.isSwitchControlRunning
            || UIAccessibility.isAssistiveTouchRunning
            || UIAccessibility.isSpeakScreenEnabled
            || UIAccessibility.isSpeakSelectionEnabled
    }

    override func didStartSending(_ message: MSMessage, conversation: MSConversation) { //the user tapped Send on a message waiting in the input field
        super.didStartSending(message, conversation: conversation)
        guard presentationStyle != .transcript, let gameInfo = extractGameInfo(from: message) else { return }
        (engine(for: gameInfo.type) as? MoveResending)?.moveWasSent(gameInfo.data)
    }

    override func didCancelSending(_ message: MSMessage, conversation: MSConversation) { //the user deleted a message waiting in the input field
        super.didCancelSending(message, conversation: conversation)
        guard presentationStyle != .transcript, let gameInfo = extractGameInfo(from: message),
              let game = engine(for: gameInfo.type) as? MoveResending else { return }
        // A move or a join: each of the two only answers to the payload it sent.
        game.moveWasNotSent(gameInfo.data)
        game.joinWasNotSent(gameInfo.data)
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
        templateLayout.image = BubblePicture.draw(gameType, stateData: stateData)
        switch gameType {
        case .ginRummy:
            templateLayout.caption = NSLocalizedString("Joined Gin!", comment: "Gin join caption/summary")
        case .crazy8s:
            templateLayout.caption = String(localized: "Joined \(Crazy8sManager.shared.variant.displayName)!", comment: "Crazy 8s join caption/summary, %@ is the game/variant name")
        case .golf:
            templateLayout.caption = NSLocalizedString("Joined Golf!", comment: "Golf join caption/summary")
        case .cribbage:
            templateLayout.caption = NSLocalizedString("Joined Cribbage!", comment: "Cribbage join caption/summary")
        case .spades:
            templateLayout.caption = NSLocalizedString("Joined Spades!", comment: "Spades join caption/summary")
        case .hearts:
            templateLayout.caption = NSLocalizedString("Joined Hearts!", comment: "Hearts join caption/summary")
        case .euchre:
            templateLayout.caption = NSLocalizedString("Joined Euchre!", comment: "Euchre join caption/summary")
        case .idiot:
            templateLayout.caption = IdiotManager.shared.variant.joinCaption
        case .scopa:
            templateLayout.caption = NSLocalizedString("Joined Scopa!", comment: "Scopa join caption/summary")
        case .whot:
            templateLayout.caption = NSLocalizedString("Joined Whot!", comment: "Whot join caption/summary")
        case .yaniv:
            templateLayout.caption = NSLocalizedString("Joined Yaniv!", comment: "Yaniv join caption/summary")
        default:
            templateLayout.caption = NSLocalizedString("Joined the game!", comment: "Default join caption/summary (Placeholder, should never show)")
        }
        message.summaryText = templateLayout.caption

        let liveLayout = MSMessageLiveLayout(alternateLayout: templateLayout)
        message.layout = liveLayout

        #if DEBUG && targetEnvironment(simulator)
        if TableSim.shared.isActive {
            TableSim.shared.post(kind: "join", url: message.url, caption: templateLayout.caption, summary: message.summaryText)
            return
        }
        #endif

        conversation.send(message) { [weak self] error in
            guard let error else { return }
            DispatchQueue.main.async { //Messages calls back on a background queue
                print(error.localizedDescription)
                (self?.engine(for: gameType) as? MoveResending)?.joinWasNotSent(stateData) //the seat is given back, and the Join button with it
            }
        }

        if isStagedForManualSend { //as for a move: the join waits in the input field for its Send button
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
        #if DEBUG && targetEnvironment(simulator)
        if let simulatedSeats = TableSim.shared.seatsOverride { return simulatedSeats }
        #endif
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
        var is1v1 = Bool(is1v1String ?? "true") ?? true
        // Versions up to 3.9 flag a join that is tried again (after two people joined at once) as 1v1, and Gin and
        // Golf then can't read it. Their group payloads have seats and their two-player ones never do, so the payload
        // settles it.
        if is1v1, gameType == .ginRummy || gameType == .golf,
           (try? JSONDecoder().decode(SeatsProbe.self, from: stateData))?.seats != nil {
            is1v1 = false
        }

        return (type: gameType, data: stateData, is1v1: is1v1)
    }

    private struct SeatsProbe: Decodable { let seats: [UUID]? }
    
    private func loadGameStateToMemory(from message: MSMessage, conversation: MSConversation, isExplicitChange: Bool = false) {
        guard let gameInfo = extractGameInfo(from: message) else { return }
        if let gameSession = Self.payloadSessionID(gameInfo.data), let session = message.session {
            messageSessions[gameSession] = session
        }
        let isFromMe = !conversation.remoteParticipantIdentifiers.contains(message.senderParticipantIdentifier)
        loadGameState(gameInfo, isFromMe: isFromMe, localParticipantID: conversation.localParticipantIdentifier, isExplicitChange: isExplicitChange)
    }

    private struct PayloadHeader: Decodable { let sessionID: UUID }

    /// The game's own session id, which every game's payload carries at its top level.
    private static func payloadSessionID(_ stateData: Data) -> UUID? {
        (try? JSONDecoder().decode(PayloadHeader.self, from: stateData))?.sessionID
    }

    /// The Messages session a payload belongs in. Normally that is the selected message's. If the selected message
    /// is some other game's (or nothing is selected: the game arrived while the menu was open), it is the session
    /// of the message this game was loaded from, so one game's move never replaces another game's bubble.
    private func messageSession(for stateData: Data, in conversation: MSConversation) -> MSSession? {
        let selected = conversation.selectedMessage
        guard let gameSession = Self.payloadSessionID(stateData) else { return selected?.session }
        let selectedGameSession = selected.flatMap { extractGameInfo(from: $0) }.flatMap { Self.payloadSessionID($0.data) }
        if selectedGameSession == gameSession, let session = selected?.session { return session }
        if let kept = messageSessions[gameSession] { return kept }
        // Never another game's session: the move would replace that game's bubble.
        return selectedGameSession == nil ? selected?.session : nil
    }

    private func loadGameState(_ gameInfo: (type: GameType, data: Data, is1v1: Bool), isFromMe: Bool, localParticipantID: UUID, isExplicitChange: Bool) {
        guard let engine = engine(for: gameInfo.type) else {
            print("Received unsupported or unknown game type")
            return
        }
        // A message for another game leaves the game on screen in charge: it is the one to save on the way out, and to size.
        if isExplicitChange || !isShowingGameView || activeGameEngine == nil || activeGameEngine === engine {
            self.activeGameEngine = engine
        }
        setupListeners(for: engine)

        var isExplicitChange = isExplicitChange
        let gameSession = Self.payloadSessionID(gameInfo.data)
        if let gameSession, droppedMoves.remove(gameSession) != nil {
            isExplicitChange = true //its last move never left this device: start the turn over
        }
        // A game that is not on screen has nothing to protect. Whatever its manager still holds (an earlier game,
        // perhaps one from another conversation) gives way to the message that has just come, as if it had been tapped.
        if !isExplicitChange, !isShowingGameView,
           let held = (engine as? SessionHolding)?.loadedSessionID, held != gameSession {
            isExplicitChange = true
        }

        engine.loadState(
            from: gameInfo.data,
            isPlayersTurn: !isFromMe,
            localParticipantID: localParticipantID,
            is1v1: gameInfo.is1v1,
            conversationID: localParticipantID.uuidString,
            isExplicitChange: isExplicitChange)
    }
    
    /// The manager that plays each game.
    private func engine(for gameType: GameType) -> GameEngine? {
        switch gameType {
        case .ginRummy: return GinRummyManager.shared
        case .crazy8s: return Crazy8sManager.shared
        case .golf: return GolfManager.shared
        case .cribbage: return CribbageManager.shared
        case .spades: return SpadesManager.shared
        case .hearts: return HeartsManager.shared
        case .euchre: return EuchreManager.shared
        case .idiot: return IdiotManager.shared
        case .scopa: return ScopaManager.shared
        case .whot: return WhotManager.shared
        case .yaniv: return YanivManager.shared
        case .unknown: return nil
        }
    }

    private func setupListeners(for engine: GameEngine) {
        engine.onTurnCompleted = { [weak self] stateData, gameType in
            self?.sendGameMove(gameType: gameType, stateData: stateData)
        }
        if let groupEngine = engine as? any GroupChatCapable {
            groupEngine.onJoinCompleted = { [weak self] stateData, gameType in
                #if DEBUG && targetEnvironment(simulator)
                if TableSim.shared.isActive, let self, let conversation = self.activeConversation {
                    self.sendJoinMessage(session: MSSession(), conversation: conversation, gameType: gameType, is1v1: false, stateData: stateData)
                    return
                }
                #endif
                // Only a group game has seats to join, so a join never carries the 1v1 flag: with it set, Gin and
                // Golf would try to read the join as a two-player payload and nobody could open it.
                guard let self = self else { return }
                guard let conversation = self.activeConversation,
                      let session = self.messageSession(for: stateData, in: conversation) else {
                    print("Error: nowhere to send the join")
                    (self.engine(for: gameType) as? MoveResending)?.joinWasNotSent(stateData)
                    return
                }
                self.sendJoinMessage(session: session, conversation: conversation, gameType: gameType, is1v1: false, stateData: stateData)
            }
        }
    }
}


#if DEBUG && targetEnvironment(simulator)
// MARK: - TableSim's way in (debug builds on the simulator only)
extension MessagesViewController {
    var simEngine: GameEngine? { activeGameEngine }

    /// What the menu's start button does.
    func simCreate(_ gameType: GameType, handSize: Int) {
        guard let conversation = activeConversation else {
            TableSim.shared.log("ERROR no conversation to create a game in: open Card Games inside a conversation")
            return
        }
        createGame(conversation: conversation, gameType: gameType, handSize: handSize)
    }

    /// What `didSelect`/`didReceive` and expanding a bubble do with a real message. An explicit change
    /// is a bubble being opened, which on a device always builds the table afresh.
    func simDeliver(url: URL, isFromMe: Bool, localParticipantID: UUID, isExplicitChange: Bool) {
        let message = MSMessage()
        message.url = url
        guard let gameInfo = extractGameInfo(from: message) else {
            TableSim.shared.log("ERROR a message's URL couldn't be read back")
            return
        }
        if let conversation = activeConversation, presentUpdateNotice(for: message, conversation: conversation) { return }
        loadGameState(gameInfo, isFromMe: isFromMe, localParticipantID: localParticipantID, isExplicitChange: isExplicitChange)
        guard activeGameEngine != nil else { return }
        if presentationStyle == .expanded {
            if isExplicitChange { removeAllChildViewControllers() }
            presentGameView()
        } else {
            requestPresentationStyle(.expanded) //willTransition presents the game
        }
    }
}
#endif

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

// GameType and the GameEngine / GroupChatCapable / game-state protocols live in Utility/GameProtocols.swift.
