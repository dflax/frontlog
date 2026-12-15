import Foundation

/// Small settings that are not secrets: the branch chosen per repo, the human-needed marker.
public protocol Preferences: AnyObject, Sendable {
	func string(forKey key: String) -> String?
	func set(_ value: String?, forKey key: String)
}

public final class InMemoryPreferences: Preferences, @unchecked Sendable {
	private let lock = NSLock()
	private var values: [String: String] = [:]

	public init() {}

	public func string(forKey key: String) -> String? { lock.withLock { values[key] } }
	public func set(_ value: String?, forKey key: String) { lock.withLock { values[key] = value } }
}

/// Backs preferences with UserDefaults.
public final class DefaultsPreferences: Preferences, @unchecked Sendable {
	private let defaults: UserDefaults

	public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

	public func string(forKey key: String) -> String? { defaults.string(forKey: key) }
	public func set(_ value: String?, forKey key: String) { defaults.set(value, forKey: key) }
}

public enum Loadable<Value: Sendable>: Sendable {
	case idle
	case loading
	case loaded(Value)
	case failed(String)

	public var value: Value? {
		if case .loaded(let value) = self { return value }
		return nil
	}

	public var isLoading: Bool {
		if case .loading = self { return true }
		return false
	}
}

/// A repo on a particular account.
public struct RepoRef: Hashable, Identifiable, Sendable {
	public var id: String { account.id + "/" + repository.id }
	public var account: Account
	public var repository: Repository

	public init(account: Account, repository: Repository) {
		self.account = account
		self.repository = repository
	}
}
