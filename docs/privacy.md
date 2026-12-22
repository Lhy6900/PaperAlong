[← 返回首页](../README.md) · [English summary](#english-summary)

# 数据与隐私

论文和阅读记录默认存放在本机。使用生成、对齐和追问功能时，伴读会把相应内容传给你选择的命令行程序。程序可能连接远程模型，具体的留存、训练、日志和计费政策取决于程序及服务提供方。

## 什么情况下会发送内容

| 操作 | 数据如何处理 |
| --- | --- |
| 导入本地 PDF、建立索引、打开历史讲解 | 在本机处理。公式用随应用提供的 KaTeX 渲染。 |
| 导入 Word 文档 | 在本机转换成 PDF，保留原稿。 |
| AI 整理论文 | 将待分类论文的标识、标题、分类和已有主题交给所选 CLI。确认预览后才会移动文件。 |
| 检查更新 | 向 GitHub 查询正式版信息，确认更新后下载安装包和签名。请求不包含论文或追问记录。 |
| 输入 arXiv 编号或链接 | 请求 arXiv 下载对应 PDF。 |
| 查看模型列表 | 读取本机可执行文件和模型缓存，或调用所选 CLI 查询可用模型。该 CLI 可能联网。 |
| 测试连接 | 发送简短问候并验证回复。应用不会在测试消息中附加论文、页图、伴读提示词或追问历史。 |
| 一键伴读、补读、拾遗、生成新版 | 阅读程序可收到论文标题、全文、写作要求和页面图像。另一次对齐请求会处理讲解和候选原文片段。 |
| 追问、图表解读 | 可能包含当前选段、附近原文、已有讲解、会话上下文、问题和所附图片。全局追问可能使用全文。 |

**伴读范围控制哪些页面生成讲解。** 即使只选择一页，模型仍可能收到整篇论文作为上下文。需要严格限制披露范围时，仅导入获准分享的独立节选。未获授权的审稿材料、涉密文件或含个人信息的论文，请勿提交给外部服务。

## 本机保存在哪里

| 内容 | 默认位置 |
| --- | --- |
| 论文主文件夹 | `~/Documents/PaperAlong/`，可在论文库更改 |
| 索引与主文件夹配置 | `~/Library/Application Support/PaperAlong/` 下的 `library.json` 和 `library-root.json` |
| 段落、讲解版本和追问 | 同一目录下的 `books/` |
| 会话标识和工作目录 | 同一目录下的 `sessions/` |
| 主题、程序路径和选项 | macOS 用户偏好设置，域名 `app.paperalong.reader` |

外部 PDF 通常会复制到主文件夹的「未分类」。更换主文件夹不会自动迁移旧文件。主文件夹在云盘或启用同步的「文稿」目录时，操作系统或同步工具可能另行上传文件。

备份前请退出伴读，同时备份主文件夹和应用数据目录。移除 App 本身不会一并清除这些文件。若需清理，请先确认原件和备份，检查自定义目录及所选 CLI 自己的历史记录。服务端记录需按对应服务的流程管理。

## 安全使用

只选择可信的可执行文件。自定义程序会以当前用户权限运行。启动参数会保存在偏好设置里，请使用程序自己的登录机制，不要把密钥写入参数。论文中的文字可能包含误导指令，使用可调用工具的程序时应限制其权限。

公开反馈前请移除本机路径、账号、密钥、会话标识、未公开的论文片段和模型回复。参见[安全反馈](../SECURITY.md)。

## English summary

PDFs and reading history are local by default. Your chosen CLI may contact a model provider, save conversations, and incur charges. A page range controls which passages get explanations. **The reader may still receive the full text and page images.** Only use material you are authorized to share. A connection test sends a short greeting without paper content. Store credentials through your provider's login mechanism. Keep both your PDF folder and application data when backing up.
