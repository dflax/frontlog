import Foundation
import Testing
@testable import FrontLogCore

private let repo = Repository(id: "7", fullName: "dflax/frontlog", defaultBranch: "master", isPrivate: false)
private let github = URL(string: "https://api.github.com")!
private let gitlab = URL(string: "https://gitlab.com/api/v4")!

@Suite struct RESTSupportTests {
	@Test func nextLinkIsParsed() {
		let header = #"<https://x/a?page=2>; rel="next", <https://x/a?page=9>; rel="last""#
		#expect(RESTSupport.nextLink(header)?.absoluteString == "https://x/a?page=2")
		#expect(RESTSupport.nextLink(#"<https://x/a?page=1>; rel="prev""#) == nil)
		#expect(RESTSupport.nextLink(nil) == nil)
		#expect(RESTSupport.nextLink(#"https://broken; rel="next""#) == nil)
	}

	@Test func urlHelperKeepsEncodedPathsAndSortsQuery() {
		#expect(url(URL(string: "https://h/api/")!, "a/b%2Fc", ["z": "1", "a": "2"]).absoluteString == "https://h/api/a/b%2Fc?a=2&z=1")
		#expect(url(URL(string: "https://h/api")!, "x").absoluteString == "https://h/api/x")
	}

	@Test func malformedBodiesAreReported() async {
		let transport = StubTransport()
		transport.on("/user", json: "not json")
		await #expect(throws: HostError.malformedResponse) {
			try await GitHubClient.login(apiBase: github, transport: transport, token: "t")
		}
	}
}

@Suite struct GitHubClientTests {
	private func client(_ transport: StubTransport) -> GitHubClient {
		GitHubClient(apiBase: github, transport: transport, token: { "tok" })
	}

	@Test func loginIsReadFromTheUserEndpoint() async throws {
		let transport = StubTransport()
		transport.on("/user", json: #"{"login":"dflax"}"#)
		#expect(try await GitHubClient.login(apiBase: github, transport: transport, token: "t") == "dflax")
	}

	@Test func repositoriesComeFromEveryInstallationAcrossPages() async throws {
		let transport = StubTransport()
		transport.on(
			"user/installations?per_page=100",
			HTTPResponse(status: 200, data: Data(#"{"installations":[{"id":1}]}"#.utf8), headers: ["link": #"<https://api.github.com/user/installations?page=2>; rel="next""#]),
			HTTPResponse(status: 200, data: Data(#"{"installations":[{"id":2}]}"#.utf8))
		)
		transport.on("user/installations?page=2", json: #"{"installations":[{"id":2}]}"#)
		transport.on("installations/1/repositories", json: #"{"repositories":[{"id":9,"full_name":"b/zed","default_branch":"main","private":true,"html_url":"https://github.com/b/zed"}]}"#)
		transport.on("installations/2/repositories", json: #"{"repositories":[{"id":3,"full_name":"a/alpha","default_branch":"master","private":false}]}"#)
		let repos = try await client(transport).repositories()
		#expect(repos.map(\.fullName) == ["a/alpha", "b/zed"])
		#expect(repos[1].isPrivate && repos[1].webURL?.host == "github.com" && repos[0].webURL == nil)
		#expect(repos[0].id == "3")
		let first = transport.requests[0]
		#expect(first.headers["Authorization"] == "Bearer tok")
		#expect(first.headers["Accept"] == "application/vnd.github+json")
	}

	@Test func branchesFilesAndBlobsAreRead() async throws {
		let transport = StubTransport()
		transport.on("repos/dflax/frontlog/branches", json: #"[{"name":"master","commit":{"sha":"c1"}},{"name":"dev","commit":{"sha":"c2"}}]"#)
		transport.on("git/trees/c1?recursive=1", json: #"{"tree":[{"path":"a.md","type":"blob","sha":"s1"},{"path":"dir","type":"tree","sha":"s2"}]}"#)
		transport.on("git/blobs/s1", HTTPResponse(status: 200, data: Data("hello".utf8)))
		let client = client(transport)
		#expect(try await client.branches(in: repo) == [Branch(name: "master", head: "c1"), Branch(name: "dev", head: "c2")])
		#expect(try await client.files(in: repo, at: "c1") == [TreeEntry(path: "a.md", sha: "s1")])
		#expect(try await client.readFile(in: repo, blob: "s1") == "hello")
		#expect(transport.requests(matching: "git/blobs").first?.headers["Accept"] == "application/vnd.github.raw+json")
	}

	private func commitRoutes(_ transport: StubTransport, head: String = "h1") {
		transport.on("GET https://api.github.com/repos/dflax/frontlog/git/ref/heads/master", json: "{\"object\":{\"sha\":\"\(head)\"}}")
		transport.on("git/commits/h1", json: #"{"sha":"h1","tree":{"sha":"t0"}}"#)
		transport.on("POST https://api.github.com/repos/dflax/frontlog/git/trees", json: #"{"sha":"t1"}"#, status: 201)
		transport.on("POST https://api.github.com/repos/dflax/frontlog/git/commits", json: #"{"sha":"h2"}"#, status: 201)
	}

	@Test func commitWritesATreeACommitAndMovesTheBranch() async throws {
		let transport = StubTransport()
		commitRoutes(transport)
		transport.on("PATCH https://api.github.com/repos/dflax/frontlog/git/refs/heads/master", json: #"{"object":{"sha":"h2"}}"#)
		let head = try await client(transport).commit(
			[.update(path: "a.md", text: "A"), .create(path: "b.md", text: "B"), .delete(path: "old.md")],
			message: "Update", to: "master", in: repo, expectedHead: "h1"
		)
		#expect(head == "h2")
		let tree = transport.bodyText(transport.requests(matching: "git/trees").first { $0.method == "POST" }!)
		#expect(tree.contains("\"base_tree\":\"t0\""))
		#expect(tree.contains("\"content\":\"A\""))
		#expect(tree.contains("\"path\":\"old.md\"") && tree.contains("\"sha\":null"))
		let commit = transport.bodyText(transport.requests(matching: "POST https://api.github.com/repos/dflax/frontlog/git/commits")[0])
		#expect(commit.contains("\"parents\":[\"h1\"]") && commit.contains("\"message\":\"Update\""))
		let patch = transport.bodyText(transport.requests(matching: "PATCH")[0])
		#expect(patch.contains("\"force\":false") && patch.contains("\"sha\":\"h2\""))
	}

	@Test func commitDetectsAMovedBranchBeforeAndDuringTheUpdate() async {
		let moved = StubTransport()
		commitRoutes(moved, head: "other")
		await #expect(throws: HostError.conflict) {
			try await client(moved).commit([], message: "m", to: "master", in: repo, expectedHead: "h1")
		}
		let racing = StubTransport()
		commitRoutes(racing)
		racing.on("PATCH", json: #"{"message":"Update is not a fast forward"}"#, status: 422)
		await #expect(throws: HostError.conflict) {
			try await client(racing).commit([], message: "m", to: "master", in: repo, expectedHead: "h1")
		}
	}

	@Test func commitSurfacesOtherFailures() async {
		let transport = StubTransport()
		commitRoutes(transport)
		transport.on("PATCH", HTTPResponse(status: 500, data: Data("x".utf8)))
		await #expect(throws: HostError.http(status: 500, message: "x")) {
			try await client(transport).commit([], message: "m", to: "master", in: repo, expectedHead: "h1")
		}
		let noTree = StubTransport()
		noTree.on("git/ref/heads/master", json: #"{"object":{"sha":"h1"}}"#)
		noTree.on("git/commits/h1", json: #"{"sha":"h1","tree":{"sha":"t0"}}"#)
		noTree.on("POST https://api.github.com/repos/dflax/frontlog/git/trees", HTTPResponse(status: 403, data: Data("no".utf8)))
		await #expect(throws: HostError.http(status: 403, message: "no")) {
			try await client(noTree).commit([], message: "m", to: "master", in: repo, expectedHead: "h1")
		}
	}

	@Test func aFailedCommitCreationIsReported() async {
		let transport = StubTransport()
		transport.on("git/ref/heads/master", json: #"{"object":{"sha":"h1"}}"#)
		transport.on("git/commits/h1", json: #"{"sha":"h1","tree":{"sha":"t0"}}"#)
		transport.on("POST https://api.github.com/repos/dflax/frontlog/git/trees", json: #"{"sha":"t1"}"#, status: 201)
		transport.on("POST https://api.github.com/repos/dflax/frontlog/git/commits", HTTPResponse(status: 422, data: Data("bad".utf8)))
		await #expect(throws: HostError.http(status: 422, message: "bad")) {
			try await client(transport).commit([], message: "m", to: "master", in: repo, expectedHead: "h1")
		}
	}
}

@Suite struct GitLabClientTests {
	private let project = Repository(id: "42", fullName: "g/p", defaultBranch: "main", isPrivate: true)

	private func client(_ transport: StubTransport) -> GitLabClient {
		GitLabClient(apiBase: gitlab, transport: transport, token: { "tok" })
	}

	@Test func loginIsReadFromTheUserEndpoint() async throws {
		let transport = StubTransport()
		transport.on("/user", json: #"{"username":"dan"}"#)
		#expect(try await GitLabClient.login(apiBase: gitlab, transport: transport, token: "t") == "dan")
	}

	@Test func projectsBranchesTreeAndBlobsAreRead() async throws {
		let transport = StubTransport()
		transport.on(
			"/projects?",
			HTTPResponse(status: 200, data: Data(#"[{"id":1,"path_with_namespace":"g/a","default_branch":"main","visibility":"private","web_url":"https://gitlab.com/g/a"}]"#.utf8), headers: ["link": #"<https://gitlab.com/api/v4/projects?page=2>; rel="next""#]),
			HTTPResponse(status: 200, data: Data(#"[{"id":2,"path_with_namespace":"g/b","visibility":"public"}]"#.utf8))
		)
		transport.on("projects?page=2", json: #"[{"id":2,"path_with_namespace":"g/b","visibility":"public"}]"#)
		transport.on("repository/branches?", json: #"[{"name":"main","commit":{"id":"c1"}}]"#)
		transport.on("repository/tree", json: #"[{"id":"s1","path":"a.md","type":"blob"},{"id":"s2","path":"d","type":"tree"}]"#)
		transport.on("blobs/s1/raw", HTTPResponse(status: 200, data: Data("hi".utf8)))
		let client = client(transport)
		let repos = try await client.repositories()
		#expect(repos.map(\.fullName) == ["g/a", "g/b"])
		#expect(repos[0].isPrivate && !repos[1].isPrivate && repos[1].defaultBranch == "main" && repos[1].webURL == nil)
		#expect(try await client.branches(in: project) == [Branch(name: "main", head: "c1")])
		#expect(try await client.files(in: project, at: "c1") == [TreeEntry(path: "a.md", sha: "s1")])
		#expect(try await client.readFile(in: project, blob: "s1") == "hi")
	}

	private func commitRoutes(_ transport: StubTransport, head: String = "h1") {
		transport.on("GET https://gitlab.com/api/v4/projects/42/repository/branches/feature%2Fx", json: "{\"commit\":{\"id\":\"\(head)\"}}")
	}

	@Test func commitSendsAllActionsAtomically() async throws {
		let transport = StubTransport()
		commitRoutes(transport)
		transport.on("POST https://gitlab.com/api/v4/projects/42/repository/commits", json: #"{"id":"h2"}"#, status: 201)
		let head = try await client(transport).commit(
			[.update(path: "a.md", text: "A"), .create(path: "b.md", text: "B"), .delete(path: "c.md")],
			message: "Update", to: "feature/x", in: project, expectedHead: "h1"
		)
		#expect(head == "h2")
		let body = transport.bodyText(transport.requests(matching: "POST")[0])
		#expect(body.contains("\"branch\":\"feature\\/x\"") || body.contains("\"branch\":\"feature/x\""))
		#expect(body.contains("\"action\":\"update\"") && body.contains("\"action\":\"create\"") && body.contains("\"action\":\"delete\""))
	}

	@Test func commitDetectsConflicts() async {
		let moved = StubTransport()
		commitRoutes(moved, head: "other")
		await #expect(throws: HostError.conflict) {
			try await client(moved).commit([], message: "m", to: "feature/x", in: project, expectedHead: "h1")
		}
		let changed = StubTransport()
		commitRoutes(changed)
		changed.on("POST", json: #"{"message":"You are attempting to update a file that has changed since you started editing it."}"#, status: 400)
		await #expect(throws: HostError.conflict) {
			try await client(changed).commit([], message: "m", to: "feature/x", in: project, expectedHead: "h1")
		}
		let broken = StubTransport()
		commitRoutes(broken)
		broken.on("POST", HTTPResponse(status: 400, data: Data("invalid".utf8)))
		await #expect(throws: HostError.http(status: 400, message: "invalid")) {
			try await client(broken).commit([], message: "m", to: "feature/x", in: project, expectedHead: "h1")
		}
	}
}

@Suite struct LoaderTests {
	private func host(extraFiles: [String: String] = [:]) -> InMemoryGitHost {
		let host = InMemoryGitHost()
		host.add(repo, files: [
			"README.md": "# readme",
			"backlog/config.yml": "project_name: \"P\"\nstatuses: [\"To Do\", \"Done\"]\ndefault_status: \"To Do\"\n",
			"backlog/tasks/task-1 - A.md": "---\nid: TASK-1\ntitle: A\nstatus: To Do\ndependencies:\n  - TASK-9\n---\n",
			"backlog/tasks/task-2 - B.md": "---\nid: TASK-2\ntitle: B\nstatus: Done\n---\n",
			"backlog/tasks/notes.md": "no frontmatter here",
			"backlog/tasks/sub/ignored.md": "---\nid: TASK-3\n---\n",
			"backlog/drafts/draft-1 - D.md": "---\nid: DRAFT-1\ntitle: D\nstatus: Draft\n---\n",
			"backlog/archive/tasks/task-9 - Old.md": "---\nid: TASK-9\ntitle: Old\nstatus: Done\n---\n",
			"backlog/archive/tasks/task-8 - Unrelated.md": "---\nid: TASK-8\ntitle: U\nstatus: Done\n---\n",
		].merging(extraFiles) { $1 })
		return host
	}

	@Test func loadsTasksDraftsAndOnlyNeededArchivedTasks() async throws {
		let host = host()
		let branch = try await host.branches(in: repo)[0]
		let project = try #require(try await BacklogLoader.load(client: host, repository: repo, branch: branch, concurrency: 2))
		#expect(project.tasks.map(\.id).sorted() == ["TASK-1", "TASK-2", "TASK-9"])
		#expect(project.drafts.map(\.id) == ["DRAFT-1"])
		#expect(project.skipped == ["backlog/tasks/notes.md"])
		#expect(project.location.directory == "backlog")
		#expect(project.queries.board().map(\.status) == ["To Do", "Done"])
		#expect(project.queries.blocked().isEmpty)
	}

	@Test func reposWithoutABacklogLoadAsNil() async throws {
		let host = InMemoryGitHost()
		host.add(repo, files: ["README.md": "x"])
		let branch = try await host.branches(in: repo)[0]
		#expect(try await BacklogLoader.load(client: host, repository: repo, branch: branch) == nil)
	}

	@Test func configFilesAtTheRootAreFound() async throws {
		let host = InMemoryGitHost()
		host.add(repo, files: ["backlog.config.yml": "backlog_directory: \"work\"\n", "work/tasks/task-1 - A.md": "---\nid: TASK-1\ntitle: A\nstatus: To Do\n---\n"])
		let branch = try await host.branches(in: repo)[0]
		let project = try #require(try await BacklogLoader.load(client: host, repository: repo, branch: branch))
		#expect(project.location.directory == "work")
		#expect(project.tasks.count == 1)
	}

	@Test func fileIDsComeFromFileNames() {
		#expect(BacklogLoader.fileID("backlog/archive/tasks/task-12.3 - X - Y.md") == "task-12.3")
		#expect(BacklogLoader.fileID("plain.md") == "plain.md")
	}
}

@Suite struct InMemoryHostTests {
	@Test func commitsApplyAndMoveTheHead() async throws {
		let host = InMemoryGitHost()
		host.add(repo, files: ["a.md": "1", "b.md": "2"])
		host.addBranch("dev", to: repo, files: ["z.md": "z"])
		let branches = try await host.branches(in: repo)
		#expect(branches.map(\.name) == ["dev", "master"])
		let master = try #require(branches.first { $0.name == "master" })
		let head = try await host.commit([.update(path: "a.md", text: "x"), .create(path: "c.md", text: "3"), .delete(path: "b.md")], message: "m", to: "master", in: repo, expectedHead: master.head)
		#expect(head != master.head)
		#expect(host.files(of: repo, branch: "master") == ["a.md": "x", "c.md": "3"])
		#expect(try await host.repositories() == [repo])
		let tree = try await host.files(in: repo, at: head)
		#expect(tree.map(\.path) == ["a.md", "c.md"])
		#expect(try await host.readFile(in: repo, blob: tree[0].sha) == "x")
	}

	@Test func unknownRepositoriesAndBranchesAreEmpty() async throws {
		let host = InMemoryGitHost()
		#expect(try await host.branches(in: repo).isEmpty)
		#expect(try await host.files(in: repo, at: "commit-1").isEmpty)
		#expect(host.files(of: repo, branch: "master").isEmpty)
		#expect(Branch(name: "x", head: "h").id == "x")
		host.addBranch("dev", to: repo, files: [:])
		#expect(try await host.branches(in: repo).map(\.name) == ["dev"])
	}

	@Test func staleHeadsAndUnknownThingsFail() async throws {
		let host = InMemoryGitHost()
		host.add(repo, files: ["a.md": "1"])
		let head = try await host.branches(in: repo)[0].head
		host.simulateOutsideCommit(to: repo, branch: "master", path: "a.md", text: "other")
		await #expect(throws: HostError.conflict) { try await host.commit([], message: "m", to: "master", in: repo, expectedHead: head) }
		await #expect(throws: HostError.notFound) { try await host.commit([], message: "m", to: "nope", in: repo, expectedHead: head) }
		await #expect(throws: HostError.notFound) { try await host.readFile(in: repo, blob: "garbage") }
		host.simulateOutsideCommit(to: repo, branch: "nope", path: "x", text: "y")
		#expect(try await host.files(in: repo, at: "unknown").isEmpty)
	}
}
