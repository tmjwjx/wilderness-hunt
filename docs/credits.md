# 美术、音乐与第三方许可

[返回项目首页](../README.md)

## 画面

- [营地插画](../godot/assets/camp-illustration.png)使用 ChatGPT 的图像模型生成，原始 PNG 保留了 OpenAI 的 C2PA 内容凭证。
- 燧石兽印是游戏的应用图标，也出现在战斗页眉。[图标绘制脚本](../tools/generate_app_icon.gd)
- 猎人、野兽及部分攻击特效由 Godot 绘制并烘焙成战斗图集。起手武器演示和实战共用角色绘制逻辑。[战斗绘制](../godot/scripts/arena.gd) · [图集脚本](../godot/tests/bake_arena_atlas.gd)
- 地面纹理、密林树根和派生武器分别由项目脚本生成。营地、背包和图鉴共用一套界面图标。[地形](../godot/scripts/terrain.gd) · [树根](../godot/tests/bake_forest_roots.gd) · [武器](../tools/generate_weapon_variants.gd) · [界面图标](../godot/scripts/hunt_icons.gd)
- 首页截图取自 0.9.44 的 Mac 游戏画面，包含中文和英文界面。

## 音乐与音效

营地和四个猎场各有一段循环配乐。旋律、节奏与音色在项目脚本中定义，战斗和交易音效在游戏运行时合成。[音乐生成](../tools/generate_music.py) · [音效](../godot/scripts/sound_bank.gd)

## 第三方组件

| 组件 | 用途与许可 |
| --- | --- |
| [Godot Engine](https://godotengine.org/license/) | 游戏引擎，MIT 许可。导出包附带引擎及其第三方声明。 |
| [Noto Sans SC](../godot/assets/NotoSansSC-OFL.txt) | 界面字体，SIL Open Font License 1.1。部分数字使用系统等宽字体。 |
| [Sparkle](https://github.com/sparkle-project/Sparkle/blob/2.10.1/LICENSE) | macOS 应用内更新。Mac 包内附 Sparkle-LICENSE.txt。 |
