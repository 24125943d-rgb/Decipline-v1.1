# Battle intervention plan

## M1 — Lifecycle and execution isolation (IN PROGRESS)
- [x] Inspect bootstrap, combat components, compiler and existing startup tests; verify Godot pause/signal semantics.
- [x] Scene-local BattleController and explicit Start/Pause/Resume/End buttons; default bootstrap autostart off.
- [x] Build and compile all ABC snapshots before starting any runner.
- [x] Lock link/unlink/path setter/start during battle; stop remains available.
- [x] Compiler execution gates and chase coroutine pause gate; active-delta cooldown/chase clocks.
- [x] Lightweight manual ownership generation API on CombatHost.
- [x] Preserve camera transform; allow camera processing during pause.
- [x] Two bounded foundation tests passed (pause clocks/binding gate; stale ownership release).
- [ ] Complete transactional start barrier for reentrant startup failure (preflight currently precedes sequential commits).
- [ ] Lock validation/application entry points consistently; prevent program editor application during battle.
- [ ] Audit selector and camera UI paused interaction; selector not changed yet.
- [ ] Add integration tests: actual movement freeze, same runner/target resume, chase blocked/timeout freeze, failed preflight zero starts, paused scene exit cleanup, downed cancellation.
- [ ] Run old bootstrap/compiler/Decipline/combat regression suites; update assertions only where API intentionally changed.
- [ ] Harden manual takeover against runner stop cancelling a newer manual command; chase generation protects stale chase finish only.
- [ ] Audit movement.walk coroutine pause behavior (strict combat chase is gated, generic walk is not yet).
- [ ] Decide reset semantics (scene reload recommended; no reset API yet).

### Current APIs for next agent
- Scene `BattleController`: `start() -> bool`, `pause() -> bool`, `resume() -> bool`, `end()`, `friendly_roster() -> Array[Node]` (A/B/C), `state_changed(state)`.
- States: preparation -> preparing -> running <-> paused -> ended. Failed preparation ends battle.
- `CharacterDecipline.prepare_snapshot()` caches compiled report; `start_snapshot()` consumes it; `battle_locked` guards binding/start. Snapshot methods are controller-facing, not secured capabilities.
- `CharacterCombatHost.execution_allowed()` gates on tree pause, battle_suspended and manual_control.
- `begin_manual_control() -> generation`, `end_manual_control(generation) -> bool`. This milestone supplies API only, not movement/turn UI.
- `active_seconds` advances only while execution is allowed; Attack cooldown uses physics delta.
- Bootstrap retains its old states and explicit `prepare_and_start()` for existing tests.

## M2 — Friendly selection and intervention panel (TODO)
- [ ] Integrate ABC roster with selection, reject enemies/downed/removed actors.
- [ ] Show selected actor, battle state and current control owner.
- [ ] Keep controller/selection/camera controls usable while paused without changing initial camera transform.
- [ ] Disable character program editing/application during active battle.
- [ ] Add selection/lifecycle tests and English diagnostics.

## M3 — Manual movement and facing (TODO)
- [ ] Acquire tokenized ownership and yield AI before manual commands.
- [ ] Implement turn/movement UI, world-relative intent and cancellation.
- [ ] Release only matching generation; stale coroutine cleanup must never stop manual commands.
- [ ] Define AI continuation target/runner behavior after intervention.
- [ ] Test rapid takeover/release, pause, downing and actor removal.

## M4 — Integration and acceptance (TODO)
- [ ] End/reset/scene-exit cleanup across every lifecycle state.
- [ ] Full bounded regression matrix for bootstrap, compiler, movement, attacks and chase.
- [ ] Manual acceptance only when requested; no automatic AI/playtest agents.
- [ ] Document public API, limitations and final evidence; mark M1 complete only after remaining checks pass.

## Latest bounded M4 delivery (partial; not acceptance complete)
- Implemented English player panel in battle_player_ui.gd: state-dependent Start/Pause/Resume/End, Reset (end then deferred reload), ABC selection, Turn/Move, Confirm/Cancel, owner/budget/configurable-default readout and visible queue. No program editing controls.
- Ground ray picking rejects non-Floor hits; backend checks radius/safe ground. ImmediateMesh circle/arrow previews do not move actors. Replacement now clears confirmation. UI uses GUI consumption and unhandled world input. Camera UI processes while paused; mouse drag release recovered even when GUI consumes release. Camera transforms/radii/stance/attack policies unchanged.
- Tests executed serially: manual backend 2/2; new player UI API integration 1/1; full suite 231 passed, 5 failed. This is NOT UI playthrough evidence. No full-game-playtest agent or live smoke was run.
- Full-suite failures: compiler exact-source expectation (two tests require explicit pause gates), downed-during-chase cleanup, stance startup locked validation expectation, resumed generated runner after scene teardown (reported by subsequent vision test). Stance test now uses controller.start and expects locked validation; fix not yet rerun.
- Remaining: actual same-target/same-runner manual Chase integration and pause timeout test, manual wall/budget exhaustion/reset reload/target deletion/host exit matrix; runtime confirmation of world/UI event ordering and initial screenshot. Program configuration setter/application locks and transactional/reentrant startup audit are not complete. Do not mark M1–M4 complete.

## Regression repair follow-up (latest evidence; supersedes failure list above)
- Serial baseline reproduced 231 pass / 5 fail. Latest full suite: **236 pass / 0 fail**, errors=[]; existing appearance/hurtbox fixture warnings remain.
- Generated execute retains its own RefCounted owner across awaits. Execution gates check live tree membership; loop yield is guarded both before and after await. Golden strings remain literal exact comparisons, extended only for gates and owner lifetime.
- Chase checks actor/target validity before suspension wait, releases manual ownership on invalidation, and preserves CANNOT_ACT for downing rather than prematurely overwriting it with CANCELLED. Host lifecycle processing remains active while paused; gameplay clock remains gated. Controller removes orders whose manual ownership was released.
- Startup test now gives the committed batch five bounded frames to leave its initial suspension gate, retaining actual-command and distinct-runner assertions. Teardown regression in following vision test now passes.
- Source audit: Decipline link/unlink/start and public block_lab_path setter reject battle_locked; stop remains allowed. Prepared report contains compiled script, so subsequent lab edits do not recompile the running snapshot. Snapshot/start_snapshot and mutable public controller-facing fields remain trusted APIs, not a security boundary.
- Chase filtered run: 7 matching tests passed, but directory filter reports 29 unmatched files as errors (not product failures); subsequent unfiltered full suite passed all 236.
- Time-box priority was existing failures. No new same-runner/same-target manual Chase, manual-wall, paused target deletion/downing, real Reset reload or exhaustion matrix tests were added in this pass. Those acceptance gaps and live UI event ordering remain pending. M1–M4 must NOT be marked fully accepted. No playtest subagent used.

## Bounded intervention acceptance follow-up (latest; implementation != play acceptance)
- [x] Added collision-name-checked `tests/test_battle_intervention_lifecycle.gd`: real stance_trial, explicit controller start, real components/strict BlockLab generated runner. All waits bounded by frame counts; teardown stops and drains suspended coroutines before freeing fixtures.
- [x] Same Chase runner + command generation/count + same visible target after manual movement; paused physical position, active clock and attack cooldown unchanged. Manual fixture moves left to retain actual line-of-sight (rightward movement legitimately loses vision behind the existing obstacle).
- [x] Physical wall stops manual movement short of destination, no penetration; fixed preview origin, >3m rejection, paused confirmation has no movement/charge.
- [x] Three executed orders charge exactly three; cancel/replacement/repeated confirm do not charge; exhaustion rejected.
- [x] Paused downing/target deletion/host detachment removes manual orders; stale cancellation preserves newer ownership. End clears runner/orders/pause/locks including detached component; repeated end/free/new scene exercises reset boundary.
- [x] Fixes: end tolerates missing Decipline and releases remaining host manual ownership; exiting Decipline clears battle lock/snapshot; selector skips freed targets in stale vision snapshots.
- [x] Serial final evidence: new lifecycle **4/4**, old Decipline lifecycle **1/1**, complete tests **240 passed / 0 failed**, errors=[]; existing appearance/hurtbox fixture warnings remain.
- [ ] Remaining automated matrix: real `reload_current_scene` via Reset button (current test is end/free/new instance, not actual reload); component-exit immediate manual cancellation before End; explicit timeout-boundary/blocked-clock test beyond frozen active_seconds; abrupt host free without coroutine drain.
- [ ] Real mouse/UI play acceptance NOT performed: world pick vs GUI ordering, paused camera/selection interaction and real Reset click remain unverified. Existing UI API tests pass but are not mouse evidence. No playtest agent invoked.
- M1–M4 implementation/automated evidence improved above; do not mark all manual acceptance or remaining transactional startup audits complete.

### Prediction cleanup verification
- Pointer candidate → left-click lock → Confirm; entering setting mode cancels camera drag and guards camera mouse input. GUI panel hover preserves the candidate.
- Verbose exit diagnosis identified character_range.gd self-type copy metadata retention; copy now returns Resource, with duplicate semantics unchanged. Prediction UI: 3 passed, backend pose: 6 passed, no exit resource errors.
- Full serial suite: 252 passed / 2 failed (freed selected actor in renderer; lifecycle invalidation mode 2). Renderer now checks instance validity before casting; full suite has not been rerun after that guard. Remaining boundary additions and lifecycle failure are not declared complete.

## Time-boxed regression closeout
- Reproduced lifecycle mode 2 (target deletion), fixed terminal invalidation releasing manual ownership without removing execution gates. Component exit now releases ownership before clearing host binding; mode 4 assertion strengthened.
- Added intermediate real-runner movement direction/progress and unchanged runner/generation/command checks before destination; existing completion/resumption assertions retained.
- Serial evidence: lifecycle 4/4; prediction UI 3/3; complete tests **254 passed / 0 failed**, errors=[]. No exit resource-leak errors reported; pre-existing appearance/hurtbox fixture warnings remain.
- Initial camera and project.godot unchanged. No playtest subagent. Stretch viewport real-input mapping remains unverified. Additional dedicated scaledBody circle and non-Floor Confirm boundary tests were not added within this time box; existing prediction fold/delete/read-only tests passed in full suite.
- Tool caveat: edit_file produced incorrect offsets and corrupted snippets; repaired those snippets via typed execute_script file operations, then verified with full suite. No bash writes.
