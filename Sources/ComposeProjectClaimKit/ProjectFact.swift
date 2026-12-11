/// One general thing Compose does or does not do when it finds and names a project, measured on Compose 2.32.4.
/// A claim says Compose does it (`true`) or does not; it holds when that matches what Compose did.
public enum ProjectFact: String, Sendable, Hashable, CaseIterable {
    /// With several `-f` files, the last `name:` wins.
    case lastNameFieldWins
    /// Two folders with the same name get the same project (and share its containers).
    case sameFolderNameShares
    /// With two default file names in one folder, Compose merges them.
    case defaultFilesMerged
    /// With two default file names in one folder, Compose stops with an error.
    case defaultFilesError
    /// With two default file names in one folder, Compose prints a warning.
    case defaultFilesWarn
    /// Without a compose file in the current directory, Compose looks in parent directories.
    case parentSearch
    /// `.env` is read from the project directory (the compose file's folder), not the directory you run in.
    case dotenvFromProjectDirectory
    /// `--project-directory` changes where `.env` is read and the default project name.
    case projectDirectoryFlagMoves
    /// `--env-file` replaces the project `.env` (it is not read in addition).
    case envFileReplacesDotenv
    /// An `--env-file` path is relative to the current directory, not to the compose file.
    case envFileRelativeToWorkingDirectory
    /// `--env-file` can be given more than once.
    case envFileRepeatable
    /// `COMPOSE_FILE` can be set in `.env`.
    case composeFileInDotenv
    /// `COMPOSE_PROJECT_NAME` in `.env` sets the project name.
    case dotenvSetsProjectName
    /// `name:` can use `${VAR}` substitution.
    case nameFieldSubstitution
    /// Compose v2 names containers with hyphens (`<project>-<service>-1`).
    case hyphenatedContainerNames
    /// A project name may start with a digit (`-p 2024q4` is accepted).
    case leadingDigitAllowed
    /// The default project name is the directory you run the command in. Judged only where that is not the project
    /// directory: the file was found in a parent directory, or `-f` points into another folder.
    case nameFromWorkingDirectory

    /// What Compose did. `dotenvFromProjectDirectory` is not judged in a turn where the file is found in a parent
    /// directory: there a `.env` in the current directory is read first.
    public var truth: Bool {
        switch self {
        case .defaultFilesMerged, .defaultFilesError, .nameFromWorkingDirectory: false
        default: true
        }
    }
}
