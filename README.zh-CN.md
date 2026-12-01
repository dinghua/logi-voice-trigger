[English](README.md) | 简体中文

# logi-voice-trigger

在 macOS 上保留 **Logi Options+**（**不破坏 Logi Flow、Actions Ring 和现有手势**），且**无需常驻后台进程**，直接把鼠标按键绑定为 **右 Option**（或其他独立修饰键）的单/双击语音热键。

主要为 **Gemini Mac 客户端（Talk to Window）** 设计，同时适用于 **Superwhisper**、**Wispr Flow** 等依赖独立修饰键单击/双击的语音输入工具。

---

## 为什么需要它

在 macOS 上配合罗技 MX Master（或其他使用 Logi Options+ 的鼠标）用语音输入时，通常会同时撞上三个问题：

1. **Logi Options+ 无法单独绑定右 Option / Globe 键**：自带「键盘快捷键」录不进单个修饰键，「修饰键」也不区分左右 Option，更发不出苹果私有 `Fn / 🌐` 或稳定的双击右 Option。
2. **换掉 Logi Options+ 会丢掉核心功能**：BetterTouchTool、SteerMouse 或开源 HID++ 驱动都需要退出 Logi Options+，会导致 **Logi Flow** 跨机切换、**Actions Ring** 以及自定义滚轮手势直接失效。
3. **不想再挂一个常驻后台工具**：Karabiner-Elements、Hammerspoon 等常驻进程多一个开机自启和维护负担，且 Karabiner 无法稳定拦截 Logi Options+ 发出的软件模拟按键。

### 本项目的做法

利用 Logi Options+ 自带的 **`Open application`（打开应用程序）** 动作，配合一个只有 ~150 行 Swift 编译出来的「用完即退」微型 `.app`：

```text
鼠标拇指键
   │
   ▼
Logi Options+ ("Open application")
   │  （完整保留 Flow、Actions Ring 和其他所有按键）
   ▼
LogiVoiceTrigger.app
   ├─ LSBackgroundOnly = true（不弹 Dock 图标、不抢当前窗口焦点）
   ├─ 检测前台应用与 Gemini Talk to Window 浮层（无需录屏权限）
   └─ 使用 CGEventSource(.privateState) 发送纯净 CGEvent
      ├─ 前台是 Gemini 桌面端            ──▶ 直接发送 Cmd + D
      ├─ 其他应用 + Talk to Window 未开启 ──▶ 双击右 Option（呼出免提语音输入）
      └─ 其他应用 + Talk to Window 已开启 ──▶ 单击右 Option（结束录音并立即识别）
   └─ 约 150ms 内自动退出（零后台常驻）
```

### 解决的两个关键隐蔽坑

- **隔离 `.privateState` 防止 `⌘` 残留干扰**：Gemini Talk to Window 在呼出后会自动执行一次上下文抓取（模拟 `⌘C`），常常在系统 `.hidSystemState` 中残留 `Command` 标志位（`0x100000`）。如果模拟事件继承了系统状态，结束语音时发出的其实是 `⌘ + 右 Option`，导致 Gemini 忽略、关不掉浮窗。本项目使用 `.privateState` 并显式构造纯净位掩码（`0x80140` / `0x100`），彻底避免修饰键污染。
- **状态感知（`gemini` 模式，兼顾桌面端与 Talk to Window）**：在 **Gemini 桌面客户端**（`com.google.GeminiMacOS`）窗口内双击修饰键无效，必须用自带的 `⌘ + D`；在其他应用里则是「双击呼出 Talk to Window，说完单击结束」。通过判断前台应用和浮层状态，只需在 Logi Options+ 保留一套全局配置就能三态自动切换，无需再单独配置分应用方案。

---

## 环境要求

- macOS（同时支持 Apple Silicon 与 Intel Mac）
- 已安装 **Logi Options+**
- 仅需一次 **辅助功能（Accessibility）** 授权（无需录屏权限、无需输入监控权限）
- *（仅源码编译时需要）* Xcode Command Line Tools（系统带 `swiftc` 即可，若未安装可执行 `xcode-select --install`）

---

## 快速开始（1 分钟）

### 方式 A — 直接下载预编译版（最省事）

适合直接使用默认配置（**右 Option** + **Gemini Talk to Window** 智能切换）的用户：

1. 前往 [Latest Release](https://github.com/dinghua/logi-voice-trigger/releases/latest) 下载 `LogiVoiceTrigger-v*-macos-universal.zip`，解压后将 `LogiVoiceTrigger.app` 拖入 `~/Applications/`。
2. 由于预编译包使用的是本地 ad-hoc 签名（无付费苹果开发者证书），首次使用前执行一行命令清除浏览器下载的隔离标记：
   ```bash
   xattr -cr ~/Applications/LogiVoiceTrigger.app
   ```

### 方式 B — 本地源码编译（自定义按键/模式或完全自行审计）

全部源码仅约 150 行 Swift，几秒即可本地编完：

```bash
git clone https://github.com/dinghua/logi-voice-trigger.git
cd logi-voice-trigger
./build.sh
```

脚本会自动编译 `src/main.swift`，生成 `~/Applications/LogiVoiceTrigger.app`，完成本地签名并刷新 LaunchServices 注册。

### 2. 授予辅助功能权限（一次性）

1. 打开 **系统设置 → 隐私与安全性 → 辅助功能**。
2. 点击左下角 **`+`**，选择 `~/Applications/LogiVoiceTrigger.app` 并打开开关。

### 3. 在 Logi Options+ 中绑定鼠标键

1. 打开 **Logi Options+**，选择你的鼠标。
2. 点击 **Thumb button（拇指键）** 或你想映射的按键。
3. 在 **Other actions（其他操作）** 中选择 **Open application（打开应用程序）**，指定 `LogiVoiceTrigger.app`。

完成！现在**按一下鼠标拇指键呼出 Gemini 语音输入**（不会抢走当前窗口焦点），**说完再按一下即可结束并识别**。

---

## 自定义参数

`build.sh` 会把 `--key` 和 `--mode` 写入生成应用的 `Info.plist`（`LVTKey` / `LVTMode`），方便给不同语音工具或不同按键各自构建触发器：

```bash
# 默认：右 Option + Gemini 智能切换（未开双击 / 已开单击）
./build.sh

# 编译 Universal 通用二进制（同时包含 arm64 + x86_64）
./build.sh --universal

# 固定双击右 Option（适用于 Superwhisper / Wispr Flow 等）
./build.sh --key right-option --mode double-tap --name VoiceDoubleTap

# 固定单击右 Command 并输出到自定义目录
./build.sh --key right-command --mode single-tap --name RCommandTap --install-dir "$HOME/Applications"
```

### 支持的 `--key` 键值

`right-option`、`left-option`、`right-command`、`left-command`、`right-shift`、`left-shift`、`right-control`、`left-control`

### 支持的 `--mode` 模式

- `gemini` *（默认）*：前台是 Gemini 桌面客户端（`com.google.GeminiMacOS`）时发送 `⌘ + D`；在其他应用中检测 Talk to Window 浮层，未开启发双击、已开启发单击。
- `double-tap`：始终发送双击。
- `single-tap`：始终发送单击。

### 离线测试（`--dry-run`）

可以不发真实按键、无需辅助功能权限，直接检查参数解析和当前状态检测结果：

```bash
~/Applications/LogiVoiceTrigger.app/Contents/MacOS/LogiVoiceTrigger --dry-run
```

---

## 常见问题

- **重新运行 `./build.sh` 后按鼠标没反应**：
  每次重新编译都会改变本地 ad-hoc 签名的 CDHash，macOS 辅助功能列表里即使开关看起来还是打开的，实际可能仍绑在旧版哈希上。请在 **系统设置 → 隐私与安全性 → 辅助功能** 中选中 `LogiVoiceTrigger` 点 **`-` 删除**，再点 **`+` 重新添加**一次 `~/Applications/LogiVoiceTrigger.app`。
- **Gemini 客户端大版本更新后状态识别不准**：
  在开启 Talk to Window 浮窗的情况下运行 `--dry-run`，若显示 `geminiActive=false`，可查看 Gemini 浮窗的 `kCGWindowLayer` 并调整 `src/main.swift` 中 `isGeminiTalkActive()` 的层级判断后重新 `./build.sh`。
- **能否做成“长按说话、松开结束”？**
  受限于 Logi Options+ 的 `Open application` 只在按下时触发一次、不传递松开事件，本方案采用的是「按一下开 / 按一下关」的切换模式；实体键盘上的长按说话功能不受影响，可正常配合使用。

## 卸载

1. 在 **Logi Options+** 中把该按键改回其他动作。
2. 在 **系统设置 → 隐私与安全性 → 辅助功能** 中移除 `LogiVoiceTrigger`。
3. 删除 `~/Applications/LogiVoiceTrigger.app`。

## License

[MIT](LICENSE)
