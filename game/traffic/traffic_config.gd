## Centralized configuration for H5 civilian traffic (Indian LHT).
class_name TrafficConfig
extends RefCounted

# Locked H5 capacity decisions
const DEFAULT_ACTIVE_COUNT := 10
const MAX_ACTIVE_COUNT := 16

# Polarity: Indian-style Left-Hand Traffic (LHT)
const LEFT_HAND_TRAFFIC := true

# Spawning & despawning ring (meters)
const MIN_SPAWN_DIST_M := 42.0
const MAX_SPAWN_DIST_M := 135.0
const DESPAWN_DIST_M := 160.0
const NEAR_PLAYER_PHYSICS_RADIUS_M := 60.0
const SPAWN_INTERVAL_SEC := 0.45
const MIN_SPAWN_GAP_M := 14.0
const CAMERA_AVOID_DOT := 0.72 # Prefer not spawning right in front of camera inside 75m
const CAMERA_AVOID_DIST_M := 75.0

# Spacing, kinematics & safety timeouts
const VEHICLE_LENGTH_M := 4.25
const VEHICLE_WIDTH_M := 1.78
const VEHICLE_HEIGHT_M := 1.38
const MIN_FOLLOW_GAP_M := 6.0 # Bumper-to-bumper minimum gap
const STOP_LINE_OFFSET_M := 6.5
const JUNCTION_RESERVE_DIST_M := 12.0
const JUNCTION_RESERVE_TIMEOUT_SEC := 3.5
const STUCK_SPEED_THRESHOLD_MPS := 0.65
const STUCK_RECYCLE_TIMEOUT_SEC := 8.0
const ACCEL_RATE_MPS2 := 5.8
const BRAKE_RATE_MPS2 := 11.5
const HARD_BRAKE_RATE_MPS2 := 18.0
const TURN_SPEED_LIMIT_MPS := 7.2
const PLAYER_YIELD_RADIUS_M := 10.5

# Speed limits by road category (m/s)
const SPEED_LIMITS := {
	"street": 9.5,      # ~34 km/h (Bazaar & Tech Lane)
	"arterial": 12.0,   # ~43 km/h (West / East Parallel Ave)
	"boulevard": 13.0,  # ~47 km/h (Cross streets & North/South boulevards)
	"avenue": 14.0,     # ~50 km/h (Vikas Marg dual carriageway)
	"highway": 21.0,    # ~76 km/h (NH-48 South Expressway)
}

# Indian city civilian paint palette (shared materials — zero per-car material churn)
const PAINT_PALETTE: Array[Color] = [
	Color(0.92, 0.93, 0.95, 1.0), # Pearl White sedan
	Color(0.68, 0.72, 0.76, 1.0), # Silver Metallic hatch
	Color(0.94, 0.74, 0.16, 1.0), # Taxi / Commercial Yellow
	Color(0.16, 0.28, 0.46, 1.0), # Deep Navy Blue
	Color(0.62, 0.18, 0.18, 1.0), # Maroon / Crimson
	Color(0.24, 0.42, 0.34, 1.0), # Dark Teal Green
]

# Excluded X/Z bounds (GP Circuit, pit lane, paddock, entry apron, sealed future portals)
const EXCLUDED_MIN_X := 96.0 # circuit_nayagarh begins at X = 96.0
const EXCLUDED_DESERT_MAX_X := -14.0
const EXCLUDED_COASTAL_MIN_Z := 396.0

# H6 Fair Collision & Recovery
const IMPACT_DEBOUNCE_SEC := 0.25
const IMPACT_MAX_IMPULSE_MPS := 10.5
const IMPACT_VEL_DAMPING := 5.5
const IMPACT_YAW_DAMPING := 4.8
const IMPACT_MAX_YAW_RAD_S := 0.9
const IMPACT_RECOVERY_MIN_SEC := 0.9
const IMPACT_RECOVERY_MAX_SEC := 1.8

# H6 Region-Weighted NH-48 Highway Spawning (preserves global 10/16 cap!)
const HIGHWAY_REGION_ID := "highway_south"
const HIGHWAY_ENTRY_Z := 120.0
const HIGHWAY_SPAWN_WEIGHT_PROB := 0.85 # ~85% spawn attempts target NH-48 when player is on highway
const HIGHWAY_FORWARD_BIAS_PROB := 0.72 # Prefer ahead of player so highway feels populated
const HIGHWAY_MIN_FOLLOW_GAP_M := 10.0
