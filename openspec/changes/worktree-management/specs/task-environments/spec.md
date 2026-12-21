# Spec Delta

## ADDED Requirements

### Requirement: Environment removal

Removing an environment SHALL close the windows it holds and drop its directory
binding. Open windows SHALL NOT block removal: what protects unfinished work is
the check on the working tree's uncommitted and unpushed state, not the presence
of a window.

#### Scenario: Removing an empty environment

- **GIVEN** environment 2 holds no windows in any slot
- **WHEN** the user removes it
- **THEN** its directory binding is dropped and it becomes available again

#### Scenario: Removing an occupied environment closes its windows

- **GIVEN** environment 2 still holds windows
- **WHEN** the user removes it
- **THEN** those windows are closed
- **AND** its directory binding is dropped and it becomes available again

#### Scenario: Removing the current environment lands in the previous one

- **GIVEN** the user is focused in environment 2, which is not the first in the
  environment order
- **WHEN** the user removes environment 2
- **THEN** the environment before it in that order becomes current

#### Scenario: Removing another environment does not move the view

- **GIVEN** the user is focused in environment 1
- **WHEN** the user removes environment 3
- **THEN** environment 1 is still current
- **AND** the focused slot is unchanged

## MODIFIED Requirements

### Requirement: Environment creation

Creating an environment SHALL be a single action that selects a working tree from
the user's configured project roots and leaves the user in that environment's
agent slot with the agent launched. A working tree that already has an
environment SHALL be switched to rather than given a second one; only a tree with
no environment SHALL allocate an unused one.

#### Scenario: Creating an environment from a directory

- **WHEN** the user invokes environment creation and selects a directory
- **THEN** an unused environment is allocated and bound to that directory
- **AND** its agent slot is focused with the agent launched there

#### Scenario: Selecting a working tree that already has an environment

- **GIVEN** environment 2 is bound to `~/Projects/web-monorepo/fix-login`
- **WHEN** the user selects that working tree again
- **THEN** environment 2 is switched to
- **AND** no second environment is allocated for the same directory

#### Scenario: Only existing directories are offered

- **WHEN** the directory picker is open
- **THEN** it lists only directories that already exist under the configured
  roots
- **AND** selecting one to enter it never creates a directory or a git worktree

#### Scenario: No environment available

- **WHEN** every environment is already in use and the user invokes creation
- **THEN** the system reports that no environment is free
- **AND** no existing environment is reused or overwritten

## REMOVED Requirements

### Requirement: Environment teardown

**Reason**: Its premise is inverted rather than adjusted. The requirement made
emptiness a precondition of removal — "removable only once it holds no windows"
— on the grounds that closing an environment must never destroy work still open
in it. With a working tree behind the environment, the work that needs protecting
is the uncommitted and unpushed kind, which is now checked directly against the
repository; a window is no longer evidence of anything worth keeping. Keeping the
requirement and editing its scenarios would leave a scenario named "Refusing to
remove an occupied environment" asserting that nothing is refused.

**Migration**: Replaced by `Environment removal` in this same capability, which
closes the windows instead of refusing, and by `Uncommitted and unpushed work is
protected` and `A project keeps its last working tree` in `worktree-lifecycle`,
which are where removal can now be refused.
