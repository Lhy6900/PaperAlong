# 伴读 Agent 入口

先执行本目录下的 `./bandu prompt` 阅读中文伴读规范，或执行 `./bandu prompt classify` 阅读分类规范。完整说明见同目录 Agent.md。每个原文段落各写一条伴读，写法以 `./bandu prompt` 中的当前提示词为准。请使用 CLI 校验、写入和回读。

写入时用 --agent 标明自身名称，已知模型时附 --model。先记录 read 返回的版本，再用 --version 标明来源。仅通过 bandu 读写。
