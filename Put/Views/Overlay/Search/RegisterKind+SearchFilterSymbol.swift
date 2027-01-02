extension RegisterKind {
	/// Small icon used by inline Search filter chips and suggestions.
	var filterSymbolName: String {
		switch self {
		case .text: "text.page"
		case .richText: "richtext.page"
		case .link: "link"
		case .image: "photo"
		case .files: "text.rectangle.page"
		}
	}
}
