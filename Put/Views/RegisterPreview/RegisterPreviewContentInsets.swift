import SwiftUI

struct RegisterPreviewContentInsets: ViewModifier {
	func body(content: Content) -> some View {
		content
			.padding(18)
			.frame(maxWidth: .infinity, alignment: .leading)
			.background {
				GeometryReader { geometry in
					Color.clear.preference(
						key: RegisterPreviewContentHeightKey.self,
						value: geometry.size.height
					)
				}
			}
	}
}
