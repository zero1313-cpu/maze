class_name Visual
extends RefCounted
## Headless QA runs with a dummy rendering server that cannot build primitive
## meshes. Physics/collision is identical; only draw calls are skipped.

static func enabled() -> bool:
	return DisplayServer.get_name() != "headless"
