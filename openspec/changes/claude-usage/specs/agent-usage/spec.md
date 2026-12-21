# Spec Delta

## Purpose

Shows how much of the coding agent's subscription quota has been spent — the
rolling five-hour window and the weekly one — as an ambient readout in the
desktop bar, so that the limit is seen before it is hit rather than discovered
by being refused.

## ADDED Requirements

### Requirement: Both rate-limit windows are shown

The desktop bar SHALL show the fraction consumed of both the rolling five-hour
window and the weekly window, each as a labelled meter with its percentage, so
that the two are distinguishable from one another without interaction.

#### Scenario: Both windows have a reading

- **GIVEN** the agent has reported both windows
- **WHEN** the user looks at the bar
- **THEN** both windows are shown, each labelled and each with its own meter and
  percentage

#### Scenario: Only one window has a reading

- **GIVEN** a reading exists for the weekly window but not the five-hour one
- **THEN** the weekly window is shown with its figure
- **AND** the five-hour window reads as empty rather than disappearing, so the
  readout does not change shape as windows come and go

### Requirement: No reading means no readout

The readout SHALL NOT appear at all while neither window has a usable reading,
rather than showing zero. An empty meter means quota that has not been spent,
which is not the same fact as having nothing to report.

#### Scenario: Before the first reading

- **GIVEN** no agent has reported usage since the shell started
- **THEN** no usage readout appears in the bar

#### Scenario: An account that reports no limits

- **GIVEN** the agent is configured in a way that reports no rate limits at all
- **WHEN** an agent runs and completes a turn
- **THEN** no usage readout appears
- **AND** nothing is reported to the user as an error

### Requirement: A reading never moves backwards within a window

While a window is the same window, the figure shown SHALL never decrease.
Several agents report independently and an idle one can report a figure from
some time ago, so the most recently reported figure is not necessarily the
truest one.

#### Scenario: A stale lower figure arrives

- **GIVEN** the five-hour window is shown at 60%
- **WHEN** an agent reports 40% for that same window
- **THEN** the readout stays at 60%

#### Scenario: A higher figure arrives

- **GIVEN** the five-hour window is shown at 60%
- **WHEN** an agent reports 72% for that same window
- **THEN** the readout moves to 72%

### Requirement: A window reads empty once it has reset

A window whose reset time has passed SHALL read as empty, whether or not
anything has reported since. Usage falling to nothing at the end of a window is
the one case where the figure legitimately decreases, and it happens on a clock
rather than in response to an agent.

#### Scenario: The reset time passes with nothing running

- **GIVEN** the five-hour window is shown at 80% and resets at a known time
- **WHEN** that time passes with no agent running
- **THEN** the five-hour window reads as empty
- **AND** the weekly window keeps its figure, since its own reset is unrelated

#### Scenario: A new window begins

- **GIVEN** a window has reset and reads as empty
- **WHEN** an agent reports a figure for the new window
- **THEN** that figure is shown, however low it is

### Requirement: The reading survives having nothing running

The last reading SHALL persist across a shell reload and across periods with no
agent running, since usage inside a window does not change on its own and an
agent is not running most of the time.

#### Scenario: The shell reloads

- **GIVEN** both windows have a reading
- **WHEN** the desktop shell reloads or restarts
- **THEN** the same figures are shown again, without waiting for an agent to
  report

### Requirement: Pressure is legible without reading the number

The readout SHALL change appearance as a window approaches exhaustion, so that
a nearly spent window is distinguishable from a mostly unspent one at a glance.

#### Scenario: A window climbs towards its limit

- **GIVEN** a window is shown well below its limit
- **WHEN** its figure climbs close to exhaustion
- **THEN** the readout's appearance changes to mark it, without the user having
  to read the digits

### Requirement: Usage is reported once, not per task environment

Usage SHALL be shown once for the whole session, not per task environment. The
quota belongs to the account, so attributing it to the environment that happens
to be in front would misreport it.

#### Scenario: Agents running in several environments

- **GIVEN** agents are running in more than one task environment
- **WHEN** any of them consumes quota
- **THEN** one readout reflects the total
- **AND** moving between environments does not change the figures shown

### Requirement: The reading comes from the agent, not from a second channel

The reading SHALL be obtained from the agent's own reporting. The desktop shell
SHALL NOT require credentials of its own, and SHALL NOT contact any service, to
know how much quota has been spent.

#### Scenario: The agent is the only source

- **WHEN** usage is shown in the bar
- **THEN** no request was made by the shell to obtain it
- **AND** no credential was read by the shell to obtain it

### Requirement: The agent's own interface reports the same figures

The agent's interface SHALL show the same two percentages it reports to the
shell, so that the bar and the terminal cannot disagree about how much is left.

#### Scenario: Both figures are available

- **GIVEN** the agent has a reading for both windows
- **THEN** its interface shows both percentages

#### Scenario: No figures are available

- **GIVEN** the agent has no reading for either window
- **THEN** its interface reports nothing about usage rather than reporting zero
