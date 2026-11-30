class_name Visual
extends RefCounted
## Headless QA runs with a dummy rendering server that cannot build primitive
## meshes. Physics/collision is identical; only draw calls are skipped.

static func enabled() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return RenderingServer.get_current_rendering_method() != "dummy"
