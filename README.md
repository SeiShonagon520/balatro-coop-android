<div align="center">

# Balatro Co-op · 小丑牌安卓双人联机

**手机与电脑一起打盲注、逛共享商店，安卓还可在游戏内搜索与安装模组。**

<p>
  <a href="https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.4.7/BalatroCoop-0.4.7-Android.apk"><img src="https://img.shields.io/badge/GitHub-Android_APK-238636?style=for-the-badge&logo=android&logoColor=white" alt="下载 Android APK"></a>
  <a href="https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.4.7/BalatroCoop-0.4.7-Mod.zip"><img src="https://img.shields.io/badge/GitHub-PC_/_Mod_更新包-1f6feb?style=for-the-badge" alt="下载 Mod 更新包"></a>
</p>

<p>
  <a href="https://github.com/SeiShonagon520/balatro-coop-android/releases/latest"><img src="https://img.shields.io/github/v/release/SeiShonagon520/balatro-coop-android?label=Release&color=8957e5&style=flat-square" alt="Latest Release"></a>
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Windows-0ea5e9?style=flat-square" alt="Platform">
  <img src="https://img.shields.io/badge/Protocol-BCOOP__3-10b981?style=flat-square" alt="Protocol">
  <a href="https://github.com/SeiShonagon520/balatro-coop-android/stargazers"><img src="https://img.shields.io/github/stars/SeiShonagon520/balatro-coop-android?style=flat-square&color=f59e0b" alt="GitHub Stars"></a>
  <a href="Mods/BalatroCoop/LICENSE"><img src="https://img.shields.io/badge/License-MIT-64748b?style=flat-square" alt="License"></a>
</p>

<p>
  <b>简体中文</b> · <a href="README_EN.md">English</a>
</p>

<p>
  <a href="#核心特性">核心特性</a> ·
  <a href="#游戏内模组管理">模组管理</a> ·
  <a href="#快速下载">快速下载</a> ·
  <a href="#新手安装教程">安装教程</a> ·
  <a href="#怎么和朋友联机">联机玩法</a> ·
  <a href="#一键脚本速查">一键脚本</a> ·
  <a href="#常见问题">常见问题</a>
</p>

<img src="docs/images/01-main-menu.png" alt="小丑牌安卓游戏主菜单，包含双人联机入口" width="860">

</div>

---

## 核心特性

- **免 Root 一体整合包**：APK 内置 Lovely + Steamodded + BalatroCoop，无需第三方文件管理器，安装后点开即玩。
- **安卓 × Windows 跨端联机**：支持手机与手机、手机与电脑联机；同一 Wi-Fi / 手机热点即可直连，也支持独立房间服异地联机。
- **专为手机打造的触屏适配**：内置 IPv4 / 端口触屏数字键盘、一键粘贴地址，以及拖拽卡牌至右侧出售框卖出。
- **双人合作与共享商店**：两人合力达成盲注目标，共享商店库存，资金、牌组与小丑牌区各自独立。
- **断线重连 & 共同存档续玩**：支持短暂掉线自动接回、退房后从双方共同检查点续档，也支持直接导入单人存档开启联机。
- **全中文界面 & 小白一键脚本**：全量中文本地化界面，仓库附带手机 ADB 装机、PC 自动备份安装、一键开服脚本。

## 游戏内模组管理

安卓主菜单点 **「模组 → 发现与管理」**，就能浏览 Thunderstore。游戏语言设为中文时，目录会显示已有的中文简介，并支持直接输入中文关键词。也可以用原模组名或作者搜索。选定版本后点「安装此版本」，安卓下载时会显示进度和已下载体积。压缩包上限为 96 MiB，安装完成后重启游戏。顶部「字号」可切换标准、大和特大。

<table>
<tr>
<td width="50%" align="center"><a href="docs/images/07-mod-menu.png"><img src="docs/images/07-mod-menu.png" alt="Steamodded 原生模组列表和发现与管理入口"></a><br><b>从原生模组列表进入</b><br>已装模组可在这里直接启用或禁用</td>
<td width="50%" align="center"><a href="docs/images/08-mod-discovery.png"><img src="docs/images/08-mod-discovery.png" alt="安卓版 Thunderstore 搜索和模组目录"></a><br><b>发现与管理</b><br>搜索、下载、删除和恢复</td>
</tr>
</table>

- **安装与恢复**：兼容带 Steamodded JSON 清单（含子目录入口如 `src/main.lua`、同目录多清单与空格/点号 ID）、旧版 `--- STEAMODDED HEADER` 以及纯 Lovely 补丁（`lovely.toml` / `lovely/*.toml`）的扩展包；支持通配符、`>>`/`<<`、`|` 或依赖与 `provided_mods` 约束解析。详情会在安装前显示缺失的依赖、所需版本或下载大小限制。删除后可以恢复为禁用，原生列表和下载管理页共用启用状态。
- **兼容标记**：Cartomancer 4.17.9 已在安卓模拟器验证下载、加载和管理。安卓已验证的版本会优先展示。第三方 Mod 的牌面和设置文字由各自的语言文件提供，双人兼容性也需逐个验证。

## 快速下载

| 使用场景 | 推荐文件 | 下载地址 |
| --- | --- | --- |
| **安卓安装或覆盖更新**（免 Root） | `BalatroCoop-0.4.7-Android.apk` | [GitHub](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.4.7/BalatroCoop-0.4.7-Android.apk) |
| **更新旧版 / Windows PC 跨端联机** | `BalatroCoop-0.4.7-Mod.zip` | [GitHub](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.4.7/BalatroCoop-0.4.7-Mod.zip) |

> [!IMPORTANT]
> - **覆盖更新**：0.4.7 沿用正式发行版签名，可覆盖安装同签名的旧版。安卓安装器版本为 0.4.7。签名不同的旧包请先保留旧安装并备份存档。
> - **系统版本**：安卓应用信息与游戏主菜单均显示 `0.4.7`，主菜单右上角标注安卓移植署名「诺子小姐」，点击版本号角标可直接跳转至本项目的 GitHub 仓库页面。
> - **系统页大小兼容**：整合 APK 已在 **4 KB 页大小**安卓环境验证；底包原生库在 **16 KB 页大小**测试环境启动失败。

**版本基线**：`Balatro 1.0.1o-FULL` · `BalatroCoop 0.4.7` · `Steamodded 26.829.0` · `Lovely 0.10.0`（安卓）· 联机协议 **`BCOOP_3`**（双方与房间服需保持一致）。

[查看 v0.4.7 更新说明](https://github.com/SeiShonagon520/balatro-coop-android/releases/tag/v0.4.7)，了解扩展 Mod 安装兼容性全面扩展、联机重连稳定性修复及服务端加固内容。

旧版 0.3.0 仍可从 [GitHub 历史发行页](https://github.com/SeiShonagon520/balatro-coop-android/releases/tag/v0.3.0) 或 [夸克旧版镜像](https://pan.quark.cn/s/6b6262d9fd8d) 下载。

## 新手安装教程

### 安卓手机（免 Root）

#### 方法 A：直接在手机上安装（最简单，无需电脑）

1. 从上方 GitHub 链接下载 `BalatroCoop-0.4.7-Android.apk` 并安装。
2. **首次打开游戏**：程序会自动解压内置 Mod 并自动关闭一次（约 1~2 秒，属正常现象）。
3. **再次打开游戏**：主菜单即可看到「**双人联机**」和「**模组**」按钮。

#### 方法 B：电脑 USB 一键安装

1. 手机开启「开发者选项 → USB 调试」并连接电脑。
2. 将下载好的 APK 拖放到 [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) 图标上，脚本会自动完成安装并触发首次 Mod 释放。

### Windows PC 端（手机与电脑跨端联机用）

- **一键脚本安装（推荐）**：
  1. 先完全关闭《Balatro》，确认 PC 端已安装 Lovely 注入器和 Steamodded。
  2. 把 `BalatroCoop-0.4.7-Mod.zip` 拖放到 [`scripts/一键安装PC端Mod.bat`](scripts/一键安装PC端Mod.bat) 上。
  3. 脚本会自动将旧版 Mod 和 1 号存档槽备份至 `%APPDATA%\Balatro\BalatroCoop_Backup_时间戳\`，然后写入新版。
- **手动安装**：将压缩包内的 `BalatroCoop` 文件夹解压覆盖至 `%APPDATA%\Balatro\Mods\BalatroCoop`。

## 怎么和朋友联机

### 方式 1：同一 Wi-Fi / 手机热点直连（最简单，推荐）

1. 两台设备连到同一个 Wi-Fi，或由一台手机开热点给另一台连接。
2. **房主（P1）**在主菜单点击「**双人联机 → 创建房间**」，把屏幕显示的 `IP:端口` 发给队友。
3. **队友（P2）**点击「**双人联机 → 加入房间**」，用触屏小键盘输入地址（或直接粘贴）后连接。
4. 双方选好牌组并点击「准备」，P1 点击「**共同开始**」。两人合力达成盲注目标，商店共享、资金独立；点击已购卡牌后，在界面右侧中部的大按钮上选择「使用」或「出售」。塔罗牌和星球牌拖进出售区也会先确认。

### 方式 2：异地联机 / 独立房间服（可选）

两人不在同一局域网时，可在有公网 IP 或内网穿透的电脑 / 云服务器上启动独立房间服：

- **Windows 一键开服**：双击 [`scripts/一键启动房间服.bat`](scripts/一键启动房间服.bat)，直接回车使用默认端口 `47291`（需 Python 3.10+）。窗口会列出本机 IP，首次弹出防火墙提示请点「允许」。
- **Linux / macOS 一键开服**：运行 `bash scripts/start_server.sh`，并在防火墙 / 安全组放行 TCP `47291` 端口。
- 升级现有独立房间服时，使用最新 [房间服脚本](scripts/balatro_coop_server.py)，以应用断线鉴权顶替、超时清理及商店数据校验修复。
- 开服后，**P1 和 P2 双方都选「加入房间」**，填入同一服务器 `IP:47291` 即可配对。

### 装了额外 Mod 怎么联机

- **无额外 Mod**：0.4.7 保留 `BCOOP_3`，可继续使用 0.3.0 独立房间服。
- **启用额外 Mod**：双方使用 0.4.7，启用相同的 Mod 与框架版本，并通过局域网房间或最新版独立房间服联机。准备前核对双方配置，第三方玩法兼容仍需实测。
- **存档**：不同模组配置使用各自的联机检查点。续玩前启用原对局的那套 Mod。

### 界面预览

<table>
<tr>
<td width="50%" align="center"><img src="docs/images/04-keypad.png" alt="安卓触屏 IPv4 和端口数字键盘"><br><b>触屏数字键盘</b> · 手机直接输入或粘贴地址</td>
<td width="50%" align="center"><img src="docs/images/06-shared-shop.png" alt="双人共享商店和独立卡牌区"><br><b>双人共享商店</b> · 共享库存、资金与牌区独立</td>
</tr>
</table>

<details>
<summary><b>查看更多界面截图（联机大厅 / 房间准备 / 环境检测）</b></summary>
<br>
<table>
<tr>
<td width="33%" align="center"><img src="docs/images/03-lobby.png" alt="双人合作联机大厅"><br>联机大厅</td>
<td width="33%" align="center"><img src="docs/images/05-room-connected.png" alt="房间连接与牌组选择"><br>房间准备与自定义种子</td>
<td width="33%" align="center"><img src="docs/images/02-env-check.png" alt="内置环境检测面板"><br>内置环境检测</td>
</tr>
</table>
</details>

## 一键脚本速查

| 脚本文件 | 适用系统 | 功能说明 |
| --- | --- | --- |
| [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) | Windows | USB 安装 APK 并触发首次 Mod 解压。双击时自动选最新版本，也可拖放指定 APK。 |
| [`scripts/一键安装PC端Mod.bat`](scripts/一键安装PC端Mod.bat) | Windows | 备份旧 Mod 和 1 号存档槽并安装 Mod。双击时自动选最新版本，也可拖放指定 ZIP。 |
| [`scripts/一键启动房间服.bat`](scripts/一键启动房间服.bat) | Windows | 自动检测 Python 3.10+、显示本机局域网 IP 并启动独立房间服 |
| [`scripts/start_server.sh`](scripts/start_server.sh) | Linux / macOS | 云服务器 / Linux / macOS 一键启动独立房间服 |

## 导出对局战报

[在线打开完整战报示例](https://seishonagon520.github.io/balatro-coop-android/report-example.html)

[![双人战报测试示例，展示 P1/P2 的资金、小丑牌阵容与数据图表](docs/images/10-report-example.png)](https://seishonagon520.github.io/balatro-coop-android/report-example.html)


对局中从暂停菜单打开「战绩榜」，或从结算页、联机历史打开战绩，点击「导出 HTML 战报」。网页可直接跳到 P1 或 P2，查看双方的记录余额、小丑牌阵容和版本效果。雷达图下附原始数据表，逐轮资金表显示记录过的余额。HTML 可离线打开，旧档缺失的数据会标明。

- 安卓 10 及以上默认保存到「下载 → BalatroCoop」。较早的安卓版本可从系统文件应用访问游戏的战报目录。
- Windows 保存到游戏存档目录下的 `reports` 文件夹，并用系统关联的浏览器打开。

## 重连、存档与检查点恢复

| 场景 | 操作方式 |
| --- | --- |
| **短暂掉线** | 游戏与房间仍在运行时，客户端会自动尝试接回原对局。 |
| **退房或重启后继续** | 双方回到大厅，P1 点「读取双方联机存档」，准备后点「共同继续」回到双端共同检查点。旧版联机档需两台设备保留同一局的 `save.jkr` 和 `balatro_coop_save.lua`。 |
| **从单人档开联机** | P1 点「用单人存档开联机」，双方各得一份进度副本（支持同版普通档的选盲注、商店、手牌选择阶段），原单人档不受影响。 |
| **私服卡死 / 异常回退** | 在「联机房间」选「从共同检查点恢复」。确认前可查看记录的底注与阶段。服务器在双端确认写盘后记录检查点，牌组、道具与金钱均保留在各自设备。 |

## 常见问题

<details>
<summary><b>1. 第一次打开游戏闪退/自动关闭了怎么办？</b></summary>
<br>
这是正常现象。首次启动会在后台自动释放内置的 Steamodded 和联机 Mod，释放完成后会自动关闭一次，重新点击桌面图标打开即可正常进入游戏。
</details>

<details>
<summary><b>2. 安装 APK 提示「签名不一致 / 无法覆盖安装」？</b></summary>
<br>
说明手机里装过不同签名的旧版整合包。请先备份存档，卸载旧版后再重新安装本 APK；如果能访问原游戏 <code>Mods</code> 目录，也可以直接用 Mod 更新包覆盖 <code>Mods/BalatroCoop</code>。
</details>

<details>
<summary><b>3. 队友输入地址后一直连不上房主？</b></summary>
<br>
请依次排查：
1. 双方是否在同一个 Wi-Fi 或同一台手机的热点下（部分校园网 / 公共 Wi-Fi 会开启「AP 隔离」拦截局域网互通，建议改用手机热点）；
2. 双方版本是否完全一致（均为 <code>v0.4.7</code> / 协议 <code>BCOOP_3</code>）；
3. 若使用电脑或云服务器开服，确认防火墙 / 安全组已放行 TCP <code>47291</code> 端口。
</details>

<details>
<summary><b>4. 进阶：系统架构图、自行构建 APK 与手动部署房间服</b></summary>
<br>

### 系统架构

<p align="center">
  <img src="docs/images/architecture-zh.svg" alt="Balatro Co-op 联机架构图" width="820">
</p>

### 自行构建 APK

发布前按 [MuMu 验收流程](docs/releasing.md) 测试将要发布的 APK。

准备你合法购买的 `Balatro.exe`、[Lovely Mobile Maker 底包](https://github.com/WilsontheWolf/lovely-mobile-maker)、[Steamodded](https://github.com/Steamodded/smods) 、Python 3、Android SDK Build-Tools 和 Android NDK。在 Windows PowerShell 中执行：

```powershell
.\scripts\build_android_apk.ps1 -BaseApk ".\base.apk" -BalatroDir "D:\Balatro" -SmodsDir "D:\smods" -OutApk ".\BalatroCoop.apk"
```

### 手动部署独立房间服

```bash
python3 scripts/balatro_coop_server.py --port 47291 --checkpoint-file /your/persistent/path/checkpoints.sqlite3
```

需要 Python 3.10 或以上。重启时沿用同一数据库文件，玩家使用你的服务器地址和端口加入。协议集成测试见 [`tests/test_dedicated.py`](tests/test_dedicated.py)。

</details>

## 致谢与协议

原版双人合作 Mod 由 **MAVU** 开发。**诺子小姐** 维护本仓库的安卓移植、触屏适配、中文本地化及独立房间服。游戏《Balatro》的著作权归原权利方所有。

[Mod 许可证 (MIT)](Mods/BalatroCoop/LICENSE) · [第三方声明](Mods/BalatroCoop/THIRD_PARTY_NOTICES.md) · [更新日志](https://github.com/SeiShonagon520/balatro-coop-android/releases) · [提交 Issue / 反馈问题](https://github.com/SeiShonagon520/balatro-coop-android/issues)

---

<div align="center">
  如果这个项目帮到你和朋友愉快开黑，欢迎点一个 <b>Star</b> 支持一下！
</div>

[主菜单中的移植署名（v0.4.0 截图）](docs/images/09-release-watermark.png)
