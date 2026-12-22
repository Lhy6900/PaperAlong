# 第三方组件与演示材料

## PyMuPDF / MuPDF

[PyMuPDF](https://github.com/pymupdf/PyMuPDF) 提供 PDF 解析及页面渲染能力。构建脚本按 [requirements.txt](requirements.txt) 中的版本和哈希获取 macOS wheel。源码仓库不内置 wheel。构建出的应用包含相应模块及其 `.dist-info/COPYING`。

PyMuPDF 和 MuPDF 提供 GNU AGPL 和商业授权两种方式。请查看 [PyMuPDF 授权说明](https://pymupdf.readthedocs.io/en/latest/about.html#license-and-copyright)、[Artifex 授权条款](https://artifex.com/licensing/) 和 [GNU AGPL v3 全文](https://www.gnu.org/licenses/agpl-3.0.html)。对应的 PyMuPDF 版本见 [PyPI 1.26.5](https://pypi.org/project/PyMuPDF/1.26.5/)。

## CPython

macOS 安装包包含 [CPython 3.13.13](https://www.python.org/downloads/release/python-31313/) 的运行库和选取的标准库模块，使用 [Python Software Foundation License](https://docs.python.org/3.13/license.html)。应用在独立模式下启动解释器，库的加载路径已改为应用内相对路径。随附许可与版权信息见应用包内的 `Contents/Resources/Python-LICENSE.txt`。本机构建脚本 `scripts/build.sh` 使用开发工具的解释器。

## KaTeX

[KaTeX](https://github.com/KaTeX/KaTeX) 用于本地排版。随附的脚本、样式和字体位于 [Source/Math](Source/Math)。KaTeX 的 MIT 许可与原始署名保存在 [Source/Math/LICENSE](Source/Math/LICENSE)。

## 模型与命令行程序

本仓库不附带第三方模型权重、账号、订阅或命令行客户端。使用相应服务须遵守各自的条款。演示所用的模型输出可能与其他配置下的结果不同。

## 演示论文

Vaswani et al. (2017). [Attention Is All You Need](https://arxiv.org/abs/1706.03762). arXiv:1706.03762.

教程和动图展示论文阅读界面中的节选。论文及其图表的权利归相应权利人所有。仓库中不提供论文 PDF。
