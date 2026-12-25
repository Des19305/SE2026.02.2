# Software Requirements — Procedural Dungeon: Seeded Roguelike

## 1. Purpose
Record initial functional requirements, non-functional requirements, constraints, and assumptions. These drafts should be refined into testable tasks by the team.

## 2. Product Context
The product is a 2D roguelike with procedurally generated dungeons. Its central technical objective is reproducibility: the same seed and generation configuration should produce the same dungeon so bugs and test cases can be recreated.

### 2.1 Stakeholders
| Stakeholder | Need |
|---|---|
| Player | A run that is fair, readable and different each time, with a way to retry a known seed. |
| Developer and tester | Any reported bug can be rebuilt from its seed, configuration and recorded input. |
| Course instructor | Each requirement can be followed to its issue, code change and test. |

### 2.2 User Stories
| ID | Story | Requirements |
|---|---|---|
| US-01 | As a player, I want to enter a seed, so that I can replay a dungeon a friend shared. | FR-03, FR-04, FR-11 |
| US-02 | As a player, I want to choose upgrades during a run, so that each run plays differently. | FR-16, FR-18 |
| US-03 | As a player, I want to pick a ranged or a melee character, so that I can play in my own style. | FR-07, FR-17 |
| US-04 | As a player, I want to continue an unfinished run, so that closing the game does not lose my progress. | FR-19 |
| US-05 | As a player, I want to see which rooms I have visited and why a door is locked, so that I know where to go next. | FR-20, FR-22, NFR-07 |
| US-06 | As a player, I want to watch my last run again, so that I can see how I won or lost. | FR-12, FR-13 |
| US-07 | As a tester, I want a bug report to contain a seed, so that I can reproduce the bug on my machine. | FR-04, FR-14, NFR-01 |

## 3. Functional Requirements

### 3.1 MVP

| ID | Requirement | Priority |
|---|---|---|
| FR-01 | The system shall generate a dungeon procedurally. | Must |
| FR-02 | The generated dungeon shall satisfy the team's validity rules, including valid start/end locations and required connectivity. | Must |
| FR-03 | The generator shall use a seed to control random choices used for dungeon generation. | Must |
| FR-04 | Given the same seed and identical generation configuration, the generator shall produce the same dungeon representation. | Must |
| FR-05 | The player shall be able to move through the dungeon and interact with the environment. | Must |
| FR-06 | The game shall handle collisions between the player and relevant environment objects. | Must |
| FR-07 | The game shall provide combat with defined damage and health behavior. | Must |
| FR-08 | The game shall provide an inventory supporting the item operations agreed by the team. | Must |
| FR-09 | The game shall include at least three distinguishable enemy types. | Must |
| FR-10 | The game shall include at least one boss encounter. | Must |
| FR-11 | The game shall save and display the seed associated with a run. | Must |
| FR-12 | The game shall allow replay by regenerating the run from the saved seed and configuration and applying the recorded per-tick input. | Must |
| FR-13 | The game shall provide clear win and loss conditions. | Must |
| FR-14 | The repository shall include generator unit tests, property tests, a generation benchmark, a seed-based bug issue, and a CI workflow/build check. | Must |

### 3.2 Added After the MVP
The team agreed these features in the issues listed in [`traceability.md`](traceability.md). They were written down as requirements on 2026-12-25, after implementation.

| ID | Requirement | Priority |
|---|---|---|
| FR-15 | A run shall have three floors. Defeating the boss of floor 1 or 2 opens stairs to the next floor, and the player keeps items, cores and level. | Should |
| FR-16 | Coins shall advance the player's level. Each level pauses the game and offers up to three seeded upgrade cores, of which the player takes one. | Should |
| FR-17 | The player shall choose between a ranged and a melee character with different stats and attacks. | Should |
| FR-18 | The player shall be able to dash without taking damage and use active skills with cooldowns. In new runs, skills are locked until their core is taken. | Should |
| FR-19 | The game shall save progress at the start of each floor and let the player continue an unfinished run from the menu. | Should |
| FR-20 | A room with enemies shall lock its doors on entry and unlock them after every wave is defeated. | Should |
| FR-21 | Rooms shall contain seeded obstacles and spike traps that never block the way through. | Could |
| FR-22 | A minimap and fog shall show visited rooms and hide the contents of unvisited ones. | Could |
| FR-23 | The interface shall be available in Vietnamese and English and remember the chosen language. | Could |
| FR-24 | Each floor shall have its own enemy pool and boss. | Could |

## 4. Non-Functional Requirements

| ID | Requirement | Verification |
|---|---|---|
| NFR-01 | **Reproducibility:** generation is deterministic for the same seed and configuration. | Generate twice and compare canonical dungeon representations. |
| NFR-02 | **Validity:** generated dungeons satisfy documented validity rules. | Unit and property tests. |
| NFR-03 | **Performance:** generation time is measured and reported for a documented setup. | Benchmark with recorded configuration and results. Targets: average below 100 ms and P95 below 200 ms ([`architecture.md`](architecture.md) §9). |
| NFR-04 | **Maintainability:** generation, combat, inventory, and run management have clear responsibilities and interfaces. | Architecture and code review. |
| NFR-05 | **Testability:** important generator rules can be tested without relying only on manual gameplay. | Automated tests and documented commands. |
| NFR-06 | **Integration quality:** changes pass agreed CI checks before merging into the main branch. | CI results and pull-request review. |
| NFR-07 | **Usability:** essential controls, seed information, and run outcomes are understandable. | Team playtest against agreed checks. |
| NFR-08 | **Visual independence:** frame rate and visual effects do not change the result of a run. | Replay the same input with different frame timing and compare states. |
| NFR-09 | **Comfort:** a setting reduces screen shake and motion. | Automated tests of the setting; manual check. |
| NFR-10 | **Offline play:** the desktop build runs without a network connection. | Manual check with the network turned off. |

## 5. Constraints
- The project is a 2D roguelike.
- The team has four members.
- Development follows an iterative and incremental process.
- The engine is Godot 4.7.2 Stable, the standard (non-.NET) build.
- Required engineering evidence includes generator unit tests, property tests, a benchmark, a seed-based bug issue, and CI.
- MVP gameplay includes dungeon generation, combat, inventory, at least three enemy types, at least one boss, seed saving, and replay.

## 6. Assumptions and Decisions
- Every random choice that affects gameplay derives from the run seed. Layout, room types, obstacles, enemies and loot use separate seeded streams.
- Layouts are compared by `tiles`, `rooms`, `start_cell` and `boss_cell` under the same generator version ([`architecture.md`](architecture.md) §9.2).
- Replay reproduces the whole run from the saved seed, configuration and per-tick input. This replaces the earlier layout-only assumption; see [ADR-002](adr/002-replay-tick-co-dinh.md).
- Dungeon dimensions, algorithm and validity rules are in [`dungeon-generation.md`](dungeon-generation.md). Item, combat and performance rules are in [`architecture.md`](architecture.md) and [`upgrade-cores-design.md`](upgrade-cores-design.md).
- Still open: minimum supported hardware. Performance has been measured on the one machine listed in [`benchmark.md`](benchmark.md) and on CI.

## 7. Traceability
Link each requirement to one or more GitHub Issues and to verification evidence (test, manual check, benchmark, or demonstration). Keep requirement IDs stable when editing. The current mapping is in [`traceability.md`](traceability.md).

## 8. Change Management
When a requirement changes, record the reason, affected requirements/modules/tests, and team decision in the relevant issue or pull request. Update this document and acceptance criteria accordingly.
