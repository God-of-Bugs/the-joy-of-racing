## Configurable rules for H6 original arcade Skill Points & Skill Chain system.
## Inspired by broad open-world racing reward principles (session-based / in-memory v1).
class_name SkillConfig
extends RefCounted

# Multiplier progression (capped strictly at 5x)
const TIER_MULTIPLIERS: Array[float] = [1.0, 2.0, 3.0, 4.0, 5.0]
const TIER_POINT_THRESHOLDS: Array[int] = [0, 500, 1400, 2800, 4800]
const MAX_MULTIPLIER := 5.0

# Mode multipliers
const MODE_MULT_FREE_ROAM := 1.0
const MODE_MULT_STREET_RACE := 1.15
const MODE_MULT_GP_CIRCUIT := 1.25

# Chain timing & crash thresholds
const CHAIN_DECAY_SEC := 4.5
const CRASH_BREAK_CLOSING_MPS := 8.0 # >= breaks chain & forfeits unbanked points
const SCRAPE_REDUCE_CLOSING_MPS := 2.2 # 2.2..8.0 reduces chain instead of wiping it
const SCRAPE_PENALTY_RATIO := 0.30

# Speed skill (forward motion only)
const SPEED_MIN_MPS := 20.0 # ~72 km/h
const SPEED_FULL_MPS := 34.0 # ~122 km/h
const SPEED_POINTS_PER_SEC := 85.0

# Clean driving skill
const CLEAN_MIN_SPEED_MPS := 10.0
const CLEAN_INTERVAL_SEC := 6.0
const CLEAN_POINTS := 180

# Near miss skill (passing civilian traffic narrowly without impact)
# Body half-width sum: player (0.91m) + traffic (0.89m) = 1.80m contact threshold.
const NEAR_MISS_MIN_LAT_M := 1.85
const NEAR_MISS_MAX_LAT_M := 5.20
const NEAR_MISS_ALONG_HALF_M := 4.50
const NEAR_MISS_MIN_SPEED_MPS := 15.0
const NEAR_MISS_GLOBAL_COOLDOWN_SEC := 1.2
const NEAR_MISS_ACTOR_COOLDOWN_SEC := 8.0
const NEAR_MISS_POINTS := 250

# Overtake skill (passing traffic or race rivals in same direction)
const OVERTAKE_MAX_LAT_M := 7.0
const OVERTAKE_MIN_SPEED_MPS := 12.0
const OVERTAKE_SAME_DIR_DOT := 0.25 # Reject oncoming traffic
const OVERTAKE_ACTOR_COOLDOWN_SEC := 8.0
const OVERTAKE_TRAFFIC_POINTS := 200
const OVERTAKE_RIVAL_POINTS := 400
const OVERTAKE_MAX_FRAME_JUMP_M := 25.0 # Ignore recycled/teleported actors

# HUD notification hold for discrete skills
const HUD_DISCRETE_HOLD_SEC := 1.4

# Drift skill (requires genuine forward translation — blocks stationary donuts)
const DRIFT_MIN_SPEED_MPS := 9.5
const DRIFT_MIN_SLIP_RAD := 0.20
const DRIFT_POINTS_PER_SEC := 190.0

# Drafting / slipstream skill
const DRAFT_MIN_SPEED_MPS := 17.0
const DRAFT_MIN_DIST_M := 6.0
const DRAFT_MAX_DIST_M := 28.0
const DRAFT_MAX_LAT_M := 2.8
const DRAFT_POINTS_PER_SEC := 95.0

# Per-chain anti-farming guard
const ACTOR_COOLDOWN_PRUNE_SEC := 20.0
