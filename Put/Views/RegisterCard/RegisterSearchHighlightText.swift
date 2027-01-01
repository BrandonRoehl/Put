import SwiftUI

/// View-owned preparation. SwiftUI cancels each task when its request is
/// replaced, and the generation also guards publication after suspension.
@MainActor @Observable
final class SearchHighlightPreparation<Value: Sendable> {
    private var generation = 0
    private(set) var result: (request: SearchHighlightRequest, value: Value)?

    func prepare(
        _ request: SearchHighlightRequest,
        using operation: () async throws -> Value
    ) async {
        guard !Task.isCancelled else { return }
        generation += 1
        let started = generation
        guard let value = try? await operation(),
            !Task.isCancelled,
            started == generation
        else { return }
        result = (request, value)
    }

    func invalidate() {
        generation += 1
        result = nil
    }
}

nonisolated struct SearchHighlightRequest: Hashable, Sendable {
    struct CardExcerpt: Hashable, Sendable {
        let characterLimit: Int
        let leadInCharacters: Int
    }

    // A fresh presentation revision also distinguishes Register identity.
    let revision: UUID
    let query: String
    let locale: Locale
    var cardExcerpt: CardExcerpt? = nil
}

struct RegisterSearchHighlightText: View {
    let input: RegisterSearchText
    let query: String
    let revision: UUID
    var characterLimit: Int?
    var leadInCharacters = 0
    var textContext: RegisterSearchTextContext? = nil

    @Environment(\.locale) private var locale
    @State private var prepared = SearchHighlightPreparation<AttributedString>()

    var body: some View {
        let request = SearchHighlightRequest(
            revision: revision,
            query: query,
            locale: locale,
            cardExcerpt: characterLimit.map {
                .init(characterLimit: $0, leadInCharacters: leadInCharacters)
            }
        )
        Group {
            if !query.isEmpty, let result = prepared.result, result.request == request {
                Text(result.value)
            } else if let characterLimit {
                Text(input.prefix(characterLimit))
            } else {
                switch input {
                case .plain(let text): Text(verbatim: text)
                case .rich(let text): Text(text)
                }
            }
        }
        .task(id: request) {
            guard !request.query.isEmpty else {
                prepared.invalidate()
                return
            }
            await prepared.prepare(request) {
                if let excerpt = request.cardExcerpt {
                    return try await SearchMatchHighlight.prepareCard(
                        input,
                        query: request.query,
                        locale: request.locale,
                        leadInCharacters: excerpt.leadInCharacters,
                        characterLimit: excerpt.characterLimit
                    )
                }
                return try await SearchMatchHighlight.prepareText(
                    input,
                    query: request.query,
                    locale: request.locale,
                    context: textContext
                )
            }
        }
        .onDisappear { prepared.invalidate() }
    }
}
