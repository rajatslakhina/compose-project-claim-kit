import Foundation

/// What the project name comes to for the setup a conversation shows.
public enum NameResolution: Sendable, Hashable {
    /// The conversation does not pin it.
    case unknown
    /// Compose names the project this.
    case name(String)
    /// The command stops: `-p` or `COMPOSE_PROJECT_NAME` holds this value, which is not a valid project name.
    case refused(String)
}

/// What the conversation shows that a project claim is read against.
public struct ProjectScene: Sendable, Hashable {
    /// The conversation is about how Compose finds and names a project.
    public internal(set) var aboutProjects = false
    /// This turn is about it itself, not only an earlier turn.
    public internal(set) var ownMarker = false
    /// The turn speaks of Compose v1, `--compatibility`, Windows, Swarm stacks or podman, where some of the measured
    /// behaviour differs: nothing in it is judged.
    public internal(set) var pinned = false
    /// The turn also speaks of another tool with projects or names (Xcode, npm, Kubernetes...): only sentences that
    /// name Docker or Compose are read.
    public internal(set) var foreign = false
    /// Compose is run from below the folder that holds the file: `.env` placement is not judged.
    public internal(set) var parentDiscovery = false
    /// The project name for the setup the question shows, and for the setup once the answer's own changes apply.
    public internal(set) var before: NameResolution = .unknown
    public internal(set) var after: NameResolution = .unknown
    /// The services of the compose files shown.
    public internal(set) var services: Set<String> = []
    /// `-f` points into another folder, or `--project-directory` is used: the project directory is not where the
    /// command runs.
    public internal(set) var fileElsewhere = false
    /// The turn uses `--env-file`, which replaces `.env`: what `.env` does is not judged.
    public internal(set) var envFileFlag = false
    /// The default file names the question names: a choice among them can be judged.
    public internal(set) var defaultFilesAsked: [String] = []
    /// A `container_name:` fixes some names: container names are not judged.
    public internal(set) var fixedContainerNames = false

    public init() {}

    /// The project names the setup gives, before and after the answer's changes.
    var knownNames: [NameResolution] {
        [before, after].filter { $0 != .unknown }
    }
}

enum SceneReader {
    static let dockerWords = ["docker", "compose", "container", "containers"]
    static let notCompose = ["jetpack compose", "compose multiplatform", "composable", "@composable", "compose ui",
                             "kotlin compose", "compose a message", "compose an email", "no docker", "without docker"]
    static let projectWords = ["project name", "project-name", "compose_project_name", "--project-name", "name:",
                               "--project-directory", "project directory", "compose_file", "--env-file", ".env",
                               "compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml",
                               "no configuration file provided", "invalid project name", "container name",
                               "container names", "folder name", "directory name", "parent directory",
                               "parent directories", "parent folder", "-p", "project", "called", "named"]
    static let pins = ["compose v1", "docker-compose v1", "compose 1.", "docker-compose 1.", "version 1 of",
                       "python docker-compose", "pip install docker-compose", "--compatibility",
                       "compatibility mode", "windows", "powershell", "cmd.exe", "docker stack", "stack deploy",
                       "swarm", "podman", "legacy docker-compose binary", "old python", "v1 compose", "compose v1's",
                       "docker-compose 1"]
    static let foreignWords = ["xcode", "xcodeproj", "npm", "package.json", "kubernetes", "kubectl", "namespace",
                               "gcloud", "gcp", "terraform", "gradle", "android studio", "github actions", "jetpack",
                               "virtualenv", "venv", "pyproject", "cargo", "maven", "helm", "dotenv package",
                               "load_dotenv", "process.env", "vite", "next.js"]
    static let parentWords = ["subdirectory", "subfolder", "sub-directory", "sub-folder", "parent directory",
                              "parent folder", "parent directories", "walks up", "walk up", "from inside",
                              "a level down", "levels down", "nested folder", "child folder", "child directory",
                              "walking up", "walked up", "a parent", "parent", "parents", "up the tree"]

    static func read(answer: String, context: String, earlier: ProjectScene?) -> ProjectScene {
        var scene = ProjectScene()
        let all = answer + "\n" + context
        let folded = Sentences.plain(all)
        // A fenced compose file (`services:` with `image:` or `build:`) is Compose too.
        let composeFile = (AnswerBlocks.split(all)).contains { block in
            guard case .code = block.kind else { return false }
            return block.lines.contains { $0.hasPrefix("services:") }
                && block.lines.contains { $0.contains("image:") || $0.contains("build:") }
        }
        let docker = (Words.containsAny(folded, dockerWords) || composeFile)
            && !(Words.containsAny(folded, notCompose) && !Words.containsAny(folded, ["docker"]))
        scene.ownMarker = docker && (Words.containsAny(folded, projectWords) || folded.contains(".env"))
        scene.aboutProjects = earlier?.aboutProjects == true || scene.ownMarker
        // "Compose v2 without `--compatibility`" names the flag to rule it out.
        let unpinned = ["without --compatibility", "no --compatibility", "not using --compatibility",
                        "not --compatibility"].reduce(folded) { $0.replacingOccurrences(of: $1, with: " ") }
        scene.pinned = Words.containsAny(unpinned, pins)
        scene.foreign = Words.containsAny(folded, foreignWords)
        scene.fileElsewhere = NameResolver.fileElsewhere(all)
        // "From the parent folder I run `-f sub/compose.yaml`" names a parent, but nothing is found by walking up.
        scene.parentDiscovery = Words.containsAny(folded, parentWords) && !scene.fileElsewhere
            && NameResolver.values(#"(?:^|\s)(-f|--file)[ =]"#, in: all).isEmpty
        // `container_name: web` sets a name; "with no `container_name:`" only names the key.
        scene.fixedContainerNames = all.range(of: #"container_name:[ \t]*[A-Za-z0-9$"']"#,
                                              options: .regularExpression) != nil
        // An `--env-file` the answer only suggests does not change the setup its statements are about.
        scene.envFileFlag = context.contains("--env-file")
        scene.defaultFilesAsked = ProjectNames.defaultFiles.filter {
            !FileNames.positions(of: $0, in: Sentences.plain(context)).isEmpty
        }
        let contextBlocks = AnswerBlocks.split(context)
        let answerBlocks = AnswerBlocks.split(answer)
        scene.services = Set((contextBlocks + answerBlocks).flatMap(services))
        scene.before = NameResolver.resolve(blocks: contextBlocks, context: contextBlocks.count,
                                            parent: scene.parentDiscovery)
        scene.after = NameResolver.resolve(blocks: contextBlocks + answerBlocks, context: contextBlocks.count,
                                           parent: scene.parentDiscovery)
        return scene
    }

    /// The service keys of a compose file shown in a fenced block.
    static func services(_ block: AnswerBlock) -> [String] {
        guard case .code = block.kind, let start = block.lines.firstIndex(where: { $0.hasPrefix("services:") }) else {
            return []
        }
        var found: [String] = []
        var indent: Int?
        for line in block.lines.dropFirst(start + 1) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            let depth = line.prefix { $0 == " " }.count
            if depth == 0 { break }
            if indent == nil { indent = depth }
            if depth == indent, trimmed.hasSuffix(":") { found.append(String(trimmed.dropLast())) }
        }
        return found
    }
}
