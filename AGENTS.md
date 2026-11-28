# 识伴项目约定

## Git 提交标题

沿用 Conventional Commits 格式：`type(scope): summary`。范围不明确或涉及整个项目时可省略括号，写成 `type: summary`。冒号后留一个空格。

类型按改动目的选：新功能用 `feat`，修复用 `fix`，文档用 `docs`，仅改测试用 `test`，不改变行为的重构用 `refactor`，构建和日常维护分别用 `build`、`chore`。范围用简短的模块名，如 `reader`、`wordbook`。

摘要默认用英文，以动词原形开头，直接写这次改了什么。每次提交围绕一件事，相关实现和测试可一起提交。例如：`feat(reader): read selected lines from a photo`。
