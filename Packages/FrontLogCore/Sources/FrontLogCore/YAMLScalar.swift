import Foundation

/// Reads and writes the small subset of YAML scalar syntax that Backlog.md uses in frontmatter.
public enum YAMLScalar {
	/// Words YAML would read as something other than a string if left unquoted.
	private static let reserved: Set<String> = ["true", "false", "null", "yes", "no", "on", "off", "~", "y", "n"]

	/// Returns the string value of a raw scalar, removing single or double quotes.
	public static func parse(_ raw: String) -> String {
		let text = raw.trimmingCharacters(in: .whitespaces)
		if text.count >= 2, text.first == "'", text.last == "'" {
			return String(text.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
		}
		if text.count >= 2, text.first == "\"", text.last == "\"" {
			return String(text.dropFirst().dropLast())
				.replacingOccurrences(of: "\\\"", with: "\"")
				.replacingOccurrences(of: "\\\\", with: "\\")
		}
		return text
	}

	/// Formats a string the way the Backlog.md CLI does: plain when that is unambiguous, otherwise single-quoted.
	public static func format(_ value: String) -> String {
		isSafePlain(value) ? value : "'" + value.replacingOccurrences(of: "'", with: "''") + "'"
	}

	private static func isSafePlain(_ value: String) -> Bool {
		guard let first = value.first, first.isLetter, value.last != " " else { return false }
		if reserved.contains(value.lowercased()) { return false }
		return value.allSatisfy { $0.isLetter || $0.isNumber || " _./()-".contains($0) }
	}
}
