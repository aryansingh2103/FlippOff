//
//  ContentView.swift
//  FlippOff
//
//  Created by Aryan Singh on 2/7/26.
//

import SwiftUI

struct ContentView: View {
    @State private var deck: [Card] = []  // Queue: lowest level first, shuffled within levels
    @State private var totalCardCount = 0
    @State private var isFlipped = false
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var cardsSeen = 0
    @State private var showCelebration = false

    private var currentCard: Card? { deck.first }

    var body: some View {
        ZStack {
            // Darker theme
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.05, blue: 0.10),
                    Color(red: 0.08, green: 0.06, blue: 0.12)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            if isLoading {
                ProgressView("Loading cards…")
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .scaleEffect(1.2)
            } else if let message = errorMessage {
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 48))
                        .foregroundColor(.orange)
                    Text(message)
                        .font(.body)
                        .foregroundColor(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            } else if deck.isEmpty {
                Text("No cards to study")
                    .font(.title3)
                    .foregroundColor(.white.opacity(0.6))
            } else if let card = currentCard {
                VStack(spacing: 32) {
                    Text("\(cardsSeen) cards seen today")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.5))

                    FlashcardView(card: card, isFlipped: $isFlipped)
                        .onTapGesture {
                            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) {
                                isFlipped.toggle()
                            }
                        }

                    if isFlipped {
                        HStack(spacing: 24) {
                            Button { advanceToNext(correct: false) } label: {
                                Label("Wrong", systemImage: "xmark.circle.fill")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Color.red.opacity(0.85))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)

                            Button { advanceToNext(correct: true) } label: {
                                Label("Correct", systemImage: "checkmark.circle.fill")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Color.green.opacity(0.85))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 24)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
                .padding(24)
            }

            if showCelebration {
                ConfettiView()
                    .allowsHitTesting(false)
            }
        }
        .task {
            await loadCards()
        }
    }

    private func loadCards() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let fetched = try await CardService.fetchCards()
            await MainActor.run {
                totalCardCount = fetched.count
                deck = buildShuffledDeck(fetched)
                cardsSeen = loadCardsSeenForToday()
                isFlipped = false
            }
        } catch {
            await MainActor.run {
                errorMessage = "Could not load cards: \(error.localizedDescription)"
            }
        }
    }

    private func advanceToNext(correct: Bool) {
        guard let card = currentCard else { return }

        let newLevel = correct ? card.level + 1 : 0
        CardService.syncLevel(word: card.word, newLevel: newLevel)

        if correct {
            #if os(iOS)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            #endif
            showCelebration = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                showCelebration = false
                processAnswer(card: card, newLevel: newLevel)
            }
        } else {
            processAnswer(card: card, newLevel: newLevel)
        }
    }

    private func processAnswer(card: Card, newLevel: Int) {
        withAnimation(.easeInOut(duration: 0.25)) {
            isFlipped = false
            deck.removeFirst()
            let updated = Card(word: card.word, definition: card.definition, level: newLevel)
            insertCardIntoDeck(updated)
            cardsSeen = loadCardsSeenForToday() + 1
            saveCardsSeenForToday(cardsSeen)
            if shouldReshuffle { deck = buildShuffledDeck(deck) }
        }
    }

    /// Reshuffle after each full cycle to keep order unpredictable
    private var shouldReshuffle: Bool {
        guard totalCardCount > 0 else { return false }
        return cardsSeen > 0 && (cardsSeen % totalCardCount) == 0
    }

    /// Sorts by level, shuffles within each level group
    private func buildShuffledDeck(_ cards: [Card]) -> [Card] {
        let grouped = Dictionary(grouping: cards, by: { $0.level })
        return grouped.keys.sorted().flatMap { level in
            (grouped[level] ?? []).shuffled()
        }
    }

    /// Inserts card so lowest levels stay first; random position within same level
    private func insertCardIntoDeck(_ card: Card) {
        let sameLevelIndices = deck.indices.filter { deck[$0].level == card.level }
        if sameLevelIndices.isEmpty {
            let pos = deck.firstIndex(where: { $0.level > card.level }) ?? deck.count
            deck.insert(card, at: pos)
        } else {
            let insertIndex = sameLevelIndices.randomElement() ?? deck.count
            deck.insert(card, at: insertIndex)
        }
    }

    private static let cardsSeenDateKey = "cardsSeenDate"
    private static let cardsSeenCountKey = "cardsSeenCount"

    private var todayString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    private func loadCardsSeenForToday() -> Int {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: Self.cardsSeenDateKey) == todayString else { return 0 }
        return defaults.integer(forKey: Self.cardsSeenCountKey)
    }

    private func saveCardsSeenForToday(_ count: Int) {
        let defaults = UserDefaults.standard
        defaults.set(todayString, forKey: Self.cardsSeenDateKey)
        defaults.set(count, forKey: Self.cardsSeenCountKey)
    }

}

struct FlashcardView: View {
    let card: Card
    @Binding var isFlipped: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.18, green: 0.15, blue: 0.28),
                            Color(red: 0.12, green: 0.10, blue: 0.20)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 8)

            Group {
                if isFlipped {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Definition")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.5))
                        Text(card.definition)
                            .font(.title3)
                            .foregroundColor(.white.opacity(0.95))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    .padding(24)
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Word")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.5))
                        Text(card.word)
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundColor(.white.opacity(0.95))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    .padding(24)
                }
            }
        }
        .frame(height: 220)
        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
    }
}

struct ConfettiView: View {
    @State private var burst = false
    @State private var fade = false
    @State private var particles: [ConfettiParticle] = []

    private let colors: [Color] = [.green, .yellow, .mint, .cyan, .orange, .pink]

    var body: some View {
        GeometryReader { geo in
            let cx = geo.size.width / 2
            let cy = geo.size.height / 2 - 80

            ZStack {
                ForEach(particles) { p in
                    Circle()
                        .fill(p.color)
                        .frame(width: p.size, height: p.size)
                        .position(
                            x: cx + (burst ? p.targetX : 0),
                            y: cy + (burst ? p.targetY : 0)
                        )
                }
            }
            .opacity(fade ? 0 : 1)
            .onAppear {
                if particles.isEmpty {
                    particles = (0..<45).map { i in
                        let angle = Double(i) / 45 * .pi * 2 + Double.random(in: 0...0.3)
                        let dist = CGFloat.random(in: 100...200)
                        let fall = CGFloat.random(in: 30...100)
                        return ConfettiParticle(
                            targetX: cos(angle) * dist + CGFloat.random(in: -20...20),
                            targetY: sin(angle) * dist * 0.5 + fall,
                            size: CGFloat.random(in: 6...12),
                            color: colors.randomElement() ?? .green
                        )
                    }
                }
                withAnimation(.easeOut(duration: 0.5)) { burst = true }
                withAnimation(.easeOut(duration: 0.4).delay(0.5)) { fade = true }
            }
        }
    }
}

struct ConfettiParticle: Identifiable {
    let id = UUID()
    let targetX: CGFloat
    let targetY: CGFloat
    let size: CGFloat
    let color: Color
}

#Preview {
    ContentView()
}
