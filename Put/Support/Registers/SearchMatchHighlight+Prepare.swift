import Foundation
import SwiftUI

nonisolated extension SearchMatchHighlight {
	/// Only the excerpt is formatted. Finding a late first match may still read the full text.
	@concurrent
	static func prepareCard(
		_ input: RegisterSearchText,
		query: String,
		locale: Locale,
		leadInCharacters: Int,
		characterLimit: Int
	) async throws -> AttributedString {
		try Task.checkCancellation()
		guard !query.isEmpty else { return input.prefix(characterLimit) }
		let text = input.string
		let match = firstMatch(of: query, in: text, locale: locale)
		try Task.checkCancellation()

		// Keep up to one line of context, capped in characters. A long match is
		// clipped like any other card text.
		var start = match?.lowerBound ?? text.startIndex
		for _ in 0..<leadInCharacters where start > text.startIndex {
			let previous = text.index(before: start)
			guard !text[previous].isNewline else { break }
			start = previous
		}
		let end =
			text.index(
				start,
				offsetBy: characterLimit,
				limitedBy: text.endIndex
			)
			?? text.endIndex
		let excerptText = String(text[start..<end])
		var result = try highlighted(
			input.excerpt(in: start..<end),
			text: excerptText,
			query: query,
			locale: locale,
			first: match?.clamped(to: start..<end).relative(
				to: start,
				in: text,
				excerpt: excerptText
			)
		)
		if start > text.startIndex {
			result = AttributedString("…") + result
		}
		if end < text.endIndex {
			result += AttributedString("…")
		}
		return result
	}

	@concurrent
	static func prepareText(
		_ input: RegisterSearchText,
		query: String,
		locale: Locale,
		context: RegisterSearchTextContext? = nil
	) async throws -> AttributedString {
		try Task.checkCancellation()
		guard !query.isEmpty else { return input.attributed }
		let window = try context?.window(for: query)
		let text = window?.text ?? input.string
		let searchRange = window?.searchRange
		return try highlighted(
			input.attributed,
			text: text,
			query: query,
			locale: locale,
			first: firstMatch(
				of: query,
				in: text,
				from: searchRange?.lowerBound,
				until: searchRange?.upperBound,
				locale: locale
			),
			visibleRange: window?.visibleRange,
			searchEnd: searchRange?.upperBound
		)
	}

	private static func highlighted(
		_ input: AttributedString,
		text: String,
		query: String,
		locale: Locale,
		first: Range<String.Index>?,
		visibleRange: Range<String.Index>? = nil,
		searchEnd: String.Index? = nil
	) throws -> AttributedString {
		var result = input
		var match = first
		let color = Color.accentColor.opacity(0.3)
		let visibleText = visibleRange.map { String(text[$0]) }
		while let current = match, !current.isEmpty {
			try Task.checkCancellation()
			let displayMatch: Range<String.Index>
			if let visibleRange, let visibleText {
				guard current.lowerBound < visibleRange.upperBound else {
					break
				}
				displayMatch = current.clamped(to: visibleRange).relative(
					to: visibleRange.lowerBound,
					in: text,
					excerpt: visibleText
				)
			} else {
				displayMatch = current
			}
			if !displayMatch.isEmpty,
				let range = Range(displayMatch, in: result)
			{
				result[range].backgroundColor = color
			}
			match = firstMatch(
				of: query,
				in: text,
				from: current.upperBound,
				until: searchEnd,
				locale: locale
			)
		}
		try Task.checkCancellation()
		return result
	}
}
