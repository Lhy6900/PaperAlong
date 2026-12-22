[← 伴读 · PaperAlong](README.md)

# 参与开发

最有帮助的反馈往往很小。比如某一页的双栏被串起来了，点击讲解后定位偏了一段，或一张表被识别成了两张。如果有可以公开的例子，请附上论文链接、PDF 页码和最短复现步骤。未公开的稿件请换成自行构造的示例。

## 在本机运行 / Local development

在 macOS 14 或更新系统上安装 Apple Command Line Tools 或 Xcode。需要 `swiftc`、macOS SDK、`/usr/bin/python3`（3.9 或更高版本）和该解释器的 pip。构建不依赖旧版应用、全局安装的 PyMuPDF 或模型账号。

```sh
# From the repository root
chmod +x scripts/build.sh scripts/test.sh Tests/codex Tests/runner.py Source/bandu
./scripts/build.sh
./scripts/test.sh
open "build/伴读.app"
```

The build targets the current Mac, downloads a hash-pinned PyMuPDF wheel, and signs the app locally. The tests use synthetic PDFs and simulated readers. They require no provider account and send no requests to a model.

- 构建脚本从 [requirements.txt](requirements.txt) 读取 macOS wheel 的版本与哈希。它把 Python 依赖放进本机构建目录，使用系统开发工具提供的解释器。
- 测试脚本使用临时论文库，覆盖导入、重命名、去重、连接测试、导读检查点、版本恢复、图表顺序和整块算法识别。脚本测试最近一次构建的结果，改动源码后请重新构建。
- 本地签名用于开发。构建结果没有 Developer ID 分发签名或公证，也没有内置 Python 解释器。

## 隔离调试

想用一份空白论文库测试时，请在终端直接启动可执行文件。`BANDU_HOME` 只改变应用数据和默认论文库的位置，macOS 偏好设置以及第三方 CLI 配置仍可能共用。

```sh
export BANDU_HOME="$(mktemp -d)"
cli="$PWD/build/伴读.app/Contents/Resources/bandu"
"$cli" --help
"$cli" list
"$cli" prompt
"./build/伴读.app/Contents/MacOS/Bandu" --library
```

这份临时目录可在调试结束后自行处理。若要回到默认论文库，请在新终端启动，或先运行 `unset BANDU_HOME`。

## 从哪里开始改

| 工作内容 | 主要入口 |
| --- | --- |
| macOS 窗口、阅读布局和菜单 | [main.swift](Source/main.swift)、[Views.swift](Source/Views.swift)、[Model.swift](Source/Model.swift) |
| PDF 命中、段落定位、图表 | [Paper.swift](Source/Paper.swift)、[Passages.swift](Source/Passages.swift)、[Insights.swift](Source/Insights.swift) |
| 伴读设置、任务与追问 | [Advanced.swift](Source/Advanced.swift)、[Intelligence.swift](Source/Intelligence.swift)、[ReadingPlan.swift](Source/ReadingPlan.swift) |
| PDF 导入、目录与图表检测 | [bandu](Source/bandu)、[shelf.py](Source/shelf.py)、[visuals.py](Source/visuals.py) |
| 分段生成、对齐与会话 | [flow.py](Source/flow.py)、[stream_reader.py](Source/stream_reader.py)、[sessions.py](Source/sessions.py) |
| 提示词、CLI 协议与排版 | [Agent.md](Source/Agent.md)、[Math](Source/Math) |

`Source/Agent.md` 中的注释标记用于运行时提取提示词。改动这里时，请保留成对的标记，并用 `bandu prompt` 核对输出。

## 提交前

1. 一次改动集中解决一个阅读问题。描述影响的步骤、预期行为、实际行为和验证结果。
2. 修改解析或对齐时，在 [Tests](Tests) 中补一个短小的合成样例。不要依赖本机登录状态或真实论文库。
3. 改界面时，手动试一次窄窗口、长标题、键盘导航和「减少动态效果」。截图请去掉账号与文件路径。
4. 重跑构建和测试，执行 `git diff --check`。请勿提交 PDF、聊天记录、构建产物或密钥。安全问题请走[私下反馈流程](SECURITY.md)。

## 制作通用安装包

日常阅读直接[下载 DMG](https://github.com/Zian-0427/PaperAlong/releases/download/v1.1/PaperAlong-1.1.dmg)。上面的 `build.sh` 面向开发者，构建速度较快，使用开发工具中的 Python。需要制作完整安装包时，在仓库根目录运行以下命令。

```sh
chmod +x scripts/build.sh scripts/test.sh Tests/codex Tests/runner.py Source/bandu
/usr/bin/python3 -I -m pip install --target .build/dmg-tools dmgbuild==1.6.5
PYTHONPATH="$PWD/.build/dmg-tools" /usr/bin/python3 -B scripts/package.py
```

脚本校验并展开 Python 官方安装包，无需在系统中安装它。它合并两种架构的 PyMuPDF 模块，编译 Swift 界面和隔离的 CPython 启动器，运行离线测试，再制作并验证 `dist/PaperAlong-1.1.dmg`。测试脚本也可接收已挂载的应用绝对路径，例如 `./scripts/test.sh "/Volumes/PaperAlong 1.1/伴读.app"`。

脚本仅进行本地签名，不会申请 Developer ID、提交公证或上传文件。测试通过不会自动替换首页提供的安装包。更新发布文件时，请同时更新下载链接、`downloads/SHA256SUMS.txt`、第三方组件说明与版本记录。

## 发布应用内更新

1.1 开始，正式版的「检查更新…」从 GitHub Releases 查询最新正式标签。1.0 仍需手动安装一次。预览版只检查，不会替换正式应用。

维护者在制作完通用 DMG 后执行以下命令。请使用与应用内公钥配对的原始发布密钥，并提前在安全位置备份。一般开发和离线测试无需签名密钥。

```sh
xcrun swift scripts/sign-update.swift dist/PaperAlong-1.1.dmg
xcrun swiftc Source/ReleasePackage.swift Tests/Updates.swift -o .build/test-update
.build/test-update dist/PaperAlong-1.1.dmg 1.1
```

将 `PaperAlong-1.1.dmg` 和 `PaperAlong-1.1.dmg.sig` 一起作为 `v1.1` 正式版附件。应用会核对签名、包标识、版本和代码签名，然后在任务结束后重启。安装和回滚只操作应用包，保留用户资料目录。

独立分发的分支可用 `xcrun swift scripts/sign-update.swift --init` 生成自己的本地发布密钥。首次运行只输出公钥，已有密钥时不会覆盖。私钥保存在仓库外的 `~/Library/Application Support/PaperAlong-Release/`。请在构建前将分支的公钥和仓库名写入 `Source/ReleasePackage.swift`。切勿将私钥上传或放入安装包。应用内更新签名与 Apple Developer ID、公证各自独立。

## 全局追问压力测试

在 macOS 登录会话中执行。测试编译临时副本，使用离屏窗口、模拟 CLI 和 11 轮合成回答，结束后删除临时测试资料。三种命令分别检查长等待后续问、拖动刻度回看旧问题，以及超长纯文本。

```sh
/usr/bin/python3 Tests/Chat/run.py --latest --wait 60
/usr/bin/python3 Tests/Chat/run.py --ticks --wait 8
/usr/bin/python3 Tests/Chat/run.py --plain --size 20 --latest
```

每个阶段输出主线程 10 毫秒定时器的响应间隔、进程内存、排版视图数量和当前问题。测试另会核对正文、公式、表格、选中问题与残留任务。比较不同版本时，请使用相同测试参数并避开并发编译。
