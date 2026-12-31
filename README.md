# Crime Tycoon

A management game about a criminal family in Port Vellich, an invented city. You are the boss: you read the city, pick the jobs and pick the people. You never hold the gun.

**Play in a phone browser:** https://dirtymangotini-byte.github.io/crime-tycoon/

Current version: **0.2.0** (rule-based automation and win/lose endings). See [CHANGELOG.md](CHANGELOG.md) and the approved design in [docs/design.md](docs/design.md).

Everything in the game is invented: city, districts, families and people. No real places or real people.

## What v0.2 does

- **Endings**: hold all 8 districts to win. Lose when the family has no money and every family member is in jail. The card has a New Game button.
- **Automation rules** (`data/rules.json`): lie low when heat is high, hold cash below a floor, expand when funds are above a line, and put free family members on the best-paying job they can do. All four are on by default, so weeks run without the player giving orders.
- **Rules tab**: turn the whole automation or one rule on and off, and change each threshold with large -/+ buttons. A gold AUTOMATION bar under the tabs shows the state on every screen and opens the rules with one tap.
- **Automation report**: each automatic action writes one line into the weekly paper ("Rule: Lie low. Heat in Galewick is 63, so Mara rested.").

## What v0.1 does

- One game week per tick. Pause, normal and fast speed.
- 8 districts, each with heat in three layers (city police, state police, national agency) and a price per product (protection fees, stolen goods, political favors) that moves with supply and demand.
- Your family, the Callow family: 6 characters with muscle, brains, charm, nerve, traits, opinion, ambition, secrets and memories.
- One rival family, the Vaskos: 4 characters and an AI that acts every week from the same action list you have (work a job, expand, bribe, lie low).
- Three job types: protection racket, burglary (theft) and bribe (political). Plus two extra actions: expand and lie low. Each job has a duration, required skills, payout, heat cost and a risk of injury or arrest.
- Event cards with choices (a nephew wants a crew, the captain wants a raise, a reporter has photos, an olive branch from the Vaskos).
- A weekly newspaper, The Vellich Ledger, with the front page, rival watch, police blotter, market prices and family notices.
- Save and load to a local JSON file (works in the browser through the game's local storage).

Screenshots of the v0.1 playtest on a 390x844 phone viewport are in the chat report that came with this milestone. The last headless test run is saved in [docs/test-run.txt](docs/test-run.txt).

## How to play

1. **City**: tap a district to see its heat, prices and owner.
2. **Actions**: pick an action, a district and one or more free family members. The panel shows the success chance, payout, heat and risk. Press **START**.
3. Press **PLAY** or **FAST** to end weeks. **PAUSE** stops the clock at any time; you can still queue orders while paused.
4. Read **Paper** for what happened. Answer event cards when they slide in.
5. **Family**: tap a character to see the full sheet.

Goal: hold all 8 districts. A protection racket claims an open district when it succeeds, and held districts pay racket income every week. Watch the price of stolen goods: flood a district with loot and the price falls for everyone, including the Vaskos.

## Project layout

```
project.godot          Godot 4.5 project (720x1280 portrait, gl_compatibility renderer)
export_presets.cfg     Web export preset (single-threaded, no special headers needed)
data/                  Game content as plain JSON. Edit these to add content.
  city.json            City, districts, products, base prices, racket income
  characters.json      Families and characters (skills, traits, opinion, ...)
  jobs.json            Jobs and instant actions (duration, skills, payout, heat, risk)
  rules.json           Automation rules: switches, thresholds and their editable fields
  traits.json          Trait effects and descriptions
  events.json          Event cards, choices and effects
sim/sim.gd             Simulation core: plain data + static functions, no UI code
ui/main.gd             Playable UI built in GDScript (city, family, actions, paper, rules, events)
ui/main.tscn           Main scene
tests/run_tests.gd     Headless unit tests for the simulation (32 tests)
tools/balance.gd       Balance helper: prints how fast the rival grows in an idle world
tools/ui_probe.gd      Developer probe for the UI scene (not part of the game)
docs/test-run.txt      Output of the last headless test run
.github/workflows/     CI (tests) and Pages (test, export web, deploy)
```

### Data-driven content

- **New character**: add an entry to `data/characters.json` with `faction` `"player"` or `"rival"`, four skills and any traits from `data/traits.json`. The UI lists it automatically.
- **New job**: add an entry to `data/jobs.json`. `required` holds skill weights, `difficulty` is the crew power needed for even odds, `product` ties the payout to a district price, `claim` makes success take the district, `heat_relief` cools heat instead of adding it.
- **New event**: add an entry to `data/events.json` with `weight`, `min_week` and `choices`. Choice `effects` support `money`, `rival_money`, `heat_all`, `heat_hot`, `heat_own`, `opinion` and `skill`.
- **New trait**: add an entry to `data/traits.json`. Keys: `success`, `tag_success`, `payout`, `heat`, `injury`, `arrest`.
- **New automation rule**: add an entry to `data/rules.json` with `id`, `name`, `desc`, `kind`, `enabled` and `fields`. `fields` lists the editable thresholds (key, label, min, max, step, fmt). The UI builds the switches and buttons from this list. New kinds need a branch in `apply_policy` in `sim/sim.gd`. A job with `"auto": false` in `data/jobs.json` is left out of the Work jobs rule (used by Expand).

## Run, test and export

The game needs Godot **4.5.1** (any 4.5.x should work). Engine binaries and export templates are never committed; download them where you need them.

```bash
# Run the simulation tests without a display
godot --headless --path . -s res://tests/run_tests.gd

# Balance helper (optional)
godot --headless --path . -s res://tools/balance.gd

# Export the web build (needs the web export templates installed for 4.5.1)
godot --headless --path . --export-release "Web" build/web/index.html

# Serve the web build locally for a phone test
python3 -m http.server 3000 --directory build/web
```

Install export templates to `~/.local/share/godot/export_templates/4.5.1.stable/` (Linux) or the matching folder on Windows/macOS. In CI the workflow downloads Godot and the templates, then runs the same steps.

The web export is single-threaded (`variant/thread_support=false`), so it runs on GitHub Pages without cross-origin isolation headers.

## Continuous integration and deployment

- `.github/workflows/ci.yml` runs the headless simulation tests on every push and pull request.
- `.github/workflows/pages.yml` runs the tests, exports the web build and deploys it to GitHub Pages (`https://dirtymangotini-byte.github.io/crime-tycoon/`).

## Not in v0.2

Windows `.exe` release, sound, titles and seats, secrets and plots, politics and elections, family tree and succession, full crime list and difficulty settings come in later milestones.
