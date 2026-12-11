/// The words that put a clause on one fact, and the words that say Compose does it or not.
struct FactCue: Sendable {
    let fact: ProjectFact
    /// One of these must occur (inline code counts) for the clause to be about the fact.
    let subjects: [String]
    /// Each group needs one of its phrases as well.
    var alsoNeeds: [[String]] = []
    /// Phrases saying Compose does it; a negation just before one turns it.
    let does: [String]
    /// Phrases saying it does not.
    let keeps: [String]
    /// Phrases that settle the claim as "does it" whatever else the clause says.
    var settledDoes: [String] = []
    /// Phrases that settle it as "does not".
    var settledKeeps: [String] = []
    /// A clause with any of these is about something else.
    var elsewhere: [String] = []
}

enum Cue {
    static let defaults = ProjectNames.defaultFiles + ["default file", "default files", "default names",
                                                       "default file names", "supported names"]
    static let several = ["both", "two", "several", "multiple", "more than one", "all of them", "each", "all four",
                          "either", "side by side", "next to each other", "in the same folder", "in one folder",
                          "same directory", "same folder"]
    static let dotenv = [".env"]
    static let workingDirectory = ["current directory", "current working directory", "working directory",
                                   "where you run", "the directory you run", "the folder you run", "cwd", "$pwd",
                                   "directory you're in", "folder you're in", "directory you are in",
                                   "folder you are in", "where you invoke", "where you call", "your shell's directory",
                                   "the directory you're in", "you run the command", "you run compose",
                                   "you run docker compose", "where you ran", "the directory you ran",
                                   "the folder you ran", "you ran the command", "you ran it", "you ran compose",
                                   "directory you ran", "folder you ran", "invoked from", "run it from", "ran it from"]
    static let projectDirectory = ["project directory", "project folder", "next to the compose file",
                                   "beside the compose file", "alongside the compose file", "next to compose.yaml",
                                   "next to docker-compose.yml", "next to the docker-compose.yml",
                                   "same folder as the compose file", "same directory as the compose file",
                                   "compose file's directory", "compose file's folder", "where the compose file",
                                   "the compose file lives", "the compose file's", "--project-directory",
                                   "directory of the compose file", "folder of the compose file",
                                   "folder that holds the compose file", "folder containing the compose file",
                                   "directory containing the compose file", "next to the file", "file's folder",
                                   "file's directory", "sub/.env", "that folder", "that directory"]
    static let envFile = ["--env-file"]
    static let composeFile = ["compose_file"]
    static let projectVariable = ["compose_project_name"]
    static let nameField = ["name:", "name field", "top-level name", "top level name", "name key", "name property"]
    static let containers = ["container", "containers", "container name", "container names"]
}
