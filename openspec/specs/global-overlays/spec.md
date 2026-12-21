# global-overlays Specification

## Purpose

Keeps the windows that belong to no particular task — the browser, the chat
client — in one place outside the task grid, reachable by the same key from
every task environment instead of occupying a numbered slot in one of them.

## Requirements

### Requirement: Global windows live outside the grid

Windows designated as global SHALL live outside every task environment and SHALL
NOT occupy any environment's slot.

#### Scenario: A global window is absent from the grid

- **WHEN** the browser is running as a global window
- **THEN** no environment reports it among the windows in its slots
- **AND** no environment's slot is consumed by it

#### Scenario: Removing an environment never affects a global window

- **GIVEN** the browser is running as a global window
- **WHEN** the user removes an environment
- **THEN** the browser keeps running and stays reachable

### Requirement: Global windows are reachable from anywhere

Each global window SHALL be reachable by its own keybind from any task
environment, and that keybind SHALL behave identically regardless of which
environment is in front.

#### Scenario: Reaching the browser from any environment

- **GIVEN** environment 3 is current
- **WHEN** the user presses the browser key
- **THEN** the browser is shown

#### Scenario: Dismissing returns to the same place

- **GIVEN** the user was in the editor slot of environment 3 and showed the
  browser
- **WHEN** the user presses the browser key again
- **THEN** the browser is hidden
- **AND** the editor slot of environment 3 is focused again

### Requirement: Leaving for a task puts the overlay away

A raised global window SHALL be hidden when the user moves to a task workspace,
so it does not stay in front of whatever is switched to next. It SHALL fill the
work area while raised, rather than being inset as a scratchpad is.

#### Scenario: Switching tasks dismisses the overlay

- **GIVEN** the browser is raised over environment 2
- **WHEN** the user focuses a slot in environment 3
- **THEN** the browser is no longer shown
- **AND** that slot of environment 3 is focused

#### Scenario: A raised overlay is not inset

- **WHEN** a global window is shown
- **THEN** it occupies the same area a tiled window would, rather than a
  smaller centred region

### Requirement: Showing a global window preserves the current environment

Showing or hiding a global window SHALL NOT change which environment is current.

#### Scenario: The bar keeps showing the underlying environment

- **GIVEN** environment 2 is current
- **WHEN** the user shows the chat client
- **THEN** the system still reports environment 2 as current
- **AND** the bar still shows environment 2 as the current one

### Requirement: Only designated applications are global

Being global SHALL apply to the browser and chat windows opened for that
purpose, and SHALL NOT pin every window of those applications. A browser window
opened while working in an environment SHALL open in that environment.

#### Scenario: A new browser window is not captured

- **GIVEN** the browser is already running as a global window
- **WHEN** the user opens a browser window from within environment 2
- **THEN** that window opens in environment 2 as an ordinary window

### Requirement: Global windows are started at login

The designated global windows SHALL be started when the session starts, placed
directly into their global position, and SHALL NOT steal focus from whatever the
session opens with.

#### Scenario: Login places the globals without disturbing the view

- **WHEN** the session starts
- **THEN** the browser and chat client are running in their global positions
- **AND** the initially focused workspace is unchanged by them
