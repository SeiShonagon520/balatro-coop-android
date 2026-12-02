<div align="center">

# Balatro Co-op · 小丑牌安卓双人联机

**手机和电脑一起打盲注，共享商店，断线后还能从共同存档继续。**

[![下载 Android APK](https://img.shields.io/badge/下载-Android_APK-238636?style=for-the-badge&logo=android&logoColor=white)](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Android.apk)
[![下载 Mod](https://img.shields.io/badge/下载-Mod_更新包-1f6feb?style=for-the-badge)](https://github.com/SeiShonagon520/balatro-coop-android/releases/download/v0.3.0/BalatroCoop-0.3.0-Mod.zip)
[![版本 v0.3.0](https://img.shields.io/badge/版本-v0.3.0-8957e5?style=for-the-badge)](https://github.com/SeiShonagon520/balatro-coop-android/releases/tag/v0.3.0)

简体中文 · [English](README_EN.md)

<img src="docs/images/01-main-menu.png" alt="小丑牌安卓游戏主菜单，包含双人联机入口" width="860">

</div>

## 下载和安装

| 你想做什么 | 使用哪个文件 |
| --- | --- |
| 在安卓手机上全新安装 | **Android APK**。免 Root。首次启动会释放 Mod，自动退出后再打开一次。 |
| 更新旧版，或让 PC 加入联机 | **Mod 更新包**。先备份存档，退出游戏，再替换游戏 `Mods/BalatroCoop` 文件夹。PC 需安装 Steamodded 和 Lovely。 |

> [!IMPORTANT]
> **保留旧版和存档。** 此发行版使用新签名，签名不同的旧整合包无法直接覆盖。能访问原游戏 `Mods` 文件夹时，优先使用 Mod 更新包；需要全新安装时，先备份原存档。
>
> 整合 APK 已在 **4 KB 页大小**的安卓模拟器验证。底包原生库在 **16 KB** 测试环境启动失败。

**版本配置**：Balatro `1.0.1o-FULL` · BalatroCoop `0.3.0` · Steamodded `26.829.0` · Lovely `0.10.0`（安卓）。联机双方和独立房间服均需使用 **`BCOOP_3`**。

## 双人合作怎么玩

1. 同一 Wi-Fi 或手机热点下，P1 在主菜单选「双人联机 → 创建房间」，把显示的地址发给 P2。
2. P2 用触屏小键盘输入地址，或粘贴地址后点「加入房间」。使用自己部署的房间服时，双方都加入该服务器地址。
3. 双方选好牌组并准备，P1 点「共同开始」。两人合力达成盲注目标，商店库存共享、资金独立。拖动自己的可出售卡牌，松手放进右侧出售框即可出售。

<table>
<tr>
<td width="50%" align="center"><img src="docs/images/04-keypad.png" alt="安卓触屏 IPv4 和端口数字键盘"><br>触屏数字键盘</td>
<td width="50%" align="center"><img src="docs/images/06-shared-shop.png" alt="双人共享商店和独立卡牌区"><br>双人共享商店</td>
</tr>
</table>

## 重连和续档

- **短暂掉线**：如果游戏和房间仍在运行，客户端会尝试接回原对局。
- **退房或重启后**：双方回到大厅，P1 点「读取双方联机存档」。双方准备后点「共同继续」，回到两台设备都有的最近检查点。旧版联机档需要两台设备各自保留同一局的 `save.jkr` 和 `balatro_coop_save.lua`。
- **从单人档开联机**：P1 点「用单人存档开联机」，双方各用一份进度副本。支持同版普通档的选盲注、商店和手牌选择阶段，原单人档保留。
- **私服恢复**：如果队友还在原局或对局卡住，可在「联机房间」选择「从共同检查点恢复」。检查点之后的进度会回退。服务器只在两台设备都确认写盘后记录检查点，牌组、道具和金钱留在各自设备。

<details>
<summary><b>自行构建 APK 或部署房间服</b></summary>

### 自行构建

准备你合法购买的 `Balatro.exe`、[Lovely Mobile Maker 底包](https://github.com/WilsontheWolf/lovely-mobile-maker)、[Steamodded](https://github.com/Steamodded/smods) 和 Android SDK Build-Tools。在 Windows PowerShell 中执行：

```powershell
.\scripts\build_android_apk.ps1 -BaseApk ".\base.apk" -BalatroDir "D:\Balatro" -SmodsDir "D:\smods" -OutApk ".\BalatroCoop.apk"
```

### 部署独立房间服

```bash
python3 scripts/balatro_coop_server.py --port 47291 --checkpoint-file /your/persistent/path/checkpoints.sqlite3
```

需要 Python 3.10 或以上。重启时沿用同一数据库文件；玩家使用你的服务器地址和端口加入。在同一局域网内也可直接建房。

[架构图](docs/images/architecture-zh.svg) · [运行与协议测试](tests/test_dedicated.py)

</details>

## 致谢

原版双人合作 Mod 由 **MAVU** 开发。本仓库维护安卓移植、触屏适配及房间服。游戏《Balatro》的权利归原权利方所有。

[Mod 许可证](Mods/BalatroCoop/LICENSE) · [第三方声明](Mods/BalatroCoop/THIRD_PARTY_NOTICES.md) · [更新日志](Mods/BalatroCoop/CHANGELOG.md) · [反馈问题](https://github.com/SeiShonagon520/balatro-coop-android/issues)
