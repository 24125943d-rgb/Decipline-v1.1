# 肉鸽模式实现（切片）

对应 `ROGUELIKE_BUILD_DESIGN.md` 的可运行切片。**只新增文件，未改动任何已有文件、未动 BlockSystem 子模块。**

## 文件

| 文件 | 职责 |
| --- | --- |
| `treasure_hook.gd` | 宝物的一条效果（stat / attr / resource / rule） |
| `treasure.gd` | 宝物 Resource（稀有度 / 标签 / 钩子） |
| `treasure_table.gd` | 静态宝物表（`register` / `find` / `find_by_rarity` / `find_by_tag` / `random_of_rarity`） |
| `treasure_catalog.gd` | 宝物数据（17 件，代码目录） |
| `run_state.gd` | 局内状态 + 宝物钩子分派（`stat` / `attr` / `resource`） |
| `event_option.gd` / `event_node.gd` | 事件选项与事件（代价 / 收益 / 门槛 / 赌博） |
| `event_catalog.gd` | 事件数据（8 个） |
| `level_node.gd` / `level_graph.gd` | 章节地图（节点 + 分支边 + `chapter_1()` 示例） |

## 与现有系统的接缝

- **stat 钩子**：就地改写 `CharacterAttack` / `CharacterMovement` / `CharacterVision` 的 `@export` 参数（`damage`、`attack_range`、`cooldown_seconds`、`fov_degrees`、`speed`、`view_radius`…），以及 `Character.max_hp` / `max_sanity`。**不替换角色脚本，不碰编译器。**
- **attr 钩子**：复用 `AttributeModifier`（`Kind.IN_RUN_PERMANENT`），施加到 `AttributeCharacter` 的六属性。
- **resource 钩子**：`RunState` 自身（护盾 / 齿轮币倍率 / 减伤 / 理智减伤）或角色（回血 / 回理智）。
- **rule 钩子**：仅记录到 `RunState.rules`，留给战斗层后续接入（循环次数、弹射、复读程序等）。

## 关键约定

- 稀有度是 `Treasure` 上的 `const` 整数：`RARITY_COMMON/RARE/EPIC/LEGENDARY/CURSED`（0~4）。
- stat 目标路径见 `RunState.STAT_TARGETS`；resource 名见 `RunState._apply_resource`。
- 标签（协同轴）：`追击 / 范围 / 攻击 / 过载 / 经济 / 护盾 / 理智 / 生命`。

## 测试

```text
tests/test_roguelike_treasure.gd   宝物表 / 目录 / 随机抽取
tests/test_roguelike_run_state.gd  stat/attr/resource 落到真实组件
tests/test_roguelike_event.gd      事件门槛 / 结算 / 赌博
tests/test_roguelike_level.gd      章节地图结构
```

沿用工程测试运行器约定：`extends Node`、`test_*` 返回 null=通过 / 字符串=失败原因、`before_each`/`after_each`。

## 相比设计稿的删减

- 宝物种从 34 → **17**：只保留能落到 `stat/attr/resource` 的；纯 `rule`（循环爆发、弹射、复读程序、因果倒置、时空折叠、病毒复制等）未实现，留作下一里程碑。
- 事件从 12 → **8**：去掉“交出宝物 / 献祭移除”等需要回滚已生效属性的选项；纯“解锁新积木”奖励不在本切片（需扩展 `character_program_contract.gd` 词汇表）。
- 敌人 / Boss 数值与战斗房间生成未落地（需在现有 `battle` 系统上接一层）；章节地图只交付数据结构与 `chapter_1()` 示例。
- 数据用**代码目录**而非 `.tres`，规避手写子资源序列化格式的坑；后续可再迁移为编辑器资源。
