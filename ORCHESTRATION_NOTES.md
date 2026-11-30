# Surgical Orchestration — Prince Parody Phase 3

## Orchestration Mode
This document governs the coordinated multi-folder build using the `surgical-orchestration` skill. The plan in `BUILD_PLAN.md` defines 5 jobs across 5 disjoint parent folders with `MAX_CONCURRENCY = 2`.

## Current State (Verified 2026-11-29 21:35)
- All gates green: content (10,938 checks), Godot 4.7.2, Godot 4.3, 5 QA gates
- No git repo — file-based coordination only
- Blender via MCP bridge (no shell `blender` binary)

## Job Assignments & Scope Boundaries

| Job | Scope Folder | Worker | Verifier | Status | Gate Command |
|-----|--------------|--------|----------|--------|--------------|
| **J1** | `godot/render/` | Unit scaling fix in `glb_assets.gd:_scale_instance()` | `capture_closeup.gd` visual check | `[ ]` | `DISPLAY=:0 godot-4 --path godot --script res://tools/capture_closeup.gd` |
| **J2** | `godot/scenes/` | Broaden art swap in `map.gd` (heroes, boss, props, buildings) | Content validator + 60-tick headless | `[ ]` | `python3 tests/validate_content.py && godot-4 --headless --path godot --quit-after 60` |
| **J3** | `godot/ui/` | Faction selector + era gates + agenda deck in `dashboard.gd` | 60-tick headless | `[ ]` | `godot-4 --headless --path godot --quit-after 60` |
| **J4** | `godot/autoload/` | Export bundling paths in `faction_database.gd` + `glb_assets.gd` | Content validator + editor scan | `[ ]` | `python3 tests/validate_content.py && godot-4 --headless --path godot --editor --quit` |
| **J5** | `docs/` | Refresh `docs/README.md` | Visual check | `[ ]` | `cat docs/README.md` |

## Execution Order (per @SEQ)
```
Wave 1: J1 || J2     (render + scenes in parallel)
Wave 2: J3 || J4     (ui + autoload in parallel)  
Wave 3: J5           (docs - single scope, fast)
```

## Coordination Protocol

### For Each Worker
1. **Read scope-bounded files only** — respect `[SCOPE_INVALID]` containment
2. **Implement goal** per `@JOB` line
3. **Run gate command** before declaring done
4. **Write debrief** to `ORCH_DEBRIEF_J{n}.md` with:
   - Files changed (paths only)
   - Gate command output (exit code + key lines)
   - Hash of debrief content (for loop detection)

### For Each Verifier
1. **Fresh check** — re-run gate command independently
2. **Compare debrief hash** — reject if duplicate (loop guard)
3. **Mark `[X]` or `[!]`** on `@JOB` line in `BUILD_PLAN.md`
4. **Escalate `[!]`** with specific failure reason

### Orchestrator (this agent)
- Enforce `MAX_CONCURRENCY = 2` — never more than 2 active workers
- After Wave 1 completes: compact context, verify J1+J2, then launch Wave 2
- After Wave 2 completes: compact context, verify J3+J4, then launch Wave 3
- Final: run all gates, produce `2 + 2` code review (2 recs + 2 suggestions)

## Communication Files
| File | Purpose |
|------|---------|
| `BUILD_PLAN.md` | Source of truth — `@JOB` status mutated in place |
| `ORCH_DEBRIEF_J1.md` .. `J5.md` | Worker outputs + hashes |
| `ORCH_VERIFICATION_J1.md` .. `J5.md` | Verifier results |
| `ORCH_REVIEW.md` | Final `2 + 2` composer output |

## Loop Detection
- Debrief hash = SHA256 of debrief content
- If verifier sees duplicate hash → mark `[!]` escalate
- Max revision cycles per job: **3** (per `MAX_REVISION_CYCLES`)

## Ban List (enforced per `@BAN`)
- `godot/project.godot` — project config, do not touch
- `.godot/` — engine cache, ignore
- `blender/__pycache__/` — committed noise, safe to delete but don't modify
- `*.uid` — Godot resource IDs, never hand-edit

## Next Action
Launch **Wave 1**: Spawn Worker J1 (godot/render) + Worker J2 (godot/scenes) in parallel.
Each worker gets: this file, `BUILD_PLAN.md`, and their single `@JOB` line.