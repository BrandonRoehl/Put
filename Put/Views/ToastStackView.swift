import SwiftUI

/// Renders all visible toasts in one glass container.
struct ToastStackView: View {
	let stack: ToastStack
	@Namespace private var glassNamespace

	var body: some View {
		GlassEffectContainer(spacing: 24) {
			VStack(spacing: 10) {
				ForEach(stack.toasts) { toast in
					ToastView(spec: toast.spec)
						.glassEffectID(toast.id, in: glassNamespace)
						.opacity(toast.isFading ? 0 : 1)
				}
			}
		}
		.padding(8)
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
	}
}
