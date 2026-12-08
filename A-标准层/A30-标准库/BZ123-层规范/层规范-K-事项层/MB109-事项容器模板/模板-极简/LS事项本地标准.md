---
apiVersion: "logan/v1"
kind: "standard"
profile: "logan/standard@1.3.0"
id: "ls1000-{standard-slug}"
title: "LS1000-{标准名称}"
status: "draft"
version: "1.0.1"
created: "{YYYY-MM-DDTHH:mm:ss}"
creator: "{creator}"
owner: "主人"
layer: "K"
data_class: "business"
constraint: "high"
std_scope: "local"
stage: "incubation"
owner_item: "SX{n}"
project_scope: "project"
project_ids: ["{PROJECT_ID}"]
cross_project_access: "deny"
tags: ["标准", "标准/本地"]
description: "{本标准的适用边界与目标，不超过200字}"
---

# LS1000-{标准名称}

> **定位**：{解决什么具体事项问题，为什么不能作为跨项目通用标准}
> **所属事项**：{SX编号与名称，由 K20 事项注册表解析}
> **当前库位**：所属事项 `70-文件库`的对应话题文件夹内，由根级 `文件库注册表`登记；事项工作台“标准”表维护 LS 索引和正式状态

## 适用范围

- 适用事项：
- 适用项目：
- 不适用范围：

## 输入与触发

- 何时必须执行：
- 需要读取的事实、资料或配置：

## 规则

1. {MUST/SHOULD 规则}

## 例外与升级边界

- 例外：
- 与其他 A 层标准冲突时：
- 可泛化信号：
- 进入 A 层前必须完成的跨项目验证：

## 验收与证据

- 验收条件：
- 测试样例：
- 评审记录：
- 主人批准：

## 生命周期

- 孵化中：文件位于 `SX{n}-{名称}-70-文件库/{YYMMDD-话题}/`，`status: candidate`
- 转正后：保留同一文件与 LS 编号，`status: project-current`
- 归档后：保留文件身份，`status: archived`，并在事项工作台“标准”表和根级文件库注册表更新状态

## 变更记录

- v1.0.1（2026-12-02）：对齐 BZ229-v2，本地标准正文进入 70 话题文件夹，索引进入事项工作台，目录由根级注册表维护。
- v1.0.0（{YYYY-MM-DD HH:MM}）：按 BZ229 更新事项本地标准存储、注册和状态流转。
