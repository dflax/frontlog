import Foundation

/// The YAML frontmatter of a Backlog.md file.
///
/// Edits replace only the lines of the key being changed, so unknown keys and untouched
/// formatting survive exactly.
public struct Frontmatter: Equatable, Sendable {
	struct Entry: Equatable, Sendable {
		var key: String
		var lines: [String]
	}

	/// The order the Backlog.md CLI writes keys in. New keys are inserted to respect it.
	static let keyOrder = [
		"id", "title", "status", "assignee", "created_date", "updated_date", "due_date", "labels",
		"milestone", "dependencies", "references", "documentation", "parent_task_id", "priority", "type", "ordinal",
	]

	var entries: [Entry] = []

	/// Lines that appear before the first key (normally none).
	var leading: [String] = []

	init(lines: [String]) {
		for line in lines {
			if let key = Self.key(of: line) {
				entries.append(Entry(key: key, lines: [line]))
			} else if entries.isEmpty {
				leading.append(line)
			} else {
				entries[entries.count - 1].lines.append(line)
			}
		}
	}

	var lines: [String] { leading + entries.flatMap(\.lines) }

	/// The key of a top-level `key: value` line, or nil for continuation lines.
	private static func key(of line: String) -> String? {
		guard let first = line.first, first.isLetter || first == "_", let colon = line.firstIndex(of: ":") else { return nil }
		let key = line[..<colon]
		return key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } ? String(key) : nil
	}

	/// The scalar value of a key, or nil when the key is absent or holds a list.
	public func scalar(_ key: String) -> String? {
		guard let entry = entries.first(where: { $0.key == key }) else { return nil }
		let raw = entry.lines[0].dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
		if raw.isEmpty || raw.hasPrefix("[") { return nil }
		return YAMLScalar.parse(String(raw))
	}

	/// The values of a list key, whether written as a block list or as `[a, b]`.
	public func list(_ key: String) -> [String] {
		guard let entry = entries.first(where: { $0.key == key }) else { return [] }
		let raw = entry.lines[0].dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
		if raw.hasPrefix("[") {
			let inner = raw.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)
			return inner.isEmpty ? [] : inner.split(separator: ",").map { YAMLScalar.parse(String($0)) }
		}
		return entry.lines.dropFirst().compactMap { line in
			let trimmed = line.trimmingCharacters(in: .whitespaces)
			return trimmed.hasPrefix("- ") ? YAMLScalar.parse(String(trimmed.dropFirst(2))) : nil
		}
	}

	/// Sets a scalar value, or removes the key when `value` is nil.
	public mutating func setScalar(_ key: String, _ value: String?) {
		guard let value else { return remove(key) }
		replace(key, with: ["\(key): \(YAMLScalar.format(value))"])
	}

	/// Sets an integer value written without quotes.
	public mutating func setInteger(_ key: String, _ value: Int) {
		replace(key, with: ["\(key): \(value)"])
	}

	/// Sets a list value. An empty list is written as `[]`.
	public mutating func setList(_ key: String, _ values: [String]) {
		if values.isEmpty {
			replace(key, with: ["\(key): []"])
		} else {
			replace(key, with: ["\(key):"] + values.map { "  - " + YAMLScalar.format($0) })
		}
	}

	public mutating func remove(_ key: String) {
		entries.removeAll { $0.key == key }
	}

	private mutating func replace(_ key: String, with lines: [String]) {
		if let index = entries.firstIndex(where: { $0.key == key }) {
			entries[index].lines = lines
			return
		}
		let rank = Self.rank(key)
		let position = entries.firstIndex { Self.rank($0.key) > rank } ?? entries.count
		entries.insert(Entry(key: key, lines: lines), at: position)
	}

	/// Position of a key in the CLI's order. Unknown keys sort last so that new known keys land before them.
	private static func rank(_ key: String) -> Int {
		keyOrder.firstIndex(of: key) ?? keyOrder.count
	}
}
