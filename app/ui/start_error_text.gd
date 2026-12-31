## Words for a player when a start is refused. The solver's own reason goes to the log.
extends RefCounted

## Source text for tr(). The wheels cannot hold the airplane still: wind from the side, or a large propeller at idle.
const CANNOT_HOLD := "The wheels cannot hold this airplane still on the runway in these conditions. Choose less wind or start in the air."


static func for_player(reason: String, runway_outcome: Dictionary) -> String:
	var sharing: Dictionary = runway_outcome.get("diagnostics", {}).get("friction_sharing_fallback", {})
	if not runway_outcome.get("ok", true) and str(sharing.get("reason", "")) == "friction needed exceeds capacity":
		return CANNOT_HOLD
	return reason
