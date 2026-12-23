# 🥕 萝卜便签 · RadishNotes

在 Mac 桌面上摆几张纸条，写下今天想做的事。每张都能单独移动、缩放、重叠或置顶。关掉再打开，它们还在你摆好的位置。

**[下载 Mac 应用 · v0.5.8](https://github.com/eugenelo233-commits/RadishNotes/releases/download/v0.5.8/RadishNotes-v0.5.8-macOS-arm64.zip)**　·　[最新发布页](https://github.com/eugenelo233-commits/RadishNotes/releases/latest)　·　[安装帮助](docs/INSTALL.md)　·　[版本记录](CHANGELOG.md)

适用于 **Apple 芯片 Mac、macOS 14 及以上**。解压后把「萝卜便签.app」拖到「应用程序」，打开后在菜单栏找萝卜。升级前先退出旧版。当前采用本机签名，尚未经过 Apple 公证。

<p align="center">
  <img src="docs/images/category-paper.png" alt="纤维纸上的工作清单" width="43%">
  &nbsp;&nbsp;
  <img src="docs/images/category-zodiac.png" alt="生肖便签上的学习清单" width="43%">
</p>

## 同一份清单，两种桌面

**纸质拟真**　选一张纤维纸、再生纸或棉麻纸，试试中英文手写字体。纸会随时间慢慢变旧。需要提醒时，给这件事设个截止时间。拖住上沿就能移动，正文可以直接选字。完成后，点勾留在原处，或拉起左下纸角撕下归档。

**十二生肖碰碰车**　十二种动物各有自己的表情。鼠标靠近时它们会笑，临近截止时会着急。开启碰撞后，轻轻一甩就能滑开。还可以挑一只布偶猫、大橘或银渐层，让它在便签之间串门。切换风格时沿用同一份任务。

## 今天只看眼前这件事

右键便签，点「专注这件事」，直接选 **25 分钟 × 1 至 4 轮**，或自定义时长与轮数。进度就写在便签下方，旁边的纸会稍暗。暂停或结束时恢复原色，计时到点后由你决定是否完成任务。

![专注与暂停时的同一组示例便签，来自 0.5.7](docs/images/focus-rounds.png)

## 一张纸就能开始

| 想做什么 | 怎么操作 |
| --- | --- |
| 随手记一件事 | 点菜单栏萝卜，或用默认全局快捷键 **Control + Option + Command + N**。 |
| 写购物清单 | 输入标题后按 **Shift + 回车**。默认从圆点开始，设置里可改成编号或待办。回车继续，空项再回车结束。 |
| 区分工作和生活 | 右键选「分类」。工作、学习、生活三选一，也可留空。标签独立于纸色。 |
| 找回某张便签 | 点击菜单首行「查看桌面便签」，按分类筛选或搜索正文。点标题前往，点右边标签改分类。 |
| 在外接屏工作 | 选「集中到指定屏幕」。普通便签前移约 5 秒后回到桌面层。可撤销，单张置顶仍有效。 |
| 控制今天接下的事 | 可选开启「今日有数」，默认每天 9 张。未完成的旧任务继续占用份额。 |
| 暂时放一放 | 收起到归档，稍后可放回。普通完成、放弃和收起分别记录。 |

<p align="center"><img src="docs/images/category-index.png" width="420" alt="在桌面索引里搜索、筛选并修改分类"></p>

## 本地数据和权限

正文、布局、归档和专注记录保存在这台 Mac 上。可从菜单栏「打开数据文件夹」找到它们。升级时保留原数据目录，建议退出旧版后先备份。分享下载链接即可，个人数据不随安装包分发。

通知权限用于截止和专注提醒。可选的学习名单根据前台应用判断是否离开学习环境。开启 Edge 站点判断时，需要允许自动化，以便从当前标签页网址提取域名。它无法判断同一网站上的视频是否属于课程。

## 从源码构建

使用 Apple Silicon Mac、Xcode Command Line Tools 和 Python 3。仓库通过清单下载并校验五款字体。若已下载 Release 中的 `source-with-fonts.zip`，可以跳过获取字体的第一步，离线构建。

```sh
python3 scripts/fetch-fonts.py
zsh build.sh
zsh test.sh
zsh test-editor.sh
open "萝卜便签.app"
```

在独立目录构建，避免覆盖正在使用的版本。界面为 Swift、AppKit 与 SwiftUI，编辑器使用原生 NSTextView。详见[验收范围](TEST_REPORT.md)。

## 授权

本项目暂未设置开源许可。源码的复制、修改与再分发权利由权利人保留。随包字体遵循各自的 SIL Open Font License 1.1，见[第三方说明](THIRD_PARTY_NOTICES.md)。
