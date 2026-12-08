# Voidra

## 引擎版本
- Godot 4.7

## 渲染器
- gl_compatibility

## 项目关键路径
├── scenes/ — 场景文件
├── scripts/ — GDScript 脚本
├── assets/ — 资源文件
├── addons/ — 插件
└── shaders/ — 着色器

## 主场景
- res://scenes/main.tscn

## Autoload
| 名称 | 路径 |
|------|------|
| VoidraLog | res://scripts/debug/voidra_logger.gd |
| Globals | res://globals.gd |
| InputManager | res://scripts/input/input_manager.gd |
| GameplayRecorder | res://scripts/debug/gameplay_recorder.gd |
| GameServer | res://scripts/network/game_server.gd |
| MCPRuntimeServer | res://addons/godot_mcp_toolkit/runtim… |

## Input Map
- actions: move_left, move_right, move_up, move_down, boost, brake, turbo, fire, restart, camera_look_left, camera_look_right, camera_look_up, camera_look_down, camera_recenter, pause，等 19 项

## MCP 规则映射
| 领域 | rules 文件 |
|------|-----------|
| 全部工具规则 | .claude/rules/godot-mcp.md |
| 核心决策树 | .claude/rules/godot-mcp-core.md |
| Game Bridge | .claude/rules/godot-mcp-bridge.md |
| 编辑器模式 | .claude/rules/godot-mcp-editor.md |
| UI 布局 | .claude/rules/godot-mcp-ui.md |
| 录制回放 | .claude/rules/godot-mcp-recording.md |
| 引擎陷阱 | .claude/rules/godot-mcp-engine-quirks.md |
| 运行时验证 / E2E | .claude/rules/godot-mcp-workflow-bridge-e2e.md |
| 改→跑→验证闭环 | .claude/rules/godot-mcp-workflow-verify.md |
| 安全编辑流 | .claude/rules/godot-mcp-workflow-safe-edit.md |

## GDScript 类型规范
- **严格类型标注**: `var speed: float = 100.0` (不要 `var speed = 100`)
- **函数参数和返回值**: `func move(dir: Vector2) -> void:`
- **@export 带类型**: `@export var health: int = 100`
- **@onready 带类型**: `@onready var sprite: Sprite2D = $Sprite2D`
- **信号用过去式**: `signal health_changed(new_value: int)`
- **常量 UPPER_SNAKE**: `const MAX_SPEED: float = 300.0`
- **PascalCase 节点名, snake_case 变量**
- **class_name 注册可复用类**: `class_name Player extends CharacterBody3D`

> 为什么重要：动态类型是 MCP 工具调用失败的首要原因（DEV.to 2026-05-20 横评确认）。

## 代码最佳实践
### 信号代替轮询
- **用信号驱动状态变化**，而非在 `_process` 中轮询检查
  ```gdscript
  # ❌ 每帧检查
  func _process(delta):
      if enemy.dead: queue_free()

  # ✅ 信号驱动
  func _ready():
      enemy.died.connect(queue_free)
  ```
- **缓存节点引用**：在 `_ready()` 中用 `@onready` 获取，不要在 `_process` 内 `get_node()`

### 分离关注点
- **管理器类只管逻辑**，UI 类只管显示，数据类只管状态
- 典型拆分：`BuildManager`（逻辑）+ `BuildUI`（界面）+ `BuildingData`（数据）
- 单个脚本超过 300 行时考虑拆分

### 避免常见陷阱
- **检查父类成员**：`velocity`、`position`、`state` 等常见名在 `extends CharacterBody3D` 时会覆盖基类属性
- **Godot 4 API 变更**：`AnimationPlayer.add_animation()` 已移除，用 `get_animation_library("").add_animation()`
- **默认动画库可能不存在**：首次添加动画前检查 `has_animation_library("")` 或创建 `AnimationLibrary`
- **减少每帧计算**：避免 `_process` 内的字符串拼接、数组创建、复杂数学运算
