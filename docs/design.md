# Crime Tycoon: game design

Working title. A management game for Windows, built in Godot 4. Web build comes first so Mango can playtest on a phone; Windows .exe ships after.

## 1. Intent and why

You are the boss of a criminal family in one city. You see the whole map, pick the jobs and pick the people. You never hold the gun. Over time you turn street crime into political power: your crews, fronts and friends in office hold the city together, while rival families, companies, police and parties all play the same game at the same time.

The depth comes from people. Every boss, lieutenant, cop, judge, politician and company owner is a character with traits, skills, opinions, secrets and grudges, in the spirit of Crusader Kings 2. Characters lead crews, hold titles, plot, betray and get succeeded by heirs.

## 2. Goals

- A living world: rival factions act on the same rules as the player and get stronger while the player waits.
- People over spreadsheets: every effect runs through a named character with a motive.
- A full spectrum of crime: protection, loans, robbery, smuggling, fraud, cyber, laundering, corporate crime and political corruption all sit in one economy.
- Politics with teeth: elections, laws, police budgets and four layers of government react to what the player and rivals do.
- Runs on a modest Windows PC. Event-driven where possible, no network, single player, saves on the local machine.
- English first, with text kept ready for translation. Large readable UI, keyboard and mouse.

## 3. Non-goals for v1

- No online multiplayer, no accounts, no cloud saves.
- No 3D graphics and no hand-animated art. Clean 2D map, cards and panels.
- No real cities, real people or real organisations. Every name and place is invented.
- No endless balancing before the core loop is fun.

## 4. The game loop

Time moves in weekly ticks. A tick runs the world: income, job progress, plots, police, politics, AI factions, events. The player can pause at any time and queue orders.

Core loop:
1. Read the city: money, heat, people, politics.
2. Pick a plan: a job, a takeover, a bribe, a plot.
3. Assign a character and a crew.
4. Pay the cost in money, heat and time.
5. The world answers. New opportunities and new problems appear.

Win condition: the family controls the city at every layer (street, city hall, state, national). Losing: no heir and no money. The game can also be played as a long sandbox.

## 5. Systems

### 5.1 Characters

Every character has:
- Four skills from 0 to 100: muscle, brains, charm, nerve.
- Traits: greedy, loyal, paranoid, reckless, honourable, ruthless, charming, coward. Traits colour AI choices and event options.
- Opinion of the player from -100 to +100, with visible memory entries ("paid me a bonus", "gave the docks to my rival", "insulted me at the table").
- Ambition from 0 to 100. High ambition plus a title or a seat means the character wants more.
- Secrets, 1 to 3 each. An affair, a debt, a fixed case, a hidden crime.
- Health and age. Characters grow old, get hurt and die.
- Status: free, in prison, dead, turned (working for police or a rival).

Succession and family: the player has a family tree. Spouse, children, siblings and cousins are pieces on the board. Marriage into a rival family creates an alliance. A son put in the firm can become a rival to the heir. On the player's death or permanent imprisonment, the player continues as the heir with his own skills, traits and grudges.

### 5.2 The table

Six seats the boss gives out: consigliere (finds secrets), accountant (launders and invests), enforcer (runs war), fixer (feels out cops and politicians), recruiter (finds people), lawyer (court and bail).

Each seat is held by a character and gives actions to the holder. A seat raises the holder's power and ambition. Seat holders can skim, lie or hide things. A strong ambitious underboss may form a faction of your own people wanting a bigger cut or a new boss. Factions make demands; refuse and they plot, accept and you lose money or power.

### 5.3 Crews and jobs

A crew is one or more characters sent to a job. Each job has a duration, a required mix of skills, a payout, a heat cost and a risk of injury, arrest or death. Outcomes roll against the crew's skills plus traits, with the player able to add preparation, bribes or extra people.

Job families:
- Rackets: protection, loan sharking, illegal gambling. Steady income, low heat, need muscle and locals.
- Theft: burglary, robbery, cargo hijacking, art theft. One-off big money, high heat, need nerve and stealth.
- Trade: smuggling, counterfeit goods, stolen goods fences. Need routes and fronts.
- White collar: fraud, insider trading, tax evasion, cyber extortion, money laundering. Need brains and legitimate companies.
- Intimidation: threats, kneecapping, kidnapping, murder. Solves problems and starts wars.
- Intel: surveillance, searching records, turning people, finding secrets.
- Political: campaign work, vote buying, ballot stuffing, blackmail drops, media leaks.

### 5.4 Titles, territory and claims

Districts, rackets, fronts, police precincts and company seats are titles. Each title has income, recruits, a local boss and a holder.

Ways to get a title: inherit it, buy it, claim it through history or debt, marry into it, get a council vote, or take it by force. Each held title needs a manager, and that manager gains power. Taking a title by force starts a war. Taking it by claim starts a quarrel.

### 5.5 Secrets and plots

Secrets come from intel jobs and events. A secret can be used to blackmail for steady money, exposed to ruin the target, used to frame him for a crime, or held for later.

Plots: pick a target and a plot (turn, kidnap, kill, ruin, steal a title, frame), pick plotters. A plot gains strength each week and can leak at any point. A leaked plot becomes a scandal, a war or a trial. Plotting partners can themselves be plotting against the player.

### 5.6 Police, heat and law

Heat is tracked per district and per faction, in three layers:
- City police: patrols, raids, arrests, precinct captains who can be bribed.
- State police and prosecutor: step in for organised crime, handle bigger cases and trials.
- National agency: watches only the biggest actors, with long investigations and wiretaps.

The player owns the response through people: a bought precinct captain delays a raid, a bought judge drops a case, a friendly prosecutor leaks the file. Heat falls from inactivity, bribes and money spent on lawyers.

### 5.7 Government and democracy

Four layers, each with people, rules and budgets:
- Street and city: mayor, council, police chief, judges, licensing.
- Region: governor, state police, prosecutor, state senate.
- Nation: parliament, ministers, national agency, central bank.

Each party has an ideology, a voter base and donors. Voters hold three moods: fear, hope and anger. They follow what they see: crime on their street, jobs, prices, scandals.

Elections happen on a calendar at city and national level. The player can donate, fund a candidate, buy ads, dig up dirt, blackmail, or stuff ballot boxes. A scared city votes for a hardliners, which raises police budgets and passes tough laws. A calm city is easier to work in.

Laws are passed by councils and parliaments: licensing rules, curfews, surveillance, asset seizure, organised crime statutes. The player can lobby, bribe or blackmail to block or push a law.

Cross-government: each layer has its own interests and competes for credit and budget. The player can play them against each other, for example give the state a tip about a corrupt city captain, or let a friendly senator cut a rival's state funding.

### 5.8 Dynamic world and other factions

Factions: the player's family, four to seven rival gangs, one or two corporations, the police and the parties. Each faction is run by a character with traits and resources.

On every weekly tick each AI faction looks at its money, heat, turf and goals, then chooses from the same action list the player has: expand, bribe, rob, buy a front, run for office, start a war, make peace, lie low. Rivals grow, make mistakes, sign alliances, form coalitions against the current strongest player and surrender when broken. Nothing is scripted as a fixed story.

The economy is shared. Legal fronts produce goods and services. Black market prices move with supply: flood a district with a product and the price falls, so rivals move elsewhere. A big robbery raises insurance and police budgets. A scandal hurts everyone linked to it.

The world continues without the player. Weeks pass, factions act, prices move, voters change mood, elections arrive.

### 5.9 Events and grudges

Every week, event cards appear: a nephew wants a job, a journalist has photos, a cop asks for a raise, a rival offers a truce. Each choice has costs and stores a consequence on a character. Grudges are character traits that unlock their own events later.

## 6. Simulation model (first version)

- Tick: one game week. Pause, normal speed, fast speed.
- Factions: 6 to 8. Each has money, heat in three layers, titles, characters, relations with every other faction.
- AI decision: every tick each faction scores its available actions against its goals and traits, then takes the best one it can afford. Small random noise so it is not predictable.
- Heat: decays a little each week; rises with each job; moves up a layer when a threshold is crossed.
- Elections: city every 4 years, national every 5 years, on fixed dates. Mood changes weekly from visible events.
- Economy: prices per district per product, moving toward supply and demand each tick.
- Scale target: 60 to 120 characters, 12 to 20 districts, 6 factions. A tick should run in well under 100 ms.

## 7. What the player sees

- Map screen: the city with districts, heat colours, holdings and moving crews.
- Family screen: the family tree and the character sheet.
- Table screen: the six seats and their holders.
- Assets screen: titles, rackets, fronts, companies.
- Politics screen: layers, officials, parties, elections, laws, voter moods.
- Intel screen: secrets, plots, informants.
- Events: cards that slide in with choices.
- Weekly report: a short newspaper-style sheet of what happened in the city.

Clean 2D style. Dark, readable interface with a muted city map. One accent colour per faction. Large text, no clutter.

## 8. Technical approach

- Engine: Godot 4.x with typed GDScript. Data-driven: characters, jobs, laws, events as resources and JSON so they are easy to edit and test.
- Simulation logic kept separate from the UI so unit tests can run on it headless.
- Build target 1: web export, hosted on GitHub Pages, playable on a phone browser for playtesting.
- Build target 2: Windows .exe exported by the cloud build server as a GitHub release, with version, changelog and a fixed release flow.
- Saves: local file. JSON for the first version.
- Version control: one repo for the game, one release per version.

## 9. Scope and order

First playable (v0.1): the weekly tick, a small city map with districts, six characters, three job types, money, heat and one rival family. Enough to feel the loop.

Then, one system at a time: crews and traits, titles and claims, secrets and plots, the table and factions, family and succession, the four government layers, elections and laws, the full crime list, events, and polish.

Later: the Windows build polish, sound, more city content, difficulty settings.

## 10. Left to the builder

- Exact formulas for job success, heat, AI scoring and election mood.
- The city map layout and district names.
- The event and character name content.
- Art and sound direction details, within the 2D style above.

## 11. Decisions made

- Platform and engine: Godot 4, web build first for phone playtesting, Windows .exe after. Chosen by Mango on 2026-12-31.
- Design pillars and the politics/world model: approved by Mango on 2026-12-31.
