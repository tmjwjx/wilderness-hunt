# 洪荒猎场

原始洪荒题材的单人俯视角生存游戏，使用 Godot 4.7 和 GDScript。

- Mac 本地试玩时，在 Finder 打开项目的 `build` 文件夹，双击 `Wilderness Hunt.app`。[0.9.45 Mac 验收记录](docs/洪荒猎场-0.9.45验收记录.md)
- 开发时用 Godot 打开 [godot/project.godot](godot/project.godot)，按 F5 运行。
- [游戏设计](docs/洪荒猎场-游戏设计.md)记录玩法、首发范围和验收标准。[制作计划](docs/洪荒猎场-24周制作计划.md)记录各阶段交付。
- [0.8.0 验收记录](docs/洪荒猎场-0.8.0验收记录.md)记录四猎场开放、实时猎人名册与局内动作。
- [0.7.5 验收记录](docs/洪荒猎场-0.7.5验收记录.md)记录确认框输入修复和旧档升级、回退。
- [0.7.4 验收记录](docs/洪荒猎场-0.7.4验收记录.md)记录营地能力面板、战败重试和发行载荷回归。
- [0.7.3 验收记录](docs/洪荒猎场-0.7.3验收记录.md)记录四场首领战的蓄力动作与音画复验。
- [0.7.2 验收记录](docs/洪荒猎场-0.7.2验收记录.md)记录原生窗口在存档失败时的退出保护。
- [0.7.1 验收记录](docs/洪荒猎场-0.7.1验收记录.md)记录回退存档保护和独立程序启动。[0.7.0 验收记录](docs/洪荒猎场-0.7.0验收记录.md)记录战场补给、道具叠加和双股投索。[0.6.9 验收记录](docs/洪荒猎场-0.6.9验收记录.md)记录连续存档修复、猎人被动和普通野兽走位。[0.6.8 验收记录](docs/洪荒猎场-0.6.8验收记录.md)记录营地资源出售和兽群行为。[0.6.7 验收记录](docs/洪荒猎场-0.6.7验收记录.md)记录装备触发、营地返还和旧档兼容。[0.6.6 验收记录](docs/洪荒猎场-0.6.6验收记录.md)记录四场首领战的机制和回归。[0.6.5 验收记录](docs/洪荒猎场-0.6.5验收记录.md)记录敌人反制和武器差异。[0.6.4 验收记录](docs/洪荒猎场-0.6.4验收记录.md)记录首发目录的四项机制和旧档兼容。[0.6.3 验收记录](docs/洪荒猎场-0.6.3验收记录.md)记录试玩数据、内容回归和可复跑的发布流程。[0.6.2 验收记录](docs/洪荒猎场-0.6.2验收记录.md)记录存档并发和中断恢复。[0.6.1 验收记录](docs/洪荒猎场-0.6.1验收记录.md)记录首领节奏和四图三档通关。[0.6.0 验收记录](docs/洪荒猎场-0.6.0验收记录.md)保留性能基线。
- 本机导出的游戏包放在 `build/`。Git 跟踪源码、素材和配置。
- [商店文案](docs/洪荒猎场-商店文案.md)提供简体中文和英语的产品介绍。[素材来源](docs/洪荒猎场-素材来源.md)记录插画、图标、音乐和第三方说明。
- 主菜单的「狩猎图鉴」可查看已遇见的野兽、已发现的武器、各猎场难度进度和最近 24 局的用时、路线、配装和受伤来源。设置可切换简体中文和英语，并独立调节音乐、音效和屏幕震动。

## 回归检查

先导入资源，再检查猎场、营地交易、波次、存档、模拟手柄和发行界面功能。

```sh
godot --headless --path godot --editor --import --quit
godot --headless --path godot --script res://tests/first_hunt.gd
godot --headless --path godot --script res://tests/world_hunt.gd
godot --headless --path godot --script res://tests/controller_input.gd
godot --headless --audio-driver Dummy --path godot --script res://tests/combat_audio.gd
godot --headless --path godot --script res://tests/release_features.gd
godot --headless --path godot --script res://tests/save_transactions.gd
godot --headless --path godot --script res://tests/checkpoint_continuity.gd
godot --headless --path godot --script res://tests/rollback_guard.gd
godot --headless --path godot --script res://tests/quit_guard.gd
godot --headless --path godot --script res://tests/content_mechanics.gd
godot --headless --path godot --script res://tests/item_mechanics.gd
godot --headless --path godot --script res://tests/item_limits.gd
godot --headless --path godot --script res://tests/route_caches.gd
godot --headless --path godot --script res://tests/route_previews.gd
godot --headless --path godot --script res://tests/enemy_counterplay.gd
godot --headless --path godot --script res://tests/weapon_targeting.gd
godot --headless --path godot --script res://tests/weapon_patterns.gd
godot --headless --path godot --script res://tests/boss_dry_forest.gd
godot --headless --path godot --script res://tests/boss_marsh.gd
godot --headless --path godot --script res://tests/boss_volcano.gd
godot --headless --path godot --script res://tests/output_items.gd
godot --headless --path godot --script res://tests/control_items.gd
godot --headless --path godot --script res://tests/survival_items.gd
godot --headless --path godot --script res://tests/economy_items.gd
godot --headless --path godot --script res://tests/resource_trading.gd
godot --headless --path godot --script res://tests/enemy_groups.gd
godot --headless --path godot --script res://tests/elite_followups.gd
godot --headless --path godot --script res://tests/hunter_perks.gd
godot --headless --path godot --script res://tests/ordinary_attacks.gd
godot --headless --path godot --script res://tests/normal_runs.gd -- --all-difficulties
godot --headless --path godot --script res://tests/normal_runs.gd -- --roster
```

macOS 若从官网下载 Godot，可用应用包里的 `Contents/MacOS/Godot` 替换命令中的 `godot`。

核对独立包的并发存档或退出行为时，使用 `--main-pack` 加载该包，并将同一份载荷的绝对路径作为 `-- --verify-pack <载荷路径>` 传给 `save_transactions.gd` 或 `quit_guard.gd`。两项测试启动的子进程也会加载这份载荷。

`godot --headless --path godot --script res://tests/combat_budget.gd` 记录四个猎场第 15 波高密度场景的战斗逻辑耗时。使用同一引擎和机器对照各版本，输出中的状态指纹用于检查结果是否一致。

在原生窗口运行 `godot --path godot --audio-driver Dummy --script res://tests/peak_render.gd` 可复测 1080p 窗口下的四猎场帧时间。战斗精灵的几何绘制改动后，可用原生 Godot 运行 `res://tests/bake_arena_atlas.gd` 重新生成并导入图集。

Mac 上可用 `godot --windowed --resolution 300x115 --audio-driver Dummy --path godot --script res://tests/telegraph_visibility.gd -- <绝对路径的空测试目录>` 检查首领攻击和地形预警能否穿过兽群遮挡。测试读取独立 GPU 画布的像素，并写出六张对照画面中的预警画面。

使用 `python3 godot/tests/native_soak.py --godot <编辑器可执行文件> --pack <已编号的候选载荷>` 可全程无窗口跑完四个普通猎场。载荷为 Mac 应用内的 PCK 或 Windows 解压后的 EXE，验收在目标系统运行。历史载荷使用构建清单对应提交的验收脚本。也可显式传入 `--background`。

脚本按固定步长驱动游戏场景，校验各波和营地的存档，并在每局第四个营地重新载入进度。配合 `--all-difficulties`，每图会通过结算页依次挑战苛猎和洪荒。结束后会启动独立的无窗口进程复查记录与解锁，并从名册逐个用九位新解锁的猎人开局。脚本将事件、内存采样和存档写到独立目录。

加 `--probe` 可只做资源加载检查。传入 `--realtime` 会以 1× 速度和实际 60 Hz 物理时钟，在无窗口的同一进程中连续跑三局，并记录每个营地的存档与内存采样。使用 `--window` 可进行原生窗口的连续三局检验，并记录桌面绘制、音频驱动和手柄连接。Mac 上可用 `--offscreen` 在独立 GPU 画布上绘制同样的三局，采样 1080p 画面，不向桌面提交绘制帧。

## 本地导出

安装与编辑器版本匹配的 Godot 导出模板。在 Mac 运行 `python3 tools/package_release.py --godot <编辑器可执行文件>`。双击 `build/Wilderness Hunt.app` 试玩。验证通过且游戏已退出时，新包会替换这个固定入口。同版本重打包会同步更新对应的 ZIP 和构建清单，历史版本通过各自的 ZIP 留档。脚本从实际引擎和项目生成第三方说明，并验证应用签名、架构和载荷。候选包的实机流程见[实机试玩验收表](docs/洪荒猎场-实机试玩验收表.md)。

打包时，脚本会在替换应用之前检查游戏进程。如果游戏仍在运行，本次输出已验证的 ZIP 和构建清单。退出游戏后，可用 `python3 tools/package_release.py --install-macos "<构建清单>"` 从该 ZIP 更新固定入口。选择早期版本的构建清单可回退。

Mac 上可以按 `⌘W` 关闭游戏窗口。营地会保存当前进度。战斗中退出后，继续狩猎会从本波开局恢复。

构建清单记录 Mac 导出程序的独立启动证明，以及两个游戏载荷在 Mac 上的加载结果。Mac ZIP 还会单独解压并验证应用签名、载荷和可执行文件的指纹，再直接启动。对于已有的 0.7.1 应用，运行 `python3 tools/package_release.py --archive-existing-macos "<构建清单>"` 即可在原目录生成 Mac ZIP 和对应的 `Portable Manifest.json`，原清单可继续用于查验裸应用。

将测试 ZIP 与清单放在同一目录，在目标系统用 `python3 tools/verify_desktop_launch.py "<构建清单>"` 复跑独立启动检查。Windows 可用 `py -3` 替换 `python3`。两端都使用新建的隔离档案，结果标明无窗口模式。当前 Mac 候选包采用本地临时签名，按对外发行渠道另行验收签名、公证和安装。

Mac 的启动检查和 `native_soak.py` 均接受 `--macos-arch arm64` 或 `--macos-arch x86_64`，用来显式选择启动架构。Apple 芯片上的 `x86_64` 测试使用系统已安装的 Rosetta。

## 商店实拍

在 Mac 使用与清单一致的 Godot 编辑器，从对应版本的候选包 ZIP 录制素材。命令会打开原生游戏窗口，在独立档案中运行，按游戏的 16∶10 比例输出 1728 × 1080 截图及 MP4 实录，并记录候选包与素材的指纹。

```sh
python3 tools/capture_release_media.py --godot "<编辑器可执行文件>" \
  --manifest "<应用旁的构建清单>" --output "<新素材目录>"
```

通过 `--check` 可以无窗口复跑取景场景和实际游戏流程，输出场景检查记录。

音乐的原始音轨随源码提交。需要重制时运行 `python3 tools/generate_music.py`，然后在 Godot 重新导入。

## Mac 游戏内更新

0.9.45 起，主页设置提供「检查更新」。游戏启动时静默查询稳定版，主页提示可用更新，战斗中的提示推迟到营地。营地保存并返回主页后可以下载、安装并重启。Sparkle 2 使用已嵌入的 Ed25519 公钥核对版本清单和更新包，沿用原 App 的安装位置与游戏存档。0.9.44 及更早版本需要手动安装一次支持更新的版本。

Mac 打包会下载并校验固定版本的 Sparkle SDK。离线构建可用环境变量 `SPARKLE_ARCHIVE` 指定该版本的官方 tar.xz。普通本地构建只用公钥。准备发布时，用发布机上的游戏专用钥匙串账户 `com.tmjwjx.wildernesshunt.updates` 签名。

```sh
HUNT_RELEASE_NOTES='本版更新说明' python3 tools/package_release.py \
  --godot /path/to/Godot.app/Contents/MacOS/Godot --sign-update-feed --output /path/to/candidate
```

若候选包已经打好，可用 `python3 tools/package_release.py --sign-existing-feed "<构建清单>"` 对已核对指纹的原 ZIP 单独生成签名清单。

在 GitHub 建立与清单版本相符的 `v版本号` 稳定 Release，上传 `appcast.xml` 和 Mac ZIP。ZIP 资产名将空格换成点，须与清单中的下载地址一致。检查归档可下载后再将此版本设为 latest。客户端从 `https://github.com/tmjwjx/wilderness-hunt/releases/latest/download/appcast.xml` 查询。更新签名私钥应由发布方备份保管，公开分发时另行验证 Developer ID 签名及公证。
