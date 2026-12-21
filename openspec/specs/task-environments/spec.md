# task-environments Specification

## Purpose

Groups the windows belonging to one task — agent, editor, terminals, background
jobs — into a task environment bound to a working directory, so that several
tasks can run side by side with the same layout and the same keys in each.

## Requirements

### Requirement: Environment addressing

Each task environment SHALL own a block of nine numbered slots that is disjoint
from every other environment's. A given workspace SHALL belong to exactly one
environment and exactly one slot within it, and that mapping SHALL be stable for
as long as the environment exists.

#### Scenario: Slots of different environments do not collide

- **WHEN** a window is placed in slot 3 of environment 1 and another in slot 3 of
  environment 2
- **THEN** the two windows occupy different workspaces
- **AND** neither is visible while the other's environment is in front

#### Scenario: The current environment is known from the focused workspace

- **WHEN** any workspace belonging to environment 2 is focused
- **THEN** the system reports environment 2 as current
- **AND** reports which of its nine slots is focused

### Requirement: Environment working directory

Each environment SHALL be bound to one working directory, chosen when the
environment is created, and SHALL be labelled with that directory's base name.

#### Scenario: Label derives from the directory

- **WHEN** an environment is created for `~/aive/STB-123-fix-login`
- **THEN** it is labelled `STB-123-fix-login`
- **AND** no separate naming step is required

### Requirement: Slot roles

Three slots in every environment SHALL carry a fixed role — agent, editor and
terminal — and the same slot number SHALL carry the same role in every
environment. The remaining slots SHALL carry no role and impose no layout.

#### Scenario: Roles are identical across environments

- **WHEN** the user focuses the editor slot in environment 1 and later in
  environment 3
- **THEN** the same slot number is used in both cases

#### Scenario: Unnamed slots stay free

- **WHEN** the user opens a window in a slot carrying no role
- **THEN** the window is placed there with no role-specific behavior applied

### Requirement: Role launch on focus

Focusing a role slot that holds no windows SHALL launch that role's application
with the environment's working directory as its working directory, and the
launched window SHALL open in the focused slot.

#### Scenario: Editor opens in the environment's worktree

- **GIVEN** environment 2 is bound to `~/aive/STB-123-fix-login` and its editor
  slot is empty
- **WHEN** the user focuses the editor slot
- **THEN** the editor launches with `~/aive/STB-123-fix-login` as its working
  directory
- **AND** its window appears in that slot rather than wherever the compositor
  would otherwise place it

#### Scenario: Re-focusing a populated slot launches nothing

- **GIVEN** the editor slot already holds a window
- **WHEN** the user focuses that slot
- **THEN** the existing window is focused and no second instance is launched

#### Scenario: Closing a role's application leaves the slot reusable

- **GIVEN** the user has closed the editor in environment 2
- **WHEN** the user focuses the editor slot again
- **THEN** the editor is launched again in the environment's working directory

### Requirement: Slot navigation within an environment

Slot keybinds SHALL act on the current environment rather than on absolute
workspaces, so the same key reaches the same role regardless of which
environment is in front.

#### Scenario: The same key reaches the agent in every environment

- **GIVEN** environment 3 is current
- **WHEN** the user presses the agent slot's key
- **THEN** the agent slot of environment 3 is focused, not that of any other
  environment

### Requirement: Environment navigation

The user SHALL be able to move to the previous or next environment in a stable
order, and SHALL arrive at a populated slot of that environment rather than an
arbitrary empty one.

#### Scenario: Switching to an environment lands somewhere useful

- **GIVEN** environment 2 has windows in its agent and editor slots
- **WHEN** the user switches from environment 1 to environment 2
- **THEN** a slot holding windows is focused

#### Scenario: Arriving in an empty environment opens a terminal

- **GIVEN** environment 2 is bound to a directory but holds no windows
- **WHEN** the user switches to environment 2
- **THEN** its terminal slot is focused with a terminal launched there
- **AND** no agent is started

#### Scenario: Order is stable

- **WHEN** the user moves to the next environment and then back to the previous
  one
- **THEN** the originally focused environment is current again

### Requirement: Moving a window within the grid

The user SHALL be able to move the focused window to another slot of the current
environment, or to the same slot of another environment, without the window
being lost or the view following it unexpectedly.

#### Scenario: Moving a window to another slot

- **WHEN** the user moves the focused window to a different slot of the current
  environment
- **THEN** the window leaves the current slot and appears in the target slot

#### Scenario: Moving a window to another environment

- **WHEN** the user moves the focused window to the adjacent environment
- **THEN** the window is placed in the corresponding slot of that environment
- **AND** it is no longer visible in the environment it left

### Requirement: Environment creation

Creating an environment SHALL be a single action that selects a working
directory from the user's configured project roots, allocates an unused
environment, and leaves the user in that environment's agent slot with the agent
launched.

#### Scenario: Creating an environment from a directory

- **WHEN** the user invokes environment creation and selects a directory
- **THEN** an unused environment is allocated and bound to that directory
- **AND** its agent slot is focused with the agent launched there

#### Scenario: Only existing directories are offered

- **WHEN** the directory picker is open
- **THEN** it lists only directories that already exist under the configured
  roots
- **AND** selecting one never creates a directory or a git worktree

#### Scenario: No environment available

- **WHEN** every environment is already in use and the user invokes creation
- **THEN** the system reports that no environment is free
- **AND** no existing environment is reused or overwritten

### Requirement: Environment teardown

An environment SHALL be removable only once it holds no windows, so that closing
one never destroys work still open in it.

#### Scenario: Removing an empty environment

- **GIVEN** environment 2 holds no windows in any slot
- **WHEN** the user removes it
- **THEN** its directory binding is dropped and it becomes available again

#### Scenario: Refusing to remove an occupied environment

- **GIVEN** environment 2 still holds windows
- **WHEN** the user removes it
- **THEN** the request is refused and no window is closed

### Requirement: Environment state survives a shell restart

Environment identity, membership and directory bindings SHALL survive a restart
of the desktop shell, so that reloading the shell never scatters a running
task's windows or loses which worktree an environment belongs to.

#### Scenario: Shell reload preserves the grid

- **GIVEN** three environments are in use, each bound to a directory
- **WHEN** the desktop shell restarts
- **THEN** the same three environments are reported, with the same windows and
  the same directory bindings

### Requirement: Environment list in the bar

The bar SHALL show which environments exist and which one is current, at all
times and without any interaction.

#### Scenario: Current environment is distinguishable

- **GIVEN** three environments are in use
- **WHEN** the user looks at the bar
- **THEN** all three are shown and the current one is visually distinct from the
  others

#### Scenario: Current environment is identified by its task

- **WHEN** an environment is current
- **THEN** its label is shown, so the task it belongs to can be told apart from
  the others without opening anything

### Requirement: New terminals open in the environment's directory

Opening a terminal while inside an environment SHALL start it in that
environment's working directory, replacing the existing behavior of inheriting
the focused terminal's directory.

#### Scenario: Terminal starts in the worktree

- **GIVEN** environment 2 is bound to `~/aive/STB-123-fix-login`
- **WHEN** the user opens a terminal anywhere in environment 2
- **THEN** the terminal starts in `~/aive/STB-123-fix-login`

#### Scenario: Outside any environment the previous behavior is kept

- **GIVEN** the focused window is not part of any environment
- **WHEN** the user opens a terminal
- **THEN** it starts in the focused terminal's directory as it does today
