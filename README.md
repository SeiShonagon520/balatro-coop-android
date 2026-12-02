<div align="center">

# Balatro Co-op · 小丑牌安卓双人联机

**手机和电脑一起打盲注，共享商店，断线后还能从共同存档继续。**

[![夸克网盘高速下载](https://img.shields.io/badge/夸克网盘-高速下载-FF6A00?style=for-the-badge)](https://pan.quark.cn/s/6b6262d9fd8d)
[![下载 Android APK](https://img.shields.io/badge/GitHub-Android_APK-238636?style=for-the-badge&logo=android&logoColor=white)](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Android.apk)
[![下载 Mod](https://img.shields.io/badge/GitHub-Mod_更新包-1f6feb?style=for-the-badge)](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Mod.zip)
[![版本 v0.3.0](https://img.shields.io/badge/版本-v0.3.0-8957e5?style=for-the-badge)](https://github.com/SeiShonagon520/balatro-coop-android/releases/tag/v0.3.0)

简体中文 · [English](README_EN.md)

<img src="docs/images/01-main-menu.png" alt="小丑牌安卓游戏主菜单，包含双人联机入口" width="860">

</div>

## 下载方式

- **国内高速下载（推荐 · 夸克网盘）**：[点击获取「小丑牌安卓联机版」](https://pan.quark.cn/s/6b6262d9fd8d)
  - 手机端也可复制口令 `/~292c3chkCA~:/` 后打开「夸克网盘 APP」直接转存下载。
- **GitHub Releases 下载**：[Android 整合 APK](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Android.apk) · [Mod 更新包 (ZIP)](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Mod.zip)

| 你想做什么 | 使用哪个文件 |
| --- | --- |
| 在安卓手机上全新安装 | **Android APK**（免 Root，内置 Steamodded + 联机 Mod）。 |
| 更新旧版，或让 PC 加入联机 | **Mod 更新包 (ZIP)**。先备份存档、退出游戏，再替换 `Mods/BalatroCoop`。PC 需先装好 Steamodded 和 Lovely。 |

> [!IMPORTANT]
> **保留旧版和存档。** 此发行版使用新签名，签名不同的旧整合包无法直接覆盖。能访问原游戏 `Mods` 文件夹时，优先使用 Mod 更新包；需要全新安装时，请先备份原存档。
>
> 整合 APK 已在 **4 KB 页大小**的安卓环境验证。底包原生库在 **16 KB 页大小**测试环境启动失败。

**版本配置**：Balatro `1.0.1o-FULL` · BalatroCoop `0.3.0` · Steamodded `26.829.0` · Lovely `0.10.0`（安卓）。联机双方和独立房间服均需使用 **`BCOOP_3`**。

## 新手安装教程

### 1. 安卓手机安装（免 Root）

- **方法 A（最简单，不需要电脑）**：
  1. 从上方夸克网盘或 GitHub 下载 `BalatroCoop-0.3.0-Android.apk` 到手机并点击安装。
  2. **第一次打开游戏**：程序会自动释放内置 Mod 并自动关闭一次（约 1~2 秒，属正常现象）。
  3. **第二次打开游戏**：即可在主菜单看到「**双人联机**」和「**模组**」按钮。
- **方法 B（电脑数据线一键安装）**：
  1. 手机开启「开发者选项 → USB 调试」并连上电脑。
  2. 把下载好的 APK 拖到 [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) 图标上（或放同一文件夹双击运行），脚本会自动安装并完成首次 Mod 释放。

### 2. Windows PC 端安装 / 更新（手机与电脑跨端联机用）

- **一键安装（推荐）**：
  1. 先关闭《Balatro》，确认 PC 版已安装 Lovely 和 Steamodded。
  2. 下载本仓库，或把 `BalatroCoop-0.3.0-Mod.zip` 拖到 [`scripts/一键安装PC端Mod.bat`](scripts/一键安装PC端Mod.bat) 上双击运行。
  3. 脚本会自动备份旧版 `BalatroCoop` 与 1 号存档槽到 `%APPDATA%\Balatro\BalatroCoop_Backup_时间戳\`，然后自动写入新版 Mod。
- **手动安装**：将压缩包内的 `BalatroCoop` 文件夹解压覆盖到 `%APPDATA%\Balatro\Mods\BalatroCoop`。

## 怎么和朋友联机

### 方式 1：同一 Wi-Fi / 手机热点直连（最简单，推荐）

1. 两台设备连到同一个 Wi-Fi，或由一台手机开热点给另一台连。
2. **房主（P1）**在主菜单点「**双人联机 → 创建房间**」，把屏幕显示的 `IP:端口` 发给队友。
3. **队友（P2）**点「**双人联机 → 加入房间**」，用触屏小键盘输入地址（或直接粘贴）后连接。
4. 双方选好牌组并点「准备」，P1 点「**共同开始**」。两人合力打盲注，商店库存共享、资金独立；拖动可出售卡牌到右侧出售框松手即可卖出。

### 方式 2：异地联机 / 独立房间服（可选）

如果两人不在同一局域网，可在有公网 IP 或内网穿透的电脑 / 云服务器上运行独立房间服：

- **Windows 一键开服**：双击 [`scripts/一键启动房间服.bat`](scripts/一键启动房间服.bat)，直接回车使用默认端口 `47291`（需要 Python 3.10+）。窗口会显示本机 IP，首次弹出防火墙提示请点「允许」。
- **Linux / macOS 一键开服**：在终端运行 `bash scripts/start_server.sh`（默认监听 `47291`，安全组/防火墙放行 TCP `47291` 即可）。
- 开服后，**P1 和 P2 双方都选「加入房间」**，填入同一服务器 `IP:47291` 即可配对。

<table>
<tr>
<td width="50%" align="center"><img src="docs/images/04-keypad.png" alt="安卓触屏 IPv4 和端口数字键盘"><br>触屏数字键盘</td>
<td width="50%" align="center"><img src="docs/images/06-shared-shop.png" alt="双人共享商店和独立卡牌区"><br>双人共享商店</td>
</tr>
</table>

## 一键脚本速查

| 脚本文件 | 适用系统 | 作用 |
| --- | --- | --- |
| [`scripts/一键安装到手机_ADB.bat`](scripts/一键安装到手机_ADB.bat) | Windows | 电脑 USB 一键把 APK 安装到手机，并自动触发首次 Mod 解压（支持拖放 APK） |
| [`scripts/一键安装PC端Mod.bat`](scripts/一键安装PC端Mod.bat) | Windows | 自动备份旧 Mod 和 1 号存档槽，一键安装/更新 PC 端 `BalatroCoop`（支持拖放 ZIP） |
| [`scripts/一键启动房间服.bat`](scripts/一键启动房间服.bat) | Windows | 检测 Python 环境、显示本机 IP 并一键启动独立房间服 |
| [`scripts/start_server.sh`](scripts/start_server.sh) | Linux / macOS | 云服务器 / Linux / macOS 一键启动独立房间服 |

## 重连和续档

- **短暂掉线**：如果游戏和房间仍在运行，客户端会尝试接回原对局。
- **退房或重启后**：双方回到大厅，P1 点「读取双方联机存档」。双方准备后点「共同继续」，回到两台设备都有的最近检查点。旧版联机档需要两台设备各自保留同一局的 `save.jkr` 和 `balatro_coop_save.lua`。
- **从单人档开联机**：P1 点「用单人存档开联机」，双方各用一份进度副本。支持同版普通档的选盲注、商店和手牌选择阶段，原单人档保留。
- **私服恢复**：如果队友还在原局或对局卡住，可在「联机房间」选择「从共同检查点恢复」。检查点之后的进度会回退。服务器只在两台设备都确认写盘后记录检查点，牌组、道具和金钱留在各自设备。

## 常见问题（小白必看）

- **第一次打开游戏闪退了怎么办？**
  正常现象。首次启动是在后台解压内置的 Steamodded 与联机 Mod，解压完会自动退出，重新点开图标即可正常进游戏。
- **安装 APK 提示「签名不一致 / 无法安装」？**
  手机里之前装过其他签名的旧版整合包。请先备份存档，卸载旧版后再重新安装本 APK。
- **输入地址后连不上房主？**
  1) 确认双方都在同一个 Wi-Fi 或同一手机热点下；2) 确认双方版本一致（均为 `v0.3.0` / `BCOOP_3`）；3) 若使用电脑开服，检查 Windows 防火墙或云服务器安全组是否放行了 TCP `47291` 端口。

<details>
<summary><b>进阶：自行构建 APK 或手动部署房间服</b></summary>

### 自行构建

准备你合法购买的 `Balatro.exe`、[Lovely Mobile Maker 底包](https://github.com/WilsontheWolf/lovely-mobile-maker)、[Steamodded](https://github.com/Steamodded/smods) 和 Android SDK Build-Tools。在 Windows PowerShell 中执行：

```powershell
.\scripts\build_android_apk.ps1 -BaseApk ".\base.apk" -BalatroDir "D:\Balatro" -SmodsDir "D:\smods" -OutApk ".\BalatroCoop.apk"
```

### 手动部署独立房间服

```bash
python3 scripts/balatro_coop_server.py --port 47291 --checkpoint-file /your/persistent/path/checkpoints.sqlite3
```

需要 Python 3.10 或以上。重启时沿用同一数据库文件；玩家使用你的服务器地址和端口加入。在同一局域网内也可直接建房。

[架构图](docs/images/architecture-zh.svg) · [运行与协议测试](tests/test_dedicated.py)

</details>

## 致谢

原版双人合作 Mod 由 **MAVU** 开发。本仓库维护安卓移植、触屏适配及房间服。游戏《Balatro》的权利归原权利方所有。

[Mod 许可证](Mods/BalatroCoop/LICENSE) · [第三方声明](Mods/BalatroCoop/THIRD_PARTY_NOTICES.md) · [更新日志](Mods/BalatroCoop/CHANGELOG.md) · [反馈问题](https://github.com/SeiShonagon520/balatro-coop-android/issues)
