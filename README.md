# 🐭 DECIPLINE v1.1

**Programming Autonomous Mouse Squads in a Tactical-Pause 3D Roguelike**

*COMP4122 Game Development Project · Department of Computing, The Hong Kong Polytechnic University · Built with Godot 4.7.2*

---

> [!IMPORTANT]
> ### 🎮 Playable Windows Executable (`Decipline.exe`) — Direct Download & Launch
>
> **No Godot installation required.** The ready-to-play standalone Windows 64-bit build is published on this repository's **GitHub Releases (`v1.1`)**:
>
> - **One-Click Direct Download:** [**Download `Decipline_v1.1_win64.zip` (95.4 MiB)**](https://github.com/24125943d-rgb/Decipline-v1.1/releases/download/v1.1/Decipline_v1.1_win64.zip)
> - **GitHub Release Page:** [Releases → `v1.1`](https://github.com/24125943d-rgb/Decipline-v1.1/releases/tag/v1.1) *(also accessible from the right-hand **Releases** sidebar)*
> - **Executable Inside Archive:** **`Decipline_v1.1_win64/Decipline.exe`** *(also includes `README_QuickStart.md`)*
>
> **How to Run (3 Steps):**
> 1. Click [**Download `Decipline_v1.1_win64.zip`**](https://github.com/24125943d-rgb/Decipline-v1.1/releases/download/v1.1/Decipline_v1.1_win64.zip) and extract the archive to any local directory.
> 2. Open the extracted `Decipline_v1.1_win64/` folder.
> 3. Double-click **`Decipline.exe`** to launch directly into the Main Menu (`1920×1080`).

---

## 1. Project Overview

**DECIPLINE v1.1** is a 3D tactical-programming roguelike that fuses **pre-battle visual block programming**, **real-time 3D autonomous squad combat**, **budgeted tactical-pause intervention**, and **Home Base / Roguelike meta-progression**.

Instead of relying on high-APM micromanagement or purely passive auto-battling, players:
1. **Author combat AI visually** using a drag-and-drop Abstract Syntax Tree (AST) block editor (`BlockLab`) that transpiles directly to native GDScript.
2. **Build and equip a 3-unit cyber-mouse squad** in a persistent Home Base (`HomeModule`), assigning distinct behavior programs (*Range Tactics*, *Contact Rush*, or *Custom Program*) to each unit.
3. **Traverse a 12-node branching expedition** (*Rust-Code Corridor — Chapter 1*) featuring combat, elite, boss (*Core MAINFRAME*), event, shop, and rest nodes.
4. **Intervene surgically during 3D battles** via a strictly budgeted tactical-pause queue (**3 adjustments per battle**) whenever autonomous AI encounters tricky obstacle geometry or ambush formations.

---

## 2. How to Play (2-Minute Quick-Start)

### Step 1 — Program Your Squad (`◈ CODE`)
From the **Main Menu** click **`◈ CODE`** (or **`🧩 Edit Block Program`** inside Home Base):
- Switch between **3 persistent program slots** (`Slot 1: Range Tactics`, `Slot 2: Contact Rush`, `Slot 3: Custom Program`).
- Click blocks in the left **Block Toolbox** (`IF`, `WHILE`, `Attack`, `Chase`, `Enemy.visible.*`, `Attack-range`, `Self`) and snap them into strongly typed slots.
- Drag unwanted blocks to **`🗑 Drop Block Here to Delete`**, or load presets anytime.
- Confirm **`Valid Program`** in the status bar and click **`Save`**.

### Step 2 — Build & Assign Your Squad (`▶ START` → Home Base)
- **`🏭 Production`**: Spend Gold and Herbs at the **Character Nest** to recruit nimble **Mouse Scouts** or upgrade facilities for **Mouse Guards** and consumables.
- **`🐭 Roster`**: Click **`Program: Slot X`** on each unit to bind its AI script, then click **`Assign to Squad`** (up to 3 units).
- Click **`⚔ Depart`** to enter the expedition.

### Step 3 — Navigate the Corridor (Expedition Map)
- Click any glowing branch choice button (or click the map to walk your 3D mouse avatar) across the 12-node Chapter 1 graph (`🔥 Combat / Elite`, `📜 Event`, `🛒 Shop`, `⛺ Rest`, `💀 Boss`).

### Step 4 — Supervise & Pause-Adjust (3D Combat)
- Your mice execute their compiled block programs autonomously using 3D line-of-sight vision cones and range checks.
- Press **`P`** (or **`Space`** in controller mode) to freeze time and spend up to **3 tactical adjustments per battle**:
  1. Select a living ally portrait (bottom-right).
  2. Queue **`Turn 90 deg (T)`**, **`Move 2m (M)`**, **`Attack Nearest (G)`**, or **`Undo (U)`** (or hover floor → left-click to lock → **`Confirm`** in free-aim prediction mode).
  3. Resume to watch your queued orders execute before autonomous AI seamlessly takes back control.

### Controls & Shortcuts

| Context | Input / Shortcut | Action |
| --- | --- | --- |
| **Camera** | `W` `A` `S` `D` or Mouse Drag | Pan orbit camera pivot on the arena XZ plane |
| **Camera** | `Q` / `E` · Scroll Wheel · `R` | Orbit yaw · Zoom distance · Reset camera view |
| **Camera** | `F` | Toggle third-person follow close-up on selected unit |
| **Battle** | `P` or `Space` | Toggle tactical pause / resume |
| **Battle HUD** | `T` / `M` / `G` / `U` | Queue Turn 90° / Move 2m / Attack Nearest / Undo |
| **Free-Aim Mode** | Left Click → `Confirm` / `Cancel` | Lock 3D ground preview target and commit manual order |
| **BlockLab** | Drag Toolbox → Slot / Trash | Assemble or delete AST code blocks |

---

## 3. Technical Highlights & Architecture

DECIPLINE v1.1 is engineered with strict modular separation and automated verification rather than ad-hoc prototype scripts:

| Metric | Count |
| --- | --- |
| **Core Source Scripts** | **100** `.gd` files (**15,443 LOC**) |
| **Automated Test Suites** | **52** `.gd` files (**8,922 LOC**) |
| **Latest Full Serial Regression** | **254 passed / 0 failed** (zero exit resource leaks) |
| **Godot Scenes & Resources** | **26** `.tscn` scenes · **29** `.tres` resources |

### Key Engineering Features
- **Strictly Sandboxed `BlockSystem/` Submodule (24 scripts, 3,350 LOC):** Enforces five automated architectural invariants (`test_block_system_architecture.gd`)—zero reverse `res://` dependencies into the main game, pure `RefCounted` AST `Core/` with zero `Node` dependencies, theme-driven `Logic/` with zero hardcoded visual literals, script-free `Art/` `.tres` assets, and `Prefabs/` as the sole 3-layer assembly point.
- **Native GDScript Transpilation & Probe Injection (`ASTCompiler.gd`):** Compiles visual ASTs into native in-memory GDScript rather than interpreting trees per tick, hoisting sub-expressions into temporaries (`_t0`, `_t1`, …) with deterministic structural-path `trace_block` probes and frame-yielding loop safety guards.
- **Non-Invasive Program Execution (`CharacterDecipline` & `CharacterProgramContract`):** Validates player programs against a 7-tool whitelist (`Self`, `Enemy.visible`, `Enemy.visible.exists`, `Enemy.visible.closest`, `Attack-range`, `Attack`, `Chase`) and executes compiled bytecode inside ephemeral `RefCounted` runners—**never replacing `Character.gd`**—while locking bindings during battle.
- **Generation-Tokenized Tactical Pause (`CharacterCombatHost` & `BattleManager`):** Uses monotonic ownership tokens (`begin_manual_control` / `end_manual_control(gen)`) so stale asynchronous AI chase coroutines can never cancel or race with fresh manual player commands, while gating active clocks and attack cooldowns during pause.
- **Decoupled 3D Spatial Perception (`CharacterVision` & `CharacterRange`):** Combines reusable `CIRCLE` / `SECTOR` / `BOX` geometric resources with 3-height line-of-sight probes (`[0.25, 0.60, 1.02]` of unit height) against a `3×3` horizontal hurtbox grid so low cover behaves distinctly from full obstacles.
- **Full-Loop Persistence & Non-Invasive Roguelike Hooks:** `HomeModule` provides a single facade with fault-tolerant JSON persistence; `scripts/roguelike/` ships a 12-node Chapter 1 graph, 17 relics, and 8 events hooking into component stats and 4-tier `AttributeModifier`s without modifying core character scripts.

---

## 4. Repository Structure

| Path | Description |
| --- | --- |
| [GitHub Release `v1.1`](https://github.com/24125943d-rgb/Decipline-v1.1/releases/tag/v1.1) | **Standalone Windows 64-bit playable build (`Decipline_v1.1_win64.zip` → `Decipline.exe`)** |
| `BlockSystem/` | Self-contained visual AST submodule (`Core/`, `Logic/`, `Art/`, `Prefabs/`) |
| `scripts/` | Character components, 3D vision/range, program contract, camera, and tactical UI |
| `scripts/battle/` | `BattleManager`, `BattleRequest`, `BattleResult`, `EnemyBrain` |
| `scripts/home/` | Home Base domain (`core/`, `definitions/`, `services/`, `state/`, `ui/`) |
| `scripts/roguelike/` | Chapter 1 `LevelGraph`, `TreasureCatalog` (17), `EventCatalog` (8), `RunState` |
| `scripts/E/` | `BattleEntry` runtime bridge (formations, spawning, AST binding, settlement) |
| `scenes/` | Main menu, expedition map, Home Base, combat arenas, and standalone lab scenes |
| `data/` | `.tres` resources for Home Base economy and temporary attribute modifiers |
| `tests/` | 52 GDScript automated unit, integration, and lifecycle regression test suites |

### Technical & Engineering Documentation
- [`PROJECT_GOALS.md`](PROJECT_GOALS.md) — Core Decipline execution contract & programmatic invocation guide
- [`BlockSystem/README.md`](BlockSystem/README.md) — 5 decoupling rules, staged design notes, and 12 Godot 4.7.2 engine findings
- [`BATTLE_INTERVENTION_PLAN.md`](BATTLE_INTERVENTION_PLAN.md) — M1–M4 tactical intervention roadmap, agent handoff specs, and 254-test regression log
- [`scripts/roguelike/README.md`](scripts/roguelike/README.md) — Roguelike slice architecture, hooks, and scope notes

---

## 5. Running from Source (Godot 4.7.2)

If you prefer running or inspecting the project inside the Godot Editor:
1. Open **Godot 4.7.2** and import `project.godot` from the repository root.
2. Wait for initial asset import to finish (the 3D mouse model `小鼠3d模型.glb` is ~53 MB).
3. Press **`F5`** to launch the full game from `scenes/app/MainMenu.tscn`.

You can also open any standalone module test scene and press **`F6`**:

| Scene | Purpose |
| --- | --- |
| `scenes/app/MainMenu.tscn` | Full game entry (Main Menu → Home Base → Expedition → 3D Combat) |
| `scenes/block_lab.tscn` | Standalone 2D visual AST block editor & ProgramLibrary slots |
| `scenes/stance_trial.tscn` | 3D tactical-pause combat & AI program arena |
| `scenes/vision_trial.tscn` | 3D FOV cone, occlusion probes, and range geometry lab |
| `scenes/home/home.tscn` | Standalone Home Base production, roster, and JSON save scene |
| `scenes/character_lab.tscn` | Base character & attribute component sandbox |

> Note: Editor-only tooling (`addons/ziva_agent/`), `.godot/` caches, and local credentials are excluded via `.gitignore` and are not required to play or run the project.

---

## 6. Development Team (COMP4122)

| Member | Student ID | Primary Module |
| --- | --- | --- |
| **Kwok Chi Hei** | `23089109d` | Module A — Combat, Character, Vision & Tactical Intervention |
| **RUAN Zhihan** | `24125943d` | Module B — `BlockSystem` Submodule, AST Compiler & BlockLab |
| **Shao Ziyu** | `24108098d` | Module C — Home Base Economy, Roster & Save Persistence |
| **Yue Nuting** | `24113439d` | Module D — Roguelike Map Graph, Treasures, Events & RunState |
| **TIN WING YAN KITTY** | `24074479d` | Module E — App Loop, `BattleEntry` Integration & UI/UX Polish |
| **LIU Yiyang** | `25099143d` | Project Development & Collaboration |
