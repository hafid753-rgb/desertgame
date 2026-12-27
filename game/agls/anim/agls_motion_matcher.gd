class_name AglsMotionMatcher
extends RefCounted
## UE PoseSearch motion matching (UPoseSearchLibrary::UpdateMotionMatchingState)
## over AGLS's exported databases (rewrite spec §4.7, §7):
##  - query built per schema in the export's feature space (Godot body space,
##    UE PoseSearch sampling, normalization set deviations x sqrt(weight));
##  - continuing pose cost = its database row + BaseCostBias + ContinuingPoseCostBias;
##  - candidates: every pose of the chosen databases, found as UE's default
##    PoseSearchMode PCAKDTree does (a k-d tree over 4 principal components,
##    200 nearest, re-ranked by the full cost + BaseCostBias (+
##    LoopingCostBias)). The components' axes are at right angles, so what two
##    poses differ by in them is never more than what they differ by in all:
##    whatever is already farther off there than the best pose found so far is
##    left aside, whole branches of the tree at once. The choice is the same
##    as from comparing everything (audit: -- mmsearch=flat, =check);
##  - PoseReselectHistory 0.3 s, bDisableReselection per asset, search every
##    update (SearchThrottleTime 0), interrupt modes DoNotInterrupt /
##    InterruptOnDatabaseChange;
##  - WantedPlayRate = query speed / pose speed over the trajectory velocity
##    channels (GetEstimatedSpeedRatio), clamped to the node's play rate range.

const PCA_NEIGHBORS := 200          # KDTreeQueryNumNeighbors
const POSE_RESELECT_HISTORY := 0.3  # s
const FD := 1.0 / 60.0              # the export's velocity finite difference

var data: AglsMMData
var db := ""                        # continuing pose
var entry := -1
var clip := ""
var time := 0.0
var rate := 1.0
var cost := INF
var jumped := false
var searched := 0                   # rows evaluated with the full cost (debug)
var dbg_cont_cost := INF
var dbg_cont_row := -1
var debug_explain := false
var _history: Array = []            # [{db, row, t}]
var _clock := 0.0
var _q_raw := {}                    # schema -> PackedFloat32Array (this update)
var _q_raw4 := {}
var _cont_valid := false            # continuing pose usable for InputQueryPose


func _init(d: AglsMMData) -> void:
	data = d


func reset() -> void:
	db = ""
	entry = -1
	clip = ""
	time = 0.0
	rate = 1.0
	_history.clear()


func clip_length() -> float:
	var c := data.clip(clip)
	return float(c.get("length", 0.0))


func clip_loops() -> bool:
	return bool(data.clip(clip).get("loop", false))


## Frame (row within the entry) of a clip time; loops wrap over frames-1.
func frame_of(nm: String, t: float) -> int:
	var c := data.clip(nm)
	var n := int(c.get("frames", 1))
	var f := t * 30.0
	if bool(c.get("loop", false)) and n > 1:
		f = fposmod(f, float(n - 1))
	return clampi(int(round(f)), 0, n - 1)


## One update. `dbs` from the chooser; `ctx` = {traj (AglsTrajectory),
## pose {pos{}, vel{}, axes{}}, mesh_yaw, origin (Vector3)}; `rate_range` the
## node's PlayRate interval. Returns {jump, db, clip, time, rate, cost}.
func update(dt: float, dbs: Array, interrupt_on_db_change: bool, ctx: Dictionary,
		rate_range := Vector2(0.85, 1.15)) -> Dictionary:
	_clock += dt
	_q_raw.clear()
	_q_raw4.clear()
	jumped = false
	searched = 0
	# advance the continuing pose (the blend stack's top player)
	var can_advance := false
	if clip != "":
		var nt := time + dt * rate
		if clip_loops():
			var per := float(int(data.clip(clip)["frames"]) - 1) / 30.0
			time = fposmod(nt, per) if per > 0.0 else nt
			can_advance = true
		else:
			can_advance = nt <= clip_length()
			time = minf(nt, clip_length())
	_cont_valid = can_advance and data.index["dbs"].has(db)
	var continuing := can_advance and not (interrupt_on_db_change and not dbs.has(db))
	var best_cost := INF
	var best_db := ""
	var best_row := -1
	if continuing and data.index["dbs"].has(db):
		var row := current_row()
		var t := data.tree(db)
		best_cost = (_cost4(t, row, _query4(db, ctx)) if t and _HOW != "flat" else _row_cost(db, row, _query(db, ctx))) + (data.bias(db, "base_bias") \
			+ (data.bias(db, "looping_bias") if clip_loops() else 0.0)) + data.bias(db, "continuing_bias")
		best_db = db
		best_row = row
	var cont_cost := best_cost
	if debug_explain and best_db != "":
		print("        cont %s cost %.2f %s" % [clip, cont_cost, explain(best_db, best_row, ctx)])
	dbg_cont_cost = cont_cost
	dbg_cont_row = best_row
	var cont_db := best_db
	# prune the reselect history
	while not _history.is_empty() and _clock - float(_history[0]["t"]) > POSE_RESELECT_HISTORY:
		_history.pop_front()
	for dn in dbs:
		var info := data.db_info(dn)
		if info.is_empty() or int(info["rows"]) == 0:
			continue
		var r := _search_db(dn, ctx, INF if debug_explain else best_cost)
		if debug_explain and int(r[1]) >= 0:
			print("        db %s best r%d cost %.2f %s" % [String(dn).trim_prefix("PSD_Dense_Stand_"), int(r[1]), float(r[0]), explain(dn, int(r[1]), ctx)])
		if r[0] < best_cost:
			best_cost = r[0]
			best_db = dn
			best_row = r[1]
	if best_db == "":
		return {"jump": false, "db": db, "clip": clip, "time": time, "rate": rate, "cost": INF}
	if best_cost < cont_cost and debug_explain and cont_db != "":
		print("      jump: cont %s %s r%d cost %.3f %s" % [cont_db.trim_prefix("PSD_Dense_Stand_"), clip, dbg_cont_row, cont_cost, explain(cont_db, dbg_cont_row, ctx)])
		var ii := data.db_info(best_db)
		print("            best %s %s r%d cost %.3f %s" % [best_db.trim_prefix("PSD_Dense_Stand_"), String(ii["entries"][data.row_clip[best_db][best_row]]["anim"]), best_row, best_cost, explain(best_db, best_row, ctx)])
	if best_cost < cont_cost:
		# a searched pose beats the continuing pose: jump (blend) to it
		var info := data.db_info(best_db)
		var ei: int = data.row_clip[best_db][best_row]
		var e: Dictionary = info["entries"][ei]
		db = best_db
		entry = ei
		clip = String(e["anim"])
		time = (best_row - (int(e["row"]) - int(info["row"]))) / 30.0
		jumped = true
	cost = best_cost
	# record the playing pose (PoseIndicesHistory)
	var cur_row := current_row()
	_history.append({"db": db, "row": cur_row, "t": _clock})
	rate = clampf(_speed_ratio(db, cur_row, _query(db, ctx)), rate_range.x, rate_range.y)
	return {"jump": jumped, "db": db, "clip": clip, "time": time, "rate": rate, "cost": cost}


## Unscaled features of the continuing pose: its own row, the pose nearest to
## the current time, as UE has it (FSearchContext ContinuingPoseValues, read by
## a database and pose index pair; UE 5.8 API). The lerp between the two rows
## around it, which stood here before, asked for a pose no row has: at 60 steps
## a second over 30 rows every second step fell half way, the playing clip
## missed its own query there by up to 0.1, and any other cycle of the run half
## a frame out of step was "better". So he jumped thirty times a second for as
## long as he ran, and nothing in the blend stack ever blended in.
## Audit: -- mmquery=lerp.
static var _LERP := OS.get_cmdline_user_args().has("mmquery=lerp")
func _continuing_raw() -> PackedFloat32Array:
	var info := data.db_info(db)
	var dims := int(info["dims"])
	var c := data.clip(clip)
	var n := int(c.get("frames", 1))
	var i := frame_of(clip, time)
	var j := i
	var w := 0.0
	if _LERP:
		var f := time * 30.0
		if bool(c.get("loop", false)) and n > 1:
			f = fposmod(f, float(n - 1))
		f = clampf(f, 0.0, n - 1.0)
		i = int(f)
		j = mini(i + 1, n - 1)
		w = f - i
	var r0 := int(info["entries"][entry]["row"]) - int(info["row"])
	var sc: PackedFloat32Array = data.db_scale[db]
	var o0: int = data.db_row0[db] + (r0 + i) * dims
	var o1: int = data.db_row0[db] + (r0 + j) * dims
	var out := PackedFloat32Array()
	out.resize(dims)
	for k in dims:
		out[k] = lerpf(data.features[o0 + k], data.features[o1 + k], w) / sc[k] if sc[k] != 0.0 else 0.0
	return out


## Per-channel squared distance of a row against the query (debug).
func explain(dn: String, row: int, ctx: Dictionary) -> String:
	var q := _query(dn, ctx)
	var sch: Dictionary = data.schemas[data.db_info(dn)["schema"]]
	var o: int = data.db_row0[dn] + row * q.size()
	var parts := []
	for sc in sch["subchannels"]:
		var c := 0.0
		for k in int(sc["dims"]):
			var e: float = data.features[o + int(sc["offset"]) + k] - q[int(sc["offset"]) + k]
			c += e * e
		parts.append("%s%s%s=%.2f" % [String(sc["kind"]).trim_prefix("traj_").substr(0, 4), String(sc.get("bone", "")).substr(0, 6), str(sc.get("t", "")), c])
	return " ".join(parts)


## Row (within its database) of the playing pose.
func current_row() -> int:
	var info := data.db_info(db)
	return int(info["entries"][entry]["row"]) - int(info["row"]) + frame_of(clip, time)


func _row_cost(dn: String, row: int, q: PackedFloat32Array) -> float:
	var dims := q.size()
	var o: int = data.db_row0[dn] + row * dims
	var f := data.features
	var c := 0.0
	for k in dims:
		var e := f[o + k] - q[k]
		c += e * e
	return c


func _excluded(dn: String, row: int, ei: int, reselect_off: bool) -> bool:
	if reselect_off:
		return true
	for h in _history:
		if h["db"] == dn and int(h["row"]) == row:
			return true
	return false


## UPoseSearchLibrary::MotionMatch over some clips of one database, each
## only within its time window (a montage's PoseSearchBranchIn range): no
## continuing pose (PoseSearchContinuingProperties{}), so the query takes
## the character's pose history. -> {clip, time, cost} or {} if no row.
func branch_in(dn: String, windows: Dictionary, ctx: Dictionary) -> Dictionary:
	var info := data.db_info(dn)
	if info.is_empty():
		return {}
	var sn := String(info["schema"])
	var raw := build_raw_query(data.schemas[sn], ctx)
	var sc: PackedFloat32Array = data.db_scale[dn]
	var q := PackedFloat32Array()
	q.resize(raw.size())
	for k in raw.size():
		q[k] = raw[k] * sc[k]
	var base := data.bias(dn, "base_bias")
	var best := {}
	var best_c := INF
	for e in info["entries"]:
		var nm := String(e["anim"])
		if not windows.has(nm):
			continue
		var w: Vector2 = windows[nm]
		var r0 := int(e["row"]) - int(info["row"])
		var f0 := clampi(int(ceil(w.x * 30.0 - 1e-3)), 0, int(e["frames"]) - 1)
		var f1 := clampi(int(floor(w.y * 30.0 + 1e-3)), f0, int(e["frames"]) - 1)
		for f in range(f0, f1 + 1):
			var c := _row_cost(dn, r0 + f, q) + base
			if c < best_c:
				best_c = c
				best = {"clip": nm, "time": f / 30.0, "cost": c}
	return best


## [cost, row] of the best pose of one database that costs less than `beat`,
## or [INF, -1].
static var _HOW := "flat" if OS.get_cmdline_user_args().has("mmsearch=flat") else "check" if OS.get_cmdline_user_args().has("mmsearch=check") else ""
func _search_db(dn: String, ctx: Dictionary, beat := INF) -> Array:
	var t := data.tree(dn)
	if t == null or _HOW == "flat":
		return _search_all(dn, _query(dn, ctx))
	var q := _query4(dn, ctx)
	var wide := t.wide
	var add := data.bias(dn, "base_bias")
	var loop_b := data.bias(dn, "looping_bias")
	var least := add + minf(loop_b, 0.0)
	# the query in the four components
	var a0 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var a3 := 0.0
	for k in wide:
		var d := q[k] - t.mean[k]
		a0 += t.axes[k].dot(d)
		a1 += t.axes[wide + k].dot(d)
		a2 += t.axes[2 * wide + k].dot(d)
		a3 += t.axes[3 * wide + k].dot(d)
	var at := Vector4(a0, a1, a2, a3)
	# the leaves whose box is nearer than what is to be beaten, nearest first
	# (packed into whole numbers, which Godot sorts by itself: millionths, then who)
	var reach := (beat - least) * 1.00001 + 2.0e-5
	var near := PackedInt64Array()
	for g in t.branch_mid.size():
		if ((at - t.branch_mid[g]).abs() - t.branch_half[g]).maxf(0.0).length_squared() >= reach:
			continue
		for l in range(g * 16, mini(g * 16 + 16, t.mid.size())):
			var d := ((at - t.mid[l]).abs() - t.half[l]).maxf(0.0).length_squared()
			if d < reach:
				near.append((int(minf(d, 1.0e6) * 1.0e6) << 20) | l)
	near.sort()
	# their rows, the 200 nearest of them
	var found := PackedInt64Array()
	for e in near:
		if float(e >> 20) * 1.0e-6 >= reach:
			break
		var l := e & 0xfffff
		for i in range(t.first[l], t.first[l + 1]):
			var d := (t.at[i] - at).length_squared()
			if d < reach:
				found.append((int(minf(d, 1.0e6) * 1.0e6) << 20) | i)
		if found.size() > 2 * PCA_NEIGHBORS:
			found.sort()
			found.resize(PCA_NEIGHBORS)
			reach = minf(reach, float((found[-1] >> 20) + 1) * 1.0e-6)
	found.sort()
	# all their features, until one cannot be beaten any more
	var rc: PackedInt32Array = data.row_clip[dn]
	var ents: Array = data.db_info(dn)["entries"]
	var best := beat
	var best_r := -1
	for j in mini(found.size(), PCA_NEIGHBORS):
		var e := found[j]
		if float(e >> 20) * 0.99999e-6 - 2.0e-5 + least > best:
			break
		var r := t.rows[e & 0xfffff]
		var o := r * wide
		var ei := rc[r]
		var extra := add + (loop_b if t.loops[ei] else 0.0)
		var c := 0.0
		for k in wide:
			c += (t.full[o + k] - q[k]).length_squared()
			if c + extra > best:
				break
		c += extra
		searched += 1
		if c < best or (c == best and r < best_r):
			var en: Dictionary = ents[ei]
			if _excluded(dn, r, ei, bool(en["disable_reselection"]) and String(en["anim"]) == clip):
				continue
			best = c
			best_r = r
	if _HOW == "check":
		var all := _search_all(dn, _query(dn, ctx))
		var mine := [best, best_r] if best_r >= 0 else [INF, -1]
		# (its costs are added up in another order: compared by this one's sum)
		var theirs := _cost4(t, int(all[1]), q) + add + (loop_b if int(all[1]) >= 0 and t.loops[rc[int(all[1])]] else 0.0) if int(all[1]) >= 0 else INF
		if int(all[1]) != best_r and theirs < best:
			push_warning("the tree's choice in %s: %s, all rows: %s, by this sum %.9f, to beat %.9f" % [dn, mine, all, theirs, beat])
		checked += 1
	return [best, best_r] if best_r >= 0 else [INF, -1]


static var checked := 0


func _cost4(t: AglsMMData.Branches, row: int, q: PackedVector4Array) -> float:
	var o := row * t.wide
	var c := 0.0
	for k in t.wide:
		c += (t.full[o + k] - q[k]).length_squared()
	return c


## The same without the tree: every row of the database.
func _search_all(dn: String, q: PackedFloat32Array) -> Array:
	var info := data.db_info(dn)
	var n := int(info["rows"])
	var dims := q.size()
	var base := data.bias(dn, "base_bias")
	var loop_b := data.bias(dn, "looping_bias")
	var ents: Array = info["entries"]
	var rc: PackedInt32Array = data.row_clip[dn]
	var cand := PackedInt32Array()
	if n > PCA_NEIGHBORS and data.db_pca_mean.has(dn):
		var mean: PackedFloat32Array = data.db_pca_mean[dn]
		var basis: PackedFloat32Array = data.db_pca_basis[dn]
		var comps := basis.size() / dims
		var pq := PackedFloat32Array()
		pq.resize(comps)
		for c in comps:
			var s := 0.0
			for k in dims:
				s += basis[c * dims + k] * (q[k] - mean[k])
			pq[c] = s
		var p0: int = data.db_pca0[dn]
		var pr := data.pca_rows
		var d4 := PackedFloat32Array()
		d4.resize(n)
		for r in n:
			var o := p0 + r * comps
			var s := 0.0
			for c in comps:
				var e := pr[o + c] - pq[c]
				s += e * e
			d4[r] = s
		var sorted := d4.duplicate()
		sorted.sort()
		var th := sorted[PCA_NEIGHBORS - 1]
		for r in n:
			if d4[r] <= th:
				cand.append(r)
	else:
		cand.resize(n)
		for r in n:
			cand[r] = r
	var best := INF
	var best_r := -1
	for r in cand:
		var ei := rc[r]
		var e: Dictionary = ents[ei]
		if _excluded(dn, r, ei, bool(e["disable_reselection"]) and String(e["anim"]) == clip):
			continue
		var c := _row_cost(dn, r, q) + base
		if loop_b != 0.0 and bool(data.clip(String(e["anim"])).get("loop", false)):
			c += loop_b
		searched += 1
		if c < best:
			best = c
			best_r = r
	return [best, best_r]


## GetEstimatedSpeedRatio over the (non-normalized) trajectory velocity channels.
func _speed_ratio(dn: String, row: int, q: PackedFloat32Array) -> float:
	var sch: Dictionary = data.schemas[data.db_info(dn)["schema"]]
	var o: int = data.db_row0[dn] + row * q.size()
	var qs := 0.0
	var ps := 0.0
	for sc in sch["subchannels"]:
		if sc["kind"] != "traj_vel":
			continue
		var a := int(sc["offset"])
		var qq := 0.0
		var pp := 0.0
		for k in int(sc["dims"]):
			qq += q[a + k] * q[a + k]
			pp += data.features[o + a + k] * data.features[o + a + k]
		qs += sqrt(qq)
		ps += sqrt(pp)
	return qs / ps if ps > 1e-4 else 1.0


# --- query (same space as tools/agls/mm_data.py Clip.features) ---

func _query(dn: String, ctx: Dictionary) -> PackedFloat32Array:
	var raw := _raw(dn, ctx)
	var sc: PackedFloat32Array = data.db_scale[dn]
	var q := PackedFloat32Array()
	q.resize(raw.size())
	for k in raw.size():
		q[k] = raw[k] * sc[k]
	return q


## The same, four at a time.
func _query4(dn: String, ctx: Dictionary) -> PackedVector4Array:
	var sn := String(data.db_info(dn)["schema"])
	if not _q_raw4.has(sn):
		_q_raw4[sn] = AglsMMData.fours(_raw(dn, ctx))
	var q: PackedVector4Array = _q_raw4[sn].duplicate()
	var sc := data.tree(dn).scale
	for k in q.size():
		q[k] *= sc[k]
	return q


## Before the database's own normalization: one for all that share a schema.
func _raw(dn: String, ctx: Dictionary) -> PackedFloat32Array:
	var info := data.db_info(dn)
	var sn := String(info["schema"])
	var key := sn
	if not _q_raw.has(key):
		var raw0 := build_raw_query(data.schemas[sn], ctx)
		# EInputQueryPose::UseContinuingPose (engine default; AGLS doesn't
		# override it): the pose channels reuse the continuing pose's own
		# database features, integrated to the current time, when its schema
		# is this one; else the character pose.
		if _cont_valid and String(data.db_info(db)["schema"]) == sn:
			var cr := _continuing_raw()
			for sc in data.schemas[sn]["subchannels"]:
				if String(sc["kind"]).begins_with("traj_"):
					continue
				for k in int(sc["dims"]):
					raw0[int(sc["offset"]) + k] = cr[int(sc["offset"]) + k]
		_q_raw[key] = raw0
	return _q_raw[key]


## The InteractionTransform's axes before anything sets it (an identity
## rotation; UE X, Y, Z in the body convention the export uses).
const INTERACTION_AXES := [Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)]


## FFeatureVectorHelper::EncodeVector with ComponentStripping: StripZ keeps
## the level components, StripXY the vertical one (Godot body space).
static func _write_stripped(out: PackedFloat32Array, o: int, v: Vector3, strip: String, dims: int) -> void:
	if strip == "StripXY" or dims == 1:
		out[o] = v.y
	elif strip == "StripZ" or dims == 2:
		out[o] = v.x
		out[o + 1] = v.z
	else:
		out[o] = v.x
		out[o + 1] = v.y
		out[o + 2] = v.z


static func build_raw_query(sch: Dictionary, ctx: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sch["dims"]))
	var tr: AglsTrajectory = ctx["traj"]
	var yaw0: float = ctx["mesh_yaw"]
	var origin: Vector3 = ctx.get("origin", tr.position_at(0.0))
	var inv := Basis(Vector3.UP, yaw0).inverse()
	var pose: Dictionary = ctx.get("pose", {})
	# the anim instance's InteractionTransform, for the channels that query it
	# (AGLS PSC_Traversal_Pos / _Head, PSC_PredictableJumpPosition):
	# {origin: world position, axes: [UE X, Y, Z] as world directions}
	var it: Dictionary = ctx.get("interaction", {})
	for s in sch["subchannels"]:
		var k := String(s["kind"])
		var o := int(s["offset"])
		var v := Vector3.ZERO
		var xy := bool(s.get("xy", false))
		if String(s.get("query", "")) == "interaction":
			# bUseBlueprintQueryOverride: BP_GetWorldPosition / BP_GetWorldRotation,
			# relative to the root bone as the database side is
			if k == "bone_pos":
				v = inv * (Vector3(it.get("origin", Vector3.ZERO)) - origin)
			else:
				var axes: Array = it.get("axes", INTERACTION_AXES)
				v = inv * Vector3(axes[{"X": 0, "Y": 1, "Z": 2}[String(s.get("axis", "X"))]])
				if String(s.get("strip", "None")) == "StripZ":
					v.y = 0.0
			_write_stripped(out, o, v, String(s.get("strip", "None")), int(s["dims"]))
			continue
		match k:
			"traj_pos":
				v = inv * (tr.position_at(float(s["t"])) - origin)
			"traj_facing":
				v = AglsMovement.dir_of(angle_difference(yaw0, tr.yaw_at(float(s["t"]))))   # unit (export: 100 cm * 0.01)
			"traj_vel", "traj_veldir":
				var t := float(s["t"])
				v = inv * ((tr.position_at(t + FD) - tr.position_at(t - FD)) / (2.0 * FD))
				if k == "traj_veldir":
					if xy:
						v.y = 0.0
					v = v / v.length() if v.length() > 1e-3 else Vector3.ZERO
			"bone_pos":
				var ps: Dictionary = pose.get("pos", {})
				var org := String(s["origin"])
				v = Vector3(ps.get(String(s["bone"]), Vector3.ZERO)) - (Vector3.ZERO if org == "root" else Vector3(ps.get(org, Vector3.ZERO)))
				_write_stripped(out, o, v, String(s.get("strip", "None")), int(s.get("dims", 3)))
				continue
			"bone_vel":
				var vs: Dictionary = pose.get("vel", {})
				v = vs.get(String(s["bone"]), Vector3.ZERO)
				if String(s["origin"]) != "root":
					v -= Vector3(vs.get(String(s["origin"]), Vector3.ZERO))
				match String(s["strip"]):
					"StripZ":
						out[o] = v.x
						out[o + 1] = v.z
					"StripXY":
						out[o] = v.y
					_:
						out[o] = v.x
						out[o + 1] = v.y
						out[o + 2] = v.z
				continue
			"heading":
				var ax: Array = pose.get("axes", {}).get(String(s["bone"]), [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP])
				var ai: int = {"X": 0, "Y": 1, "Z": 2}[String(s["axis"])]
				v = Vector3(ax[ai])
				if String(s["strip"]) == "StripZ":
					v.y = 0.0
				if int(s["dims"]) == 2:
					out[o] = v.x
					out[o + 1] = v.z
				else:
					out[o] = v.x
					out[o + 1] = v.y
					out[o + 2] = v.z
				continue
			"bone_rot":
				var ax2: Array = pose.get("axes", {}).get(String(s["bone"]), [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP])
				var x := Vector3(ax2[0])
				var y := Vector3(ax2[1])
				for i in 3:
					out[o + i] = x[i]
					out[o + 3 + i] = y[i]
				continue
			"curve":
				out[o] = float(ctx.get("curves", {}).get(String(s.get("curve", "")), 0.0))
				continue
		if xy:
			out[o] = v.x
			out[o + 1] = v.z
		else:
			out[o] = v.x
			out[o + 1] = v.y
			out[o + 2] = v.z
	return out
