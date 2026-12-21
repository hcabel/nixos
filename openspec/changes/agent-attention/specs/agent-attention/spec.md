# Spec Delta

## Purpose

Tells the user, at a glance and per task environment, whether a coding agent is
blocked on a decision, has finished, or is still working — so that running
several agents at once does not require watching them.

## ADDED Requirements

### Requirement: Agent events are attributed to an environment

Every agent lifecycle event SHALL be attributed to the task environment that
contains the window the agent is running in, and attribution SHALL follow the
window if it is moved to another environment.

#### Scenario: Two agents in different environments

- **GIVEN** an agent is running in environment 1 and another in environment 3
- **WHEN** the agent in environment 3 emits an event
- **THEN** only environment 3's attention level changes

#### Scenario: Attribution follows a moved window

- **GIVEN** an agent is running in a window that the user moves from environment
  1 to environment 2
- **WHEN** that agent emits an event
- **THEN** it is attributed to environment 2

#### Scenario: An unattributable event is discarded

- **WHEN** an event arrives from an agent with no window in any environment
- **THEN** no environment's attention level changes
- **AND** no error is surfaced to the user

### Requirement: Attention levels

Each environment SHALL carry exactly one attention level at a time, drawn from:
blocked on the user, finished, working, or none. The levels SHALL be ordered so
that *blocked* is distinguishable from *finished*, because the first requires an
action and the second only an acknowledgement.

#### Scenario: Blocked on a decision

- **WHEN** an agent requests permission to act, asks a question, or fails with
  an error that ends its turn
- **THEN** its environment's level becomes blocked on the user

#### Scenario: Finished

- **WHEN** an agent completes its turn, or a background agent it started
  completes
- **THEN** its environment's level becomes finished

#### Scenario: Working

- **WHEN** the user submits a new prompt to an agent
- **THEN** its environment's level becomes working
- **AND** any previous blocked or finished level is replaced

### Requirement: Repeated events do not re-announce

Attention SHALL be a level rather than a stream: receiving the same kind of
event repeatedly SHALL leave an environment in the state it is already in, and
SHALL NOT produce a new alert of any kind.

#### Scenario: Repeated permission requests

- **GIVEN** environment 2 is already blocked on the user
- **WHEN** three further permission requests arrive for it
- **THEN** environment 2 remains blocked on the user
- **AND** nothing is announced again

#### Scenario: Idling does not escalate a finished environment

- **GIVEN** environment 2 has finished and the user has not responded
- **WHEN** the agent reports that it is still waiting for input
- **THEN** environment 2 remains finished
- **AND** it is not promoted to blocked on the user

### Requirement: Focusing an environment clears its attention

Focusing an environment SHALL clear its attention level, because looking at it
is the acknowledgement. An environment the user is already in SHALL never
accumulate attention.

#### Scenario: Clearing by focusing

- **GIVEN** environment 2 is blocked on the user and environment 1 is current
- **WHEN** the user switches to environment 2
- **THEN** environment 2's level becomes none

#### Scenario: Events for the current environment do not flag it

- **GIVEN** environment 2 is current
- **WHEN** an agent in environment 2 requests permission
- **THEN** environment 2 is not flagged

### Requirement: Attention is shown on the environment indicator

Each environment's indicator in the bar SHALL convey its attention level without
any interaction, and the levels SHALL be distinguishable from one another by
form and not by colour alone.

#### Scenario: Telling two flagged environments apart

- **GIVEN** environment 1 is blocked on the user and environment 3 has finished
- **WHEN** the user looks at the bar
- **THEN** the two indicators differ in form, not only in colour
- **AND** environments with no attention are visibly unflagged

#### Scenario: Attention is visible without opening anything

- **WHEN** an environment that is not current becomes blocked on the user
- **THEN** its indicator reflects that with no panel opened and no interaction

### Requirement: Attention detail is available on request

The user SHALL be able to open a view listing every environment with its label
and its agent's state, for when the indicator alone is not enough.

#### Scenario: Listing environments and their agents

- **WHEN** the user opens the attention view
- **THEN** every environment is listed with its label and current attention level

### Requirement: Attention survives a shell restart

Per-environment attention SHALL survive a restart of the desktop shell, so that
reloading the shell does not silently discard the fact that an agent is waiting.

#### Scenario: Reload preserves flags

- **GIVEN** environment 2 is blocked on the user
- **WHEN** the desktop shell restarts
- **THEN** environment 2 is still shown as blocked on the user

### Requirement: Agent notifications are not also delivered as desktop notifications

The agent SHALL NOT raise desktop notifications for the events that this
capability already surfaces, so the same fact is reported once.

#### Scenario: No duplicate toast

- **WHEN** an agent requests permission
- **THEN** its environment is flagged
- **AND** no notification appears in the notification centre or as a toast

#### Scenario: Other applications are unaffected

- **WHEN** a chat application raises a notification
- **THEN** it appears as a toast and in the notification centre as it does today
