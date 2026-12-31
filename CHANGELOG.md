# Changelog

All notable changes to Crime Tycoon are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [0.2.0] - 2026-12-31

Rule-based automation so the weeks can run without the player giving orders every tick.

### Added

- Win and lose endings. Win when the Callow family holds all 8 districts. Lose when the family has no money and every family member is in jail. Both show a full-screen card with a New Game button. The rules live in `sim/sim.gd`; the weekly report carries a `result` field.
- Automation rules in `data/rules.json`: lie low when heat is high, hold cash below a floor, expand when funds are above a line, and put each free family member on the best-paying job they can do. Each rule has a switch and editable thresholds.
- Default rule set is on from the start, so a new game does not stall when the player does nothing.
- The rule engine (`apply_policy` in `sim/sim.gd`) runs at the end of each tick. Automatic orders never spend money while cash is held, never take a Vasko district, and never use the Expand job outside the Expand rule.
- One short report line per automated action, with the rule name and the reason (for example "Rule: Lie low. Heat in Galewick is 63, so Mara rested."). Lines appear in a new Automation section of the weekly paper.
- Rules tab in the UI: master switch, one switch per rule and large -/+ buttons for each threshold. A gold AUTOMATION ON bar sits under the tabs on every screen and opens the rules with one tap.
- Old saves without a policy get the default rules on load. Rules and thresholds are saved with the game.
- Headless tests for the endings and for automation: 32 tests in total (was 24).

## [0.1.0] - 2026-12-31

First playable. The weekly loop works end to end in a phone browser.

### Added

- Godot 4.5 project in GDScript with the simulation core (`sim/sim.gd`) kept apart from the UI (`ui/main.gd`).
- One-week tick with pause, normal and fast speed.
- World state: money, 8 invented districts with heat in three layers (city police, state police, national agency), a small price per product per district that moves with supply and demand, and district control.
- The Callow family: 6 characters with muscle, brains, charm, nerve, two traits each, opinion, ambition, secrets and memories.
- The Vasko family: a rival AI with 4 characters that acts every tick from the same action list as the player (work a job, expand, bribe, lie low).
- Three job types (protection racket, burglary, bribe) plus expand and lie low, all driven by `data/jobs.json`. Jobs have duration, required skills, payout, heat cost and a risk of injury or arrest.
- Trait effects driven by `data/traits.json`.
- Event cards driven by `data/events.json` (a nephew wants a crew, the captain wants a raise, a reporter has photos, an olive branch from the Vaskos).
- Weekly newspaper report ("The Vellich Ledger") with front page, rival watch, police blotter, market prices and family notices.
- UI: city map coloured by heat and holdings, family screen with character sheets, actions screen with crew and district pickers, event cards, weekly paper. Dark 2D style, large text, touch-friendly layout for portrait phones.
- Save and load to a local JSON file.
- Headless simulation tests (`tests/run_tests.gd`, 24 tests) and GitHub Actions CI.
- Web (HTML5) export preset and a GitHub Actions workflow that exports the web build and deploys it to GitHub Pages.
