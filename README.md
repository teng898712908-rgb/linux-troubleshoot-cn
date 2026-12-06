# Linux 服务器排障 · 免费版

**服务器出问题，先查什么？按症状找命令、看结果、给处理。**

磁盘满了、端口被占、进程卡死、服务起不来。不用背命令，按症状查：先查什么、用什么命令、结果怎么看、怎么处理。

```text
Linux 排障体检报告 v1
时间（UTC）：2026-01-10T09:00:00Z
内核：5.15.0-example
身份：普通用户

## 磁盘空间
  Filesystem 1024-blocks Used Available Capacity Mounted on
  /dev/vda1 100000000 96000000 4000000 96% /
  /dev/vdb1 1000000 100000 900000 10% /srv/example data
采集状态：完成

## 磁盘 inode
  Filesystem Inodes IUsed IFree IUse% Mounted on
  /dev/vda1 100000 90000 10000 90% /
采集状态：完成

## 内存
  MemTotal 4096000 kB
  MemFree 200000 kB
  MemAvailable 409600 kB
  SwapTotal 2048000 kB
  SwapFree 1024000 kB
采集状态：完成

## 负载
  loadavg 3.20 2.50 1.30
  nproc 2
采集状态：完成

## 监听端口
说明：普通用户已跳过监听进程详情，仍列出当前网络命名空间可见的端口。
  Netid State Recv-Q Se
……
```

## 你能拿到什么

- **10 个最常见的故障**，每个写清先查什么、命令、结果判断、处理步骤。
- **只读体检脚本** `体检.sh`：一条命令采集磁盘、内存、负载、端口、失败服务、最近报错，输出一份报告，不改系统；没有 root 权限的项自动跳过。
- **一个 Skill**：把报告交给 AI，让它按手册排查。

## 上手

1. 把 `工具/体检.sh` 传到服务器：`bash 体检.sh > 报告.txt`
2. 对照 `症状手册.md` 查异常项，或把报告交给 AI：“按 SKILL.md 看这份体检报告，先查最可能的原因。”

下载：右上角 Code → Download ZIP，完整解压。脚本需要 Python 3.10 以上，只用标准库。

## 免费版和完整版

| | 免费版（本仓库） | 完整版 |
| --- | :---: | :---: |
| 常见故障条目 | 10 个 | **53 个**（磁盘、内存、CPU、网络、端口、进程、systemd、日志、权限、定时任务、证书、Docker） |
| 只读体检脚本 | ✓ | ✓ |
| 报告解读脚本（自动标异常、指到对应条目） | — | ✓ |
| 离线速查网页（按症状或命令搜） | — | ✓ |
| 价格 | 免费 | 3.45 元买断 |

**获取完整版**：打开 [SkillPay 公开货架](https://skillpay.alipay.com/public/kimin)，点「Linux服务器排障助手」→「复制购买指令」，发给你的 AI 工具（Claude Code、Codex、Cursor、WorkBuddy 等），按提示用支付宝付款后自动安装。

## 许可

MIT，见 [LICENSE](LICENSE)。参考的开源项目和许可全文见 [来源与许可.md](来源与许可.md)。
