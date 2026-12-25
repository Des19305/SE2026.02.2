# Acceptance Criteria — Procedural Dungeon: Seeded Roguelike

## 1. Purpose
Define observable evidence for deciding whether key MVP requirements are complete. Refine these draft criteria as implementation details are agreed.

## 2. Dungeon Generation

### AC-GEN-01 — Generate a dungeon
- **Given** a supported generation configuration and a seed,
- **When** the generator runs,
- **Then** it returns a dungeon representation and required metadata without an unhandled error.

### AC-GEN-02 — Dungeon validity
- **Given** a generated dungeon,
- **When** validity checks run,
- **Then** it satisfies documented rules for start/end locations, traversable cells, and required connectivity.
- The exact rules are in [`architecture.md`](architecture.md) §5.3 and [`dungeon-generation.md`](dungeon-generation.md) §9.

### AC-GEN-03 — Deterministic generation
- **Given** the same seed and identical generation configuration,
- **When** the generator runs at least twice,
- **Then** the canonical dungeon representations are identical.

### AC-GEN-04 — Different seeds
- **Given** two different seeds,
- **When** the generator runs with the same configuration,
- **Then** both seeds are accepted and both resulting dungeons are valid.
- **Note:** different seeds are not required to produce different layouts every time unless the algorithm explicitly guarantees that.

## 3. Player and Combat

### AC-GAME-01 — Player movement
- **Given** the player is in a playable dungeon,
- **When** the player uses supported movement controls,
- **Then** the player moves according to the control rules and cannot pass through blocked terrain.

### AC-GAME-02 — Combat result
- **Given** the player and an enemy are in a valid combat situation,
- **When** an attack is performed,
- **Then** health/damage state updates according to agreed combat rules and defeat is handled correctly.

### AC-GAME-03 — Enemy variety
- **Given** the MVP build,
- **When** enemy content is inspected or tested,
- **Then** at least three enemy types with documented distinguishing behaviors or attributes are present.

### AC-GAME-04 — Boss encounter
- **Given** the player reaches the boss encounter,
- **When** the encounter is played,
- **Then** the boss can participate in combat and defeat of the boss or player leads to the defined outcome.

## 4. Inventory

### AC-INV-01 — Inventory operations
- **Given** an available item and an inventory state,
- **When** the player performs a supported inventory operation,
- **Then** the item and inventory state update according to agreed rules, including any capacity or usage restrictions defined by the team.

## 5. Seed Saving and Replay

### AC-SEED-01 — Save and display seed
- **Given** a run has started,
- **When** its seed is assigned,
- **Then** the game makes the seed visible and stores it in the agreed run record.

### AC-SEED-02 — Replay a run
- **Given** a completed run record with its seed, configuration, versions and per-tick input,
- **When** the player selects replay,
- **Then** the game regenerates the original dungeon and applies the recorded input, reaching the same intermediate and final state.
- A record from a different generator or gameplay version is rejected instead of replaying incorrectly.

### AC-SEED-03 — Reproduce a bug
- **Given** a bug depends on a generated dungeon,
- **When** the bug is reported,
- **Then** the GitHub issue records the seed, relevant generation configuration, reproduction steps, expected behavior, and actual behavior.

## 6. Engineering Evidence

### AC-ENG-01 — Unit tests
- The repository contains runnable unit tests for key generator rules.
- The team documents how to run them.
- CI runs the relevant checks, or clearly documents checks not yet automated.

### AC-ENG-02 — Property tests
- Tests evaluate generator invariants across multiple seeds/configurations within the supported input range.
- A failure reports enough information, including seed/configuration where possible, to reproduce it.

### AC-ENG-03 — Benchmark
- The benchmark records test configuration, number of runs, and generation-time results.
- Results are committed or documented in the repository.

### AC-ENG-04 — CI
- The CI workflow runs on an agreed trigger, such as a push or pull request.
- A successful run verifies the checks actually configured.
- Do not claim a build/test check is covered until it is configured and has executed.

## 7. Run Outcome

### AC-RUN-01 — Win/loss conditions
- **Given** a run is in progress,
- **When** the player meets an agreed win or loss condition,
- **Then** the game displays the corresponding result and avoids an ambiguous run state.

## 8. Features Added After the MVP

### AC-FLOOR-01 — Move to the next floor
- **Given** the boss of floor 1 or 2 is defeated,
- **When** the player steps on the stairs,
- **Then** the next floor is generated from the run seed and the player keeps items, cores and level.
- Defeating the boss of floor 3 wins the run instead.

### AC-CORE-01 — Choose an upgrade core
- **Given** the player has collected enough coins for a level,
- **When** the level is reached,
- **Then** the game pauses, offers up to three cores and applies the chosen one. The same seed and actions give the same offers.

### AC-CHAR-01 — Choose a character
- **Given** the new-game screen,
- **When** the player selects a character and starts,
- **Then** the run uses that character's health, damage and attack, and Play Again keeps the character.

### AC-SKILL-01 — Dash and skills
- **Given** the player is in a run,
- **When** the player dashes or uses an unlocked skill,
- **Then** the dash avoids damage and the skill starts its cooldown. A locked skill does nothing.

### AC-SAVE-01 — Continue a run
- **Given** an unfinished run with a saved floor start,
- **When** the player selects Continue,
- **Then** the run resumes with the same floor and progress. A damaged save falls back to the backup copy.

### AC-ROOM-01 — Clear a room
- **Given** the player enters a room with enemies,
- **When** enemies of any wave remain,
- **Then** the doors stay locked. They open after the last wave and do not lock again.

### AC-ROOM-02 — Obstacles and traps
- **Given** any generated floor,
- **When** obstacles and traps are placed,
- **Then** every floor cell stays reachable and door approaches stay clear.

### AC-MAP-01 — Minimap and fog
- **Given** a floor with unvisited rooms,
- **When** the player explores,
- **Then** visited rooms appear on the minimap and enemies in unvisited rooms stay hidden and cannot be targeted.

### AC-LANG-01 — Language
- **Given** the settings screen,
- **When** the player changes the language,
- **Then** the interface text changes and the choice remains after restarting the game.

### AC-FLOOR-02 — Floor identity
- **Given** floors 1, 2 and 3,
- **When** enemies and the boss are created,
- **Then** they come from that floor's row in [`floor-roster.md`](floor-roster.md).

## 9. Decisions
| Topic | Where it is defined |
|---|---|
| Validity rules and connectivity | [`architecture.md`](architecture.md) §5.3 |
| Dimensions and supported configuration | [`dungeon-generation.md`](dungeon-generation.md) §9 |
| Layout comparison for determinism | [`architecture.md`](architecture.md) §9.2 |
| Combat, enemy, boss and inventory rules | [`architecture.md`](architecture.md) §7, [`floor-roster.md`](floor-roster.md) |
| Run data stored with the seed | [`architecture.md`](architecture.md) §6.2 and §6.3 |
| Performance target and measurements | [`architecture.md`](architecture.md) §9, [`benchmark.md`](benchmark.md) |

Still open: minimum supported hardware.
