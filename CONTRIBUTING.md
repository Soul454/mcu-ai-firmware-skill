# 贡献指南（Contributing）

欢迎为 `mcu-ai-firmware-skill` 提交改进、补充嵌入式参考文档或完善模板！

## 1. 分支与 PR 流程

1. Fork 本仓库，或从 `main` 创建独立功能分支（例如 `docs/add-can-bus-guide`、`fix/script-compat`）。
2. **禁止直接向 `main` 推送或 force push**；所有改动通过 Pull Request 合入。
3. 保持小步提交，一个逻辑改动对应一个清晰的 commit message。

## 2. 内容与规范要求

- **保持渐进式加载**：`skill/mcu-ai-firmware/SKILL.md` 保持精炼（建议 < 300 行），详细展开内容放到 `skill/mcu-ai-firmware/references/*.md` 并在 `SKILL.md` 的 `Reference map` 中建立相对链接。
- **可执行与可验证**：新增命令或代码片段必须真实可运行，或明确标注适用芯片系列与操作系统平台（Linux / macOS / Windows MSYS2 UCRT64）。
- **换行符与权限**：所有 `.sh`、`Makefile`、`.md`、`.c`/`.h` 文件必须使用 LF 换行符（`.gitattributes` 已配置）；可执行脚本保留 `100755` 权限。
- **严禁敏感信息**：提交前自查代码、示例、日志与提交信息中不含真实密钥、Token、内网主机名、客户名称或专有协议机密。

## 3. 提交前本地自检

在 Linux / macOS / Windows Git Bash 或 MSYS2 UCRT64 中运行：

```bash
# 1. 检查脚本语法与帮助输出
sh -n skill/mcu-ai-firmware/templates/check_architecture.sh
bash -n skill/mcu-ai-firmware/templates/check_architecture.sh
./skill/mcu-ai-firmware/templates/check_architecture.sh --help

# 2. 编译并运行主机单元测试模板
gcc -std=c11 -Wall -Wextra -Werror -Wvla \
  -o /tmp/test_example \
  skill/mcu-ai-firmware/templates/fake_bsp.c \
  skill/mcu-ai-firmware/templates/test_example.c
/tmp/test_example && rm -f /tmp/test_example
```

---

## English Summary

Fork or branch off `main` (never push directly to `main`), keep `SKILL.md` concise by placing deep dives in `references/`, ensure every added command/code example is verified or clearly platform-scoped, keep LF line endings on scripts, sanitize any sensitive details, and run the checks above before opening a Pull Request.
