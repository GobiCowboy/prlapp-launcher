---
name: prlapp-launcher
description: Parallels 应用投递启动脚本。挂载后直接运行同目录下的 prlapp.sh，并通过同目录 config.sh 配置默认快照、默认搜索目录、VM 名和共享目录路径。适用于分享、迁移或定制 prlapp。
---

# prlapp Launcher

用于 Parallels 虚拟机里的 `.app` 投递和启动。

目录中只使用两个文件：

- `prlapp.sh`
- `config.sh`

## 何时使用

当用户想要：

- 通过 Parallels 快照启动虚拟机
- 把宿主机共享目录中的 `.app` 复制到 guest 的 `/Applications`
- 调整默认快照、默认搜索目录、VM 名或共享目录路径

就使用这个 Skill。

## 执行方式

直接运行同目录脚本：

```bash
./prlapp.sh <app-name>
./prlapp.sh <snapshot-name> <folder-name> <app-name>
```

## 配置

脚本优先读取同目录下的 `config.sh`；若不存在，则读取 `config.example.sh`。

需要修改默认行为时，只改 `config.sh`，不要改 `prlapp.sh`。

关键配置项：

- `PRLAPP_VM`
- `PRLAPP_SNAPSHOT_NAME`
- `PRLAPP_SHARED_HOME`
- `PRLAPP_DEFAULT_FOLDERS`

## 默认行为

单参数模式下：

- 快照名默认取 `PRLAPP_SNAPSHOT_NAME`
- 目录搜索顺序默认取 `PRLAPP_DEFAULT_FOLDERS`

三参数模式下：

- 第一个参数是快照名
- 第二个参数是目录名或绝对目录
- 第三个参数是应用名
