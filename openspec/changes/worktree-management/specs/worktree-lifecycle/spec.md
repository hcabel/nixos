# Spec Delta

## Purpose

Owns the git working trees a task can run in — the layout a project keeps them
in, where a new one is placed and what it is called, and what must be true before
one is destroyed. This is state on disk, so it stays true with no desktop session
running at all.

## ADDED Requirements

### Requirement: Project layout

A project SHALL consist of a repository that holds no working tree of its own,
alongside one directory per working tree. No working tree SHALL be privileged
over the others.

#### Scenario: Every working tree is equally disposable

- **GIVEN** a project with three working trees
- **WHEN** any one of them is examined
- **THEN** none is reported as the project's primary tree
- **AND** each may be destroyed under the same conditions as the others

#### Scenario: The repository holds no files of its own

- **WHEN** the project's repository is examined
- **THEN** it has no checked-out files
- **AND** it is not itself a working tree

### Requirement: Working tree discovery

Working trees SHALL be discovered under the user's configured roots and
attributed to the project whose repository they share. An entry inside a project
that is not a working tree SHALL NOT be offered as one.

#### Scenario: Trees of one project are attributed to it together

- **GIVEN** a project with working trees `DEV` and `fix-login`
- **WHEN** the working trees are listed
- **THEN** both are reported as belonging to the same project

#### Scenario: The repository is never offered as a working tree

- **GIVEN** a project whose repository sits beside its working trees
- **WHEN** the working trees are listed
- **THEN** the repository is not among them

#### Scenario: A link to a working tree does not list it twice

- **GIVEN** a project contains a link pointing at one of its working trees
- **WHEN** the working trees are listed
- **THEN** that tree appears once, under its own directory

### Requirement: Working tree placement

A new working tree SHALL be placed in its project's directory, derived from where
the project's repository is rather than from the directory the user selected. Its
directory name SHALL be the chosen name with any path separators flattened, so a
new tree is never nested inside an existing one.

#### Scenario: A new tree is placed beside its siblings

- **GIVEN** a project whose working trees sit in `~/Projects/web-monorepo`
- **WHEN** the user branches a new tree named `fix-login` from any of them
- **THEN** it is created at `~/Projects/web-monorepo/fix-login`

#### Scenario: A separator in the name does not nest the directory

- **WHEN** the user branches a new tree whose name contains a path separator
- **THEN** the separator is flattened into the directory name
- **AND** the new tree is a direct child of the project's directory

### Requirement: Working tree naming

The name for a new working tree SHALL be produced by a configurable command that
receives what the user typed and returns the name to use, and that name SHALL be
used for both the branch and the directory. With no command configured, the typed
text SHALL be used unchanged.

#### Scenario: The configured command decides the name

- **GIVEN** a command that expands a ticket key into a full branch name
- **WHEN** the user submits `STB-123`
- **THEN** the command is run with `STB-123`
- **AND** the branch and directory are both named from its output

#### Scenario: Without a command the typed text is the name

- **GIVEN** no naming command is configured
- **WHEN** the user submits `fix-login`
- **THEN** the branch and directory are both named `fix-login`

#### Scenario: Nothing is resolved until submission

- **WHEN** the user is still typing a name
- **THEN** the naming command is not run
- **AND** no name or path is presented as though it had been decided

#### Scenario: A failing command creates nothing

- **GIVEN** the naming command exits with an error or returns no name
- **WHEN** the user submits
- **THEN** the failure is reported
- **AND** no directory, working tree or branch is created

### Requirement: Branch point of a new working tree

A new working tree's branch SHALL start at the commit checked out in the working
tree it was branched from, so that one task can be branched from another task's
branch rather than only from a default branch.

#### Scenario: Branching from a task branch

- **GIVEN** working tree `fix-login` has its own branch checked out
- **WHEN** the user branches a new tree from `fix-login`
- **THEN** the new branch starts at the commit `fix-login` has checked out
- **AND** not at the project's default branch

### Requirement: A name already in use is refused

Creating a working tree SHALL be refused, with nothing created, when the branch
or the directory the chosen name resolves to already exists.

#### Scenario: The branch already exists

- **GIVEN** the project already has a local branch of the chosen name
- **WHEN** the user submits that name
- **THEN** the collision is reported
- **AND** no directory, working tree or branch is created

#### Scenario: The directory already exists

- **GIVEN** the project's directory already contains an entry of the chosen name
- **WHEN** the user submits that name
- **THEN** the collision is reported
- **AND** the existing entry is left untouched

### Requirement: Destroying a working tree

Destroying a working tree SHALL remove its directory, its registration with the
project's repository, and its local branch. It SHALL NOT alter any remote.

#### Scenario: Every local trace is removed

- **GIVEN** working tree `fix-login` on a branch of the same name
- **WHEN** the user destroys it
- **THEN** its directory no longer exists
- **AND** the project no longer registers it as a working tree
- **AND** its local branch no longer exists

#### Scenario: The remote is left alone

- **GIVEN** the destroyed tree's branch was also pushed to a remote
- **WHEN** the user destroys the working tree
- **THEN** the remote branch still exists

### Requirement: Uncommitted and unpushed work is protected

Destroying a working tree SHALL be refused while it holds uncommitted changes or
commits present on no remote, unless the user confirms after being shown which of
the two applies.

#### Scenario: Uncommitted changes stop the deletion

- **GIVEN** a working tree with modified files that are not committed
- **WHEN** the user destroys it
- **THEN** the deletion does not proceed
- **AND** the user is told it holds uncommitted changes

#### Scenario: Commits on no remote stop the deletion

- **GIVEN** a working tree whose branch has commits present on no remote
- **AND** no uncommitted changes
- **WHEN** the user destroys it
- **THEN** the deletion does not proceed
- **AND** the user is told the branch has commits that exist only locally

#### Scenario: Confirming proceeds with the deletion

- **GIVEN** the user has been told what is at risk
- **WHEN** the user confirms
- **THEN** the working tree, its registration and its local branch are removed

#### Scenario: Declining leaves everything in place

- **GIVEN** the user has been told what is at risk
- **WHEN** the user declines
- **THEN** the directory, the working tree and the branch are all left as they
  were

### Requirement: A project keeps its last working tree

Destroying a project's only remaining working tree SHALL be refused, so that a
project is never left holding a repository with no working tree to branch from.

#### Scenario: The last tree cannot be destroyed

- **GIVEN** a project with exactly one working tree
- **WHEN** the user destroys it
- **THEN** the refusal is reported
- **AND** the working tree is left in place

#### Scenario: Destroying down to one is allowed

- **GIVEN** a project with three working trees
- **WHEN** the user destroys two of them
- **THEN** both are removed
- **AND** the remaining one can still be branched from

### Requirement: A project outside the layout cannot be branched

Branching SHALL be refused for a project whose repository holds its own working
tree, because the new tree's place cannot be derived without nesting it inside
that tree.

#### Scenario: An unconverted checkout refuses to branch

- **GIVEN** a repository whose working tree sits at its own root
- **WHEN** the user branches a new tree from it
- **THEN** the refusal names the layout as the reason
- **AND** nothing is created inside the existing working tree
