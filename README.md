<p align="center">
  <img src="docs/assets/icon.png" width="104" alt="一位读者与小机器人坐在叶子上">
</p>

<h1 align="center">伴读 · PaperAlong</h1>

<p align="center">
  <strong><a href="https://github.com/Zian-0427/PaperAlong/releases/download/v1.1/PaperAlong-1.1.dmg">下载 macOS 版 · 1.1</a></strong>　·　
  <a href="docs/assets/PaperAlong-1.0.mp4?raw=true">▶ 完整宣传片 · 1 分 10 秒</a>　·　
  <a href="docs/first-paper.md">使用指南</a>　·　
  <a href="README.en.md">English</a>
</p>

每天都有读不完的新论文，我也常让 AI 帮忙做个总结。碰到感兴趣的，通常会写一段 prompt，让它从头到尾给我讲一遍。

这确实省时间。只是看完总结，往往说不上来自己漏了什么。真把 PDF 翻开，想问的东西反而不少。

<strong>隔着 AI 这层信息滤镜去读，太多细节会在我看到之前就被筛掉：</strong>

> 比如，AI 可能会说「方法 A 比方法 B 更快」，却略过了表格脚注里的几个字——**不计预处理时间**。
>
> 没看到这行小字，哪会想到去问「算上预处理，A 还更快吗？」

这就是常说的 *unknown unknowns*。<strong>有些问题，得先读到那儿，才问得出来。</strong>

有的论文，知道个大概也就够了。<strong>但遇到一篇真正值得细读的论文，我喜欢回到原文，逐段跟着作者的思路走。</strong>

带着自己的问题去原文里找答案，再把几篇论文的思路串起来，对一个方向的理解往往会透彻得多。

所以我做了**伴读**。左边是 PDF，右边是 AI 逐段写的中文讲解。平时可以顺着讲解往下读。哪一段想多看两眼，点一下讲解上的页码，就能翻回原文。

<h3 align="center">Read papers with AI, not through AI.</h3>

<p align="center">
  <a href="docs/assets/PaperAlong-1.0.mp4?raw=true"><img src="docs/assets/reading.gif" width="100%" alt="观看完整宣传片 · 从拖入论文到对照原文阅读"></a>
</p>

<p align="center">
  <a href="docs/assets/PaperAlong-1.0.mp4?raw=true">▶ 观看完整宣传片</a> ·
  <a href="docs/assets/paragraphs.png">查看段落对应大图</a>
</p>

<sub>用《<a href="https://arxiv.org/abs/1706.03762">Attention Is All You Need</a>》实测。片中的伴读内容由模型生成，等待时间已缩短，彩色连线用于展示段落对应关系。</sub>

## 核心功能

1. **一键伴读**　先生成全局导读，梳理问题、方法和证据。你可以先读起来，后续讲解会陆续出现。
2. **逐段伴读**　中文讲解按原文顺序逐段展开。点讲解的页码跳回原文，选中原文也能找到对应的讲解。
3. **图表与公式**　按论文顺序看图、表、编号公式和算法。整段伪代码放在一起讲，方便对照每一步。
4. **追问这段**　选中一段，按 `⌘J` 直接问。伴读会带上相关上下文，对话也会跟着这篇论文保存。拖动左侧刻度，就能回到之前的某一问。
5. **论文库**　支持 PDF、Word 和 arXiv 链接。让 AI 按主题整理论文，先预览分类和文件去向，确认后再移动。

## 安装

[下载 PaperAlong 1.1](https://github.com/Zian-0427/PaperAlong/releases/download/v1.1/PaperAlong-1.1.dmg)，打开 DMG，把「伴读」拖进「应用程序」。支持 macOS 14 及以上的 Apple 芯片和 Intel Mac，已内置 Python 和 PDF 组件，无需编译。

**从 1.0 升级**　退出伴读，用新版替换「应用程序」里的旧版。原有论文、讲解和追问会保留。今后可在「伴读 → 检查更新…」里升级。[查看 1.1 更新](docs/releases/v1.1.md)

安装包采用本地签名，尚未经过 Apple 开发者分发签名和公证，macOS 可能会阻止打开。[安装说明与校验值](docs/first-paper.md) · [Apple 安全说明](https://support.apple.com/zh-cn/102445)

## AI 助手接口

伴读通过 **Mac 上的命令行工具（CLI）** 调用 AI。先在你惯用的工具里登录，然后打开伴读，在「一键伴读」旁的设置里展开「模型」，选好程序，点「测试连接」。收到 `OK` 就可以开始了。

| 已有的工具 | 怎样接入 | 支持的功能 |
| --- | --- | --- |
| [Codex CLI](https://developers.openai.com/codex/cli/) | 选择本机的 `codex`，也可选伴读检测到的桌面应用内置版本 | 文字伴读和追问。支持图片的模型还可读页图、解读框选区域、附图追问 |
| Antigravity CLI | 选择 `agy`，刷新列表，选好模型和思考强度 | 文字伴读和追问。图表讲解依据论文文字 |
| 其他工具 | 待添加 | 用的人多了，我就补上。你也可以把[接口说明](Source/Agent.md)交给 AI，自己 Vibe Coding 一下。 |

测试连接只发一句 Hello，不带论文。正式伴读时，本机 CLI 可能会把全文和页图发给云端模型，即使只选了几页讲解。模型额度由你使用的服务提供，可能产生费用。[数据与隐私](docs/privacy.md)

## 使用说明

好的 App 不需要教会读者怎么用。你想怎么读，就怎么读。

## 声明与反馈

AI 生成的讲解可能有误，关键数据和结论请以论文原文为准。

伴读还在不断完善，**很期待听到大家的建议。** 如果你读着读着，冒出一句「这里要是能……就好了」，欢迎把这句话写进 GitHub Issues。
