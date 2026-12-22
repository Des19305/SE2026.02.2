class_name CombatManager
extends Node
## Resolves melee/grid attacks between damageable entities (docs/architecture.md, section 7.4).

signal attack_resolved(attacker: Node, target: Node, damage: int)


## Resolves an attack from attacker to target with base_damage.
## Returns {"ok": bool, "error": String, "damage": int, "target_hp": int}.
func resolve_attack(attacker: Node, target: Node, base_damage: int) -> Dictionary:
	if attacker == null:
		return _fail("attacker is null", 0)
	if target == null:
		return _fail("target is null", 0)
	if attacker == target:
		return _fail("cannot attack self", _read_hp(target))
	if base_damage <= 0:
		return _fail("base_damage must be positive", _read_hp(target))
	if not _is_entity_alive(attacker):
		return _fail("attacker is defeated", _read_hp(target))
	if not target.has_method("take_damage"):
		return _fail("target is not damageable", 0)
	if not _is_entity_alive(target):
		return _fail("target is already defeated", _read_hp(target))

	var range_check: Dictionary = _check_range(attacker, target)
	if not range_check["ok"]:
		return _fail(range_check["error"], _read_hp(target))

	var damage_result: Variant = target.take_damage(base_damage, attacker)
	if not (damage_result is Dictionary) or not damage_result.get("ok", false):
		var err := "target rejected damage"
		if damage_result is Dictionary and not str(damage_result.get("error", "")).is_empty():
			err = str(damage_result["error"])
		return _fail(err, _read_hp(target))

	var target_hp: int = int(damage_result.get("hp", _read_hp(target)))
	attack_resolved.emit(attacker, target, base_damage)
	return {
		"ok": true,
		"error": "",
		"damage": base_damage,
		"target_hp": target_hp,
	}


func _is_entity_alive(entity: Node) -> bool:
	if entity.has_method("is_alive"):
		return bool(entity.is_alive())
	if entity.has_method("get_current_hp"):
		return int(entity.get_current_hp()) > 0
	return true


func _read_hp(entity: Node) -> int:
	if entity != null and entity.has_method("get_current_hp"):
		return int(entity.get_current_hp())
	return 0


func _check_range(attacker: Node, target: Node) -> Dictionary:
	var attacker_cell_info := _get_cell(attacker)
	var target_cell_info := _get_cell(target)
	if not attacker_cell_info["has_cell"]:
		return {"ok": false, "error": "attacker_position_missing"}
	if not target_cell_info["has_cell"]:
		return {"ok": false, "error": "target_position_missing"}

	var attacker_cell: Vector2i = attacker_cell_info["cell"]
	var target_cell: Vector2i = target_cell_info["cell"]
	if target.has_method("covers_target_cell") and bool(target.covers_target_cell(attacker_cell)):
		return {"ok": true, "error": ""}
	if attacker.has_method("is_attack_target_in_range"):
		var in_range: Variant = attacker.is_attack_target_in_range(target)
		if in_range is bool and not bool(in_range):
			return {"ok": false, "error": "target_out_of_range"}
		if in_range is bool:
			return {"ok": true, "error": ""}
	var distance: int = absi(attacker_cell.x - target_cell.x) + absi(attacker_cell.y - target_cell.y)
	var attack_range: int = 1
	if attacker.has_method("get_attack_range"):
		attack_range = int(attacker.get_attack_range())

	if distance > attack_range:
		return {"ok": false, "error": "target_out_of_range"}
	return {"ok": true, "error": ""}


func _get_cell(entity: Node) -> Dictionary:
	if entity.has_method("get_cell"):
		var value: Variant = entity.get_cell()
		if value is Vector2i:
			return {"has_cell": true, "cell": value}
	for prop in entity.get_property_list():
		if prop["name"] == "cell":
			var value: Variant = entity.get("cell")
			if value is Vector2i:
				return {"has_cell": true, "cell": value}
	return {"has_cell": false, "cell": Vector2i.ZERO}


func _fail(error: String, target_hp: int) -> Dictionary:
	return {
		"ok": false,
		"error": error,
		"damage": 0,
		"target_hp": target_hp,
	}
