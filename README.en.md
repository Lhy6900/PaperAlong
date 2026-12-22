<p align="center">
  <img src="docs/assets/icon.png" width="104" alt="A reader and a small robot sitting together on a leaf">
</p>

<h1 align="center">PaperAlong · 伴读</h1>

<p align="center">
  <strong><a href="https://github.com/Zian-0427/PaperAlong/releases/download/v1.1/PaperAlong-1.1.dmg">Download for macOS · 1.1</a></strong> ·
  <a href="docs/assets/PaperAlong-1.0.mp4?raw=true">▶ Watch the film · 1:10</a> ·
  <a href="docs/first-paper.md">Guide (中文)</a> ·
  <a href="README.md">简体中文</a>
</p>

There are more papers coming out than I can keep up with, so I often ask AI for a summary. If a paper catches my eye, I’ll usually write a prompt asking it to walk me through the whole thing.

It saves time. The trouble is that after reading a summary, it’s hard to say what I’ve missed. Once I open the PDF, I’ve got plenty of questions.

**When I read through AI’s filter, details can disappear before I ever get a chance to notice them.**

> For example, AI might say that method A is faster than method B and leave out three words from a table footnote — **excluding preprocessing time**.
>
> Without that footnote, would you think to ask whether A is still faster once preprocessing is included?

Those are the *unknown unknowns*. **Some questions only come to mind once you’ve read the line that prompts them.**

For some papers, the gist is enough. **When I find a paper worth reading closely, I like to go back to the original and follow the authors’ reasoning paragraph by paragraph.**

I get a much better feel for a field when I go back to the text with questions of my own and start seeing how the arguments in different papers fit together.

That’s why I built **PaperAlong**. The PDF is on the left and AI explanations in Chinese are on the right, one paragraph at a time. I can read straight through the commentary. If I want a closer look, I can click a page number and go straight to the passage.

<h3 align="center">Read papers with AI, not through AI.</h3>

<p align="center">
  <a href="docs/assets/PaperAlong-1.0.mp4?raw=true"><img src="docs/assets/reading.gif" width="100%" alt="Play the complete PaperAlong film"></a>
</p>

<p align="center">
  <a href="docs/assets/PaperAlong-1.0.mp4?raw=true">▶ Watch the full film</a> ·
  <a href="docs/assets/paragraphs.png">View a still frame</a>
</p>

<sub>Recorded using <a href="https://arxiv.org/abs/1706.03762">Attention Is All You Need</a>. The film shows actual model output with shorter waiting times and added lines to illustrate passage matching.</sub>

## Features

1. **Start with an overview.** Read about the problem, approach, and evidence while PaperAlong prepares the rest of the commentary.
2. **Read side by side.** Each explanation in Chinese points to a passage in the original PDF. Click a page number to see the source, or select a paragraph to find its explanation.
3. **Follow the evidence.** Browse figures, tables, numbered equations, and algorithms in paper order. Each algorithm stays together as a single block.
4. **Ask in context.** Select a passage and press `⌘J`. PaperAlong includes the surrounding context and saves the conversation with the paper. Use the left-hand timeline to revisit a question.
5. **Organize your library.** Import PDFs, Word files, or arXiv links. Preview AI suggestions for topics and file locations before moving anything.

## Installation

[Download PaperAlong 1.1](https://github.com/Zian-0427/PaperAlong/releases/download/v1.1/PaperAlong-1.1.dmg), open the DMG, and drag 伴读 into Applications. The app runs on Apple silicon and Intel Macs with macOS 14 or later. Python and the PDF engine are included.

**Upgrading from 1.0?** Quit PaperAlong and replace 伴读 in Applications. Your papers, explanations, and conversations stay in place. For future updates, choose 伴读 → 检查更新… [What’s new in 1.1](docs/releases/v1.1.md)

The app is ad-hoc signed. It has no Developer ID distribution signature or Apple notarization, so macOS may block it. [SHA-256 checksum](downloads/SHA256SUMS.txt) · [Apple security guidance](https://support.apple.com/en-us/102445)

## AI assistant integrations

PaperAlong calls **a command-line tool (CLI) on your Mac**. Sign in through your preferred tool. Open settings next to 一键伴读, expand 模型, choose the program, and click 测试连接. Look for `OK`. The interface and default explanations are in Chinese.

| Tool | Setup | Support |
| --- | --- | --- |
| [Codex CLI](https://developers.openai.com/codex/cli/) | Choose `codex` or a bundled copy detected in a desktop app. | Text commentary and follow-ups. Vision models can also read page images, explain selected regions, and take images with questions. |
| Antigravity CLI | Select `agy`, refresh the list, and choose a model and reasoning level. | Text commentary and follow-ups. Figure explanations use the paper’s text. |
| Other tools | To be added | I’ll add integrations as demand grows. You can also give your AI assistant the [interface guide](Source/Agent.md) and vibe-code your own. |

The connection test sends a short greeting without any paper content. During a reading, a local CLI may send the full text and page images to a cloud model, even for a limited page range. Your provider’s usage limits and charges apply. [Data handling](docs/privacy.md)

## How to use PaperAlong

A good reading app should be easy to pick up. Read however you like.

## A note on accuracy and feedback

AI explanations can contain mistakes. Check key figures and conclusions against the original paper.

**Suggestions are welcome.** If you ever catch yourself thinking “I wish I could…” while reading, please finish that sentence in a GitHub issue. It’s a great way to help shape PaperAlong.
