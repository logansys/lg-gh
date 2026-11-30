---
title: "DeepSeek视觉能力方案设计"
id: nl117-DeepSeek视觉能力方案设计
type: 能力方案
constraint: 低
status: candidate
version: "1.26"
created: "2026-08-09 17:45"
updated: "2026-11-21 22:31"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ116-总体架构标准"]
lifecycle: 长期有效
---

# DeepSeek 视觉能力方案设计

> **定位**：DeepSeek V4 系列为纯文本模型（`input_modalities` 仅 text），无原生图片输入；本能力通过"外挂视觉模型"补足 Codex + DeepSeek 场景的图片识别能力。
> **2026-08-21 重大更新**：DeepSeek 官方 API 已开放原生多模态视觉理解模型 `deepseek-v4-flash-vision-exp`（实验性，支持图片输入），本方案"官方 API 暂不支持图片输入、需外挂视觉模型"的前提已不成立。当前原生识图由 Codex 官方 Model Providers 配置的 DeepSeek Provider/模型承担；本外挂方案降级为隐私敏感 / 文档 OCR / 无 API 预算等场景的补充，待主人决策保留或归档。
> **2026-09-10 收敛更新**：DeepSeek 官方发布 DeepSeek-V4.1-Flash（原生多模态，`deepseek-flash` 为唯一模型名），旧 `deepseek-v4-flash` / `deepseek-v4-flash-vision-exp` 退役、V4 Pro 于北京时间 2026-09-14 12:00 起全部路由到 V4.1 Flash。C16 已把 Pro / Flash / Vision 三档收敛为单档 `deepseek-flash`（文本+视觉），粘贴图片即为原生识图、无需任何外挂；本方案进一步降级为**离线 / 隐私 / 文档 OCR 专项补充**，不再是 Codex 识图主链路。
> **可用性**：⏸️ 方案已调研并四方案实测（2026-08-05），2026-08-09 完成外部复扫（新模型/新方案更新），尚未选定正式接入方案，待主人决策后转 testing。2026-08-09 20:40 于 deepseek-v4-flash 下复测通过（34.5s 全对），链路可用。
> **能力边界**：图片经视觉模型转文字后交给 DeepSeek 推理；仅补足"看图"，不改变 DeepSeek 文本推理能力。

---

## 一、能力概述

DeepSeek V4 是纯文本模型，Codex 中粘贴图片会提示"不支持图片输入"。社区主流解法：DeepSeek 继续当"大脑"（推理强、便宜），另配一个视觉模型当"眼睛"——图片先被视觉模型翻译成文字描述，再喂给 DeepSeek 做推理与写代码。

| 项 | 值 |
|------|------|
| 适用场景 | Codex + DeepSeek（deepseek-v4-pro / deepseek-v4-flash）下的图片识别 |
| 核心限制 | DeepSeek 官方 API 暂不支持图片输入（网页/App 已上线识图，API 未开放） |
| 方案类型 | 透明代理 / Codex Skill / MCP 工具 / 本地模型 四类 |
| 官方立场 | DeepSeek 官方在 GitHub Copilot 接入文档中认可"外包看图"架构 |

---

## 二、方案选型（2026-08-05 调研 + 实测）

### 2.1 四类方案全景

| 类别 | 原理 | 代表项目 | 核心优势 | 核心代价 |
|------|------|----------|----------|----------|
| 透明本地代理 | Codex 与 DeepSeek 之间拦截请求，图片自动转文字 | codex-vision-proxy、agent-vision、Moon Bridge | 粘贴即用，体验最接近原生 | 需常驻后台进程 |
| Skill / 脚本外挂 | 主模型遇图主动调用脚本交给视觉 API | deepseek-vision-skill、stepfun-vision-skill、DeepSeek_Prism | 轻量、零常驻、可控 | 依赖模型记得调脚本 |
| MCP 工具 | 以 MCP 服务器形式提供识图工具 | mcp-vision、vision-primitives-mcp | 能力专业（OCR/定位/标注） | 重、配置调参成本高 |
| 本地模型 | Ollama/LM Studio 跑视觉模型 | codex-vision-plugin、deepseekimg | 隐私最强、零 API 成本 | 需显卡（6GB 起步）、质量弱一档 |

### 2.2 本机实测结果（同一测试图：中文报错+英文错误码+代码行+表单+图表）

| 方案 | 实测速度 | 识别质量 | 成本/隐私 | 结论 |
|------|---------|---------|----------|------|
| Windows 自带 OCR | 0.2 秒 | 英文/代码可读，中文拆字错字较多 | 免费、离线 | 应急提取英文/代码 |
| Ollama qwen2.5vl:3b | 冷启动 160 秒，热后 21-26 秒 | 几乎全对 | 免费、离线、无需 Key | 本地看图首选 |
| agent-vision 代理+本地视觉→DeepSeek | 26.5 秒全链路 | DeepSeek 回复完整准确 | 图片不出本机 | 生产链路验证成功 |
| DeepSeek-OCR（官方模型，本地） | 冷启动 73.6 秒 | 中英文 100% 无错，输出结构化 MD | 免费、离线、官方出品 | OCR/文档提取精度之王 |

### 2.3 已知坑

- agent-vision 的 `start/status` 命令在中文 Windows 上编码崩溃 → 用 `proxy` 子命令绕过，`status` 用 `doctor` 代替
- 手写 .env 配置代理不自动加载 → 需以环境变量方式启动（`VISION_API_KEY/VISION_BASE_URL/VISION_MODEL`）
- 纯 CPU 推理偏慢（21-74 秒）；注册免费智谱 GLM-4.6V-Flash Key 可将看图耗时降到秒级（GLM-4.6V-Flash 为 2026-07-29 发布的新免费档，取代 GLM-4V-Flash 成为首选）

---

## 三、部署方法（以选定方案为准，待主人决策后细化）

### 3.1 推荐路径

1. **日常看图**：agent-vision 代理 + 本地 qwen2.5vl（隐私最好）或免费云端视觉 API（最快）
2. **文档/扫描件文字提取**：DeepSeek-OCR 官方模型（精度最高）
3. **轻量应急**：Windows 自带 OCR 兜底

### 3.2 部署前置

- Ollama（本地视觉模型，磁盘约 10GB）
- 或视觉 API Key（智谱 GLM-4.6V-Flash 免费首选 / 通义 qwen3-vl-flash / 阶跃 step-3.7-flash / MiniMax-M3 等免费或低价档）

### 3.3 生效与验证

- 代理方案：启动代理 → Codex 会话内粘贴图片 → 验证 DeepSeek 能否收到图片文字描述并正确推理
- 验证基准：与 2026-08-05 实测同一张测试图（含中文报错、错误码、代码行、表单、图表）比对识别质量

### 3.4 回滚

- 代理方案：停止代理进程、恢复修改前的 Codex 配置
- Skill 方案：移除 Skill 包即可
- 本地模型：`ollama rm <model>` 释放磁盘

---

## 四、能力边界

### 4.1 能做什么

- Codex + DeepSeek 会话中识别报错截图、UI 稿、图表、表单
- 文档/扫描件 OCR（DeepSeek-OCR 中英文 100% 无错，输出结构化 Markdown）
- 保留 DeepSeek 文本推理与低成本优势

### 4.2 不能做什么（限制）

| 限制 | 说明 |
|------|------|
| 图片损耗 | 图片"翻译成文字"后小字、精细布局有损耗；OCR 类需求须明确要求"逐字转录" |
| 隐私 | 除本地模型外，图片会发送给视觉服务商（智谱/魔搭/小米/百炼等），敏感截图先看隐私政策 |
| 模型能力 | DeepSeek API 未开放原生识图前，所有方案均为外挂；官方开放后本能力需重新评估 |
| 成熟度 | 相关项目均为 2026 年 6-8 月社区新项目，无 DeepSeek/OpenAI 官方支持，选型优先带备份/回滚机制的 |

---

## 五、与相关能力的关系

| 场景 | 首选能力 |
|------|------|
| 图片识别（Codex + DeepSeek） | 本能力（DeepSeek视觉能力（BZ116-总体架构标准）） |
| 文档转 MD（扫描件/PDF） | [[A-标准层/A30-标准库/BZ193-PDF转MD标准/BZ193-PDF转MD标准-PDF转MD能力/PDF转MD方案设计|PDF转MD方案]] |
| 浏览器截图后读图 | 本能力 + 浏览器自动化（浏览器自动化能力（BZ192-浏览器操作标准）） |

---

## 六、外部方案复扫（2026-08-09）

> 基于 2026-08-05 调研后的一轮外部复扫。结论：官方 API 仍未开放识图，外挂方向不变；但免费视觉模型与"路由网关"类方案出现明显升级，选型矩阵需更新。

### 6.1 官方动态（截至 2026-08-09）

| 动态 | 说明 | 影响 |
|------|------|------|
| DeepSeek V4-Flash 正式版 API 公测（07-31） | 官方 models.json `input_modalities` 仍仅 text、`supports_image_detail_original=false`；Agent 能力增强、原生 Responses 协议 | 外挂眼睛方向不变 |
| deepseek-v4-pro 接入 Codex | 官方预计 2026 年 8 月初跟上（阿里云文章 2026-08-03） | V4-Pro 就绪后本能力适用范围扩大 |
| 识图模式（网页/App）稳定运行 | status.deepseek.com 显示 Vision Mode 可用性 100%（2026 年 5-8 月）；API 未开放图片输入 | 官方"眼睛"仍仅限 C 端 |
| DeepSeek-OCR 2（2026-01-27 开源） | DeepEncoder V2 + "视觉因果流"（Visual Causal Flow），比 OCR v1 更接近人类读图；CloudPrice 已列 DeepSeek-OCR 2 | 文档/扫描件 OCR 精度路线升级，本地首选升级为 OCR 2 |
| 官方开源多模态：DeepSeek-VL2 / Janus-Pro-7B | 均可 Ollama 本地运行，DeepSeek 自家模型 | 本地"眼睛"可换官方模型，隐私最强 |

### 6.2 新视觉模型（免费/低价档升级）

| 模型 | 出品 | 状态 | 亮点 |
|------|------|------|------|
| GLM-4.6V-Flash | 智谱 | 2026-07-29 发布，完全免费 | 128K 上下文、支持思考模式；8 月新方案默认首选，取代 GLM-4V-Flash |
| qwen3-vl-flash | 通义 | 免费档按 token 计费 | 输入 0.15 元/百万、输出 1.5 元/百万，单张截图约 0.02 元 |
| MiniMax-M3 | MiniMax | 多模态 | 原生图片/视频理解，被 GodeX 网关用作"看图后端" |
| DeepSeek-VL2 / Janus-Pro-7B | DeepSeek | 开源、可本地 | 图片不出本机，官方自家模型 |

### 6.3 新增/更新方案（2026-08-02 ~ 08-07）

| 方案 | 类型 | 时间 | 要点 |
|------|------|------|------|
| vision-adapter-bridge（原 auto-vision-bridge 更名） | 智能中转层 | 08-02 | 自动判断模型是否支持视觉：有图→视觉模型转文字，纯文本→原样透传；LRU 图片缓存；透明/技能/MCP 三模式；Windows 原生（start-bridge.ps1）；本地 Ollama 可选 |
| GodeX v1.1.0 | Responses 网关 | 05-31（持续更新） | 一个端口统一接 DeepSeek/智谱/小米/MiniMax；MiniMax-M3 原生图片/视频理解；思考开关控制；npm/Docker 部署，Codex 集成文档齐全 |
| DSCodex v0.5.1 | 路由 + GPT 视觉 | 07-30 起迭代 | 借用 ChatGPT OAuth 让 GPT（默认 gpt-5.6-sol）看图再注入 DeepSeek；sha256 同图只描述一次；Windows 原生、无需额外视觉 Key |
| codex-see | Skill | 08-06 | GLM-4.6V-Flash 主路 + Apple Vision 本地 OCR 兜底；视频切帧、扫描 PDF 分批、429 退避重试；本地部分 macOS（GLM 路径跨平台） |
| codex-deepseek-vision-mcp | MCP + Skill | 08-04 | 基于 llm-vision-mcp；多 provider 预设；maxTokens 提到 8192 防截断；默认 GLM-4.6V-Flash |
| deepseek-free-eyes / harness_skills vision-assist | Skill | 08-01 / 08-04 | GLM 免费链自动降级：glm-4.1v-thinking-flash → glm-4.6v-flash → glm-4v-flash；vision-assist 另带 Windows 本地 OCR 兜底 |
| configure-glm-vision | Skill + MCP | 08-04 | 一键配置 analyze_image MCP 工具 + glm-4.6v-flash |
| deepseek-vision-gateway | 网关（Anthropic 格式） | 08-05 | Claude Code 场景：带图请求转 GLM-4V-Flash 识别，SSE 流式返回 |
| Neostry/vision-skill | Skill | 08-03 | Agent Skills 标准、零依赖，兼容 Reasonix/opencode/Codex |

### 6.4 选型更新（对比 08-05 结论）

- **免费视觉模型首选升级**：GLM-4V-Flash → **GLM-4.6V-Flash**（128K 上下文、思考模式，8 月新方案默认）。
- **"路由网关"思路已有轻量落地**：vision-adapter-bridge 做到"纯文本透传 + 有图转视觉"，比统一转文字损耗更小；GodeX + MiniMax-M3 是最接近"有图走原生多模态模型"的网关，一个端口统一多模型。
- **OCR 场景升级**：DeepSeek-OCR v1 → **DeepSeek-OCR 2**（2026-01-27 开源，DeepEncoder V2 / 视觉因果流），文档提取精度路线再上一档。
- **本地隐私方案扩充**：qwen2.5vl 之外可加 **DeepSeek-VL2 / Janus-Pro-7B**（DeepSeek 自家开源多模态，Ollama 可跑）。
- **有 ChatGPT 订阅的用户**：DSCodex（借 OAuth 用 GPT 看图）仍是"零新增成本 + 高质量"选项，且已原生支持 Windows。

### 6.5 结论与待决策点

1. 整体方向不变：DeepSeek 当大脑 + 外挂眼睛；官方 API 开放识图前无需重做架构。
2. 正式接入候选收敛建议：日常看图 = agent-vision 或 vision-adapter-bridge（后端 GLM-4.6V-Flash）；文档/扫描件 = DeepSeek-OCR 2 本地；应急 = Windows 自带 OCR。
3. 待主人决策：选定正式接入方案 → 本能力转 testing（部署后用 2026-08-05 同一测试图复验）。

---

---

## 七、五场景方案映射（2026-08-09）

> 按主人需求拆分五个使用场景，逐一给出外部成熟方案与推荐路径。识图场景沿用 §二~§六结论，本节约定"哪个场景用哪套方案"。

### 7.1 场景总览

| # | 场景 | 关键外部方案 | 推荐首选 | 成本/依赖 |
|---|------|------------|---------|----------|
| ① | 文生图 | codex-multimodal、Deepseek-omnimodal、pi-codex-api、Janus-Pro-7B、Agnes Image 2.1 Flash、Pollinations.ai、即梦 jimeng-free-api | 本地 Janus-Pro-7B（隐私）或 codex-multimodal 硅基流动生图（低价） | 免费~0.14 元/张 |
| ② | 图片识别 | agent-vision / vision-adapter-bridge、codex-see、deepseek-vision-skill、configure-glm-vision、Deepseek_Prism | agent-vision 或 vision-adapter-bridge（后端 GLM-4.6V-Flash） | GLM-4.6V-Flash 免费 |
| ③ | 网页浏览器图片识别 | Deepseek-omnimodal（内置 Playwright 截图）、agent-vision-toolkit、vision-primitives-mcp、@puxora/browserpilot、mcp-browser-use | 浏览器自动化截图 + agent-vision-toolkit 读图 | 免费（截图本地/云端视觉） |
| ④ | 本地上传图片识别 | 透明代理（codex-vision-proxy / vision-adapter-bridge）、mcp-vision、qwen-vision-mcp、本地 Ollama qwen2.5vl | 粘贴即用透明代理（云端）或 Ollama qwen2.5vl（离线） | 免费~0.02 元/张 |
| ⑤ | 文档中图片识别 | DeepSeek-OCR 2、wssfk12138/deepseek-vision、codex-see（PDF 渲染）、MinerU、PDF转MD能力（BZ193-PDF转MD标准） 文档格式转换 | DeepSeek-OCR 2 本地（精度之王） | 免费、离线 |

### 7.2 ① 文生图

> C15 原定位只覆盖识图；文生图是本次新扩场景。当前环境无 OpenAI API Key（已核实为空），Codex 内置生图工具不可用，需外接方案。

| 方案 | 类型 | 要点 | 成本 |
|------|------|------|------|
| codex-multimodal（kk3270529434） | 外部增强 | 识图+生图双能力：识图走百炼 qwen3.5-omni-plus（约 0.8 元/百万输入 token），生图走硅基流动 Qwen-Image（约 0.14 元/张） | 低 |
| Deepseek-omnimodal（good-boy4069）v3.1.0 | MCP 插件 | 识别+生成图片/视频/音频，Qwen/DashScope 后端，四个 stdio MCP server | 按 API 计费 |
| pi-codex-api（@99percentpeople，08-07） | API 借用 | 借 Codex 订阅的 gpt-image-2 生图，第三方 provider（如 DeepSeek）下也可用，无需 OpenAI API Key | 随订阅 |
| Janus-Pro-7B（DeepSeek 官方开源） | 本地模型 | 既能看图又能生图，Ollama 一键跑，约 2.8GB / 需 8GB 显存 | 免费、离线 |
| Agnes Image 2.1 Flash | 免费云端 | agnes-free-image skill，云端生图 | 免费 |
| Pollinations.ai | 免费云端 | 免 Key 文生图 API | 免费 |
| 即梦 jimeng-free-api | 免费云端 | 每日 66 积分 | 免费（限频） |

**推荐**：本地隐私优先 → Janus-Pro-7B；低成本高画质 → codex-multimodal（硅基流动 Qwen-Image）；零配置体验 → Agnes Image / Pollinations.ai。

### 7.3 ② 图片识别

| 方案 | 类型 | 要点 |
|------|------|------|
| agent-vision / vision-adapter-bridge | 透明中转 | 改 base_url 走本地代理，粘贴图片自动转文字；vision-adapter-bridge 支持"纯文本透传+有图转视觉" |
| codex-see | Skill | GLM-4.6V-Flash 主路 + 本地 OCR 兜底，视频切帧、PDF 分批 |
| deepseek-vision-skill / Deepseek_Prism | Skill | 脚本把本地图片 base64 → 视觉 API；Prism 提供 VEP/1 证据包 |
| configure-glm-vision | Skill + MCP | 一键配置 analyze_image 工具 + glm-4.6v-flash |

**推荐**：日常会话粘贴看图 = agent-vision 或 vision-adapter-bridge（后端 GLM-4.6V-Flash 免费档）；本机实测链路已验证（8-05 基线 26.5s；8-09 ds 模型复测 34.5s，DeepSeek 回复完整准确）。

### 7.4 ③ 网页浏览器图片识别

| 方案 | 类型 | 要点 |
|------|------|------|
| Deepseek-omnimodal | MCP | 内置 Playwright 网页截图 MCP，截图后识别 |
| agent-vision-toolkit（Anionex） | 视觉工具+透明代理 | 截图粘贴即用；UI 还原、长截图 OCR、视觉定位（ground/detect 坐标级） |
| vision-primitives-mcp / codex-vision-bridge（zouyuanqing） | MCP | 21 个工具、定位标注裁切、Computer Use，后端 MiMo V2.5 |
| @puxora/browserpilot | 浏览器控制 | 真实 Chrome 控制+截图 |
| mcp-browser-use | 浏览器控制 | 浏览器自动化，需视觉模型支持 |

**推荐**：与 [[A-标准层/A30-标准库/BZ192-浏览器操作标准/BZ192-浏览器操作标准-浏览器自动化能力/浏览器自动化方案设计|浏览器自动化方案]]（C01-A）联动——浏览器截图 → agent-vision-toolkit 读图/OCR/定位。选 MCP 方案时优先带坐标级定位的（vision-primitives-mcp / agent-vision-toolkit），可支持点击式操作。

### 7.5 ④ 本地上传图片识别

| 方案 | 类型 | 要点 |
|------|------|------|
| codex-vision-proxy / vision-adapter-bridge | 透明代理 | 改 base_url 走本地代理，粘贴图片自动转文字，体验最接近原生 |
| deepseek.vision-skill 类 | Skill | 脚本把本地图片 base64 → 视觉 API；stepfun-vision-skill 有 --latest 恢复被吞图片 |
| mcp-vision | MCP | analyze_image / ocr_extract 工具 |
| qwen-vision-mcp | MCP | DashScope 后端视觉识别 |
| Ollama qwen2.5vl / DeepSeek-VL2 / Janus-Pro | 本地模型 | 图片不出本机，qwen2.5vl 本机实测 21-26 秒近乎全对 |

**推荐**：粘贴即用 = 透明代理；隐私敏感图 = 本地 Ollama qwen2.5vl（已验证）；批量/程序化 = mcp-vision 或 qwen-vision-mcp。

### 7.6 ⑤ 文档中图片识别

| 方案 | 类型 | 要点 |
|------|------|------|
| DeepSeek-OCR 2 | 官方开源模型 | 本地 GGUF 可用（ollama pull deepseek-ocr）；DeepEncoder V2 / 视觉因果流，文档 OCR 精度最高；本机实测中英文 100% 无错 |
| wssfk12138/deepseek-vision | Skill | 扫描 PDF 批量转 DOCX/文本、图片表格转可编辑表格、DOCX 渲染质检 |
| codex-see | Skill | PDF 逐页渲染 → 本地 OCR/GLM 分批，表格/图表不降级纯 OCR |
| MinerU（ds-vision-skill 集成） | 文档解析 | PDF/论文/报告解析、表格提取、公式识别、多栏排版恢复、Markdown 结构化输出 |
| PDF转MD能力（BZ193-PDF转MD标准） 文档格式转换 | 既有能力 | liteparse / pdf2md / markitdown / pymupdf4llm 已实测（C12-C14），PDF 转 MD 场景直接复用 |

**推荐**：扫描件/手写/复杂排版 = DeepSeek-OCR 2 本地（精度之王）；批量结构化 = MinerU；既有 PDF→MD 流程 = 直接复用 PDF转MD能力（BZ193-PDF转MD标准），不必另起炉灶。

### 7.7 落地顺序建议

1. **先落 ② 图片识别**（底座，四方案已实测）→ 2. **④ 本地上传**（同一条链路，仅入口不同）→ 3. **③ 网页读图**（加浏览器截图）→ 4. **⑤ 文档读图**（接 DeepSeek-OCR 2 / PDF转MD能力（BZ193-PDF转MD标准））→ 5. **① 文生图**（新能力，建议单独立 C17 条目或并入本能力扩展）

---

## 变更记录

- v1.26 (2026-11-21 22:31): C16 退役后移除活动能力链接；DeepSeek 原生识图改由 Codex 官方 Model Providers 承载。

- v1.25 (2026-09-10 21:00): 官方 V4.1 Flash 收敛——DeepSeek 发布 DeepSeek-V4.1-Flash（原生多模态，`deepseek-flash` 唯一模型名），旧 V4 Flash / Flash-Vision-Exp 退役、V4 Pro 于北京时间 2026-09-14 12:00 起路由到 V4.1 Flash；C16 三档收敛为单档 `deepseek-flash`（文本+视觉），Codex 内粘贴图片即为原生识图。本方案（外挂视觉模型）正式降级为离线 / 隐私 / 文档 OCR 专项补充，不再作为 Codex 识图主链路；Codex多模型切换方案设计 1.17→1.18 联动修订。

- v1.24 (2026-08-29 00:52): 官方 API 开放原生视觉后重新评估——DeepSeek 已上线 `deepseek-v4-flash-vision-exp`（2026-08-21），"外挂眼睛"前提失效；官方原生识图经 Codex 多模型切换能力（C16）的 `deepseek-vision` 档位接入，本方案定位降级为补充，待主人决策。

- v1.23 (2026-08-10 21:58): 断链修复——引用路径更新至 A 层新结构与 A50-Skill 新编号。
- v1.22 (2026-08-10 20:58): 元数据迁移——id 对齐目录（nl117-DeepSeek视觉能力方案设计）、domain 统一、状态升级为 current。
- v1.21 (2026-08-09 20:40): ds 模型切换后复测——主人切至 deepseek-v4-flash 后，用 2026-08-05 同一测试图复跑 agent-vision + Ollama qwen2.5vl:3b 链路，34.5s 全对（HTTP 200），图片识别链路验证通过；Ollama 升级 0.32.6。文生图仍待外部方案，待主人决策。
- v1.20 (2026-08-09 20:00): 新增 §七 五场景方案映射（主人五场景需求：文生图/图片识别/网页浏览器图片识别/本地上传图片识别/文档中图片识别）。文生图为新扩场景（当前环境无 OpenAI Key，内置生图不可用）：codex-multimodal / Deepseek-omnimodal / pi-codex-api / Janus-Pro-7B / Agnes Image / Pollinations.ai / jimeng-free-api；识图三场景收敛到 GLM-4.6V-Flash 免费后端 + agent-vision 系列透明代理；文档读图首选 DeepSeek-OCR 2 本地（复用 PDF转MD能力（BZ193-PDF转MD标准））。落地顺序建议：②识图→④本地上传→③网页读图→⑤文档读图→①文生图。文生图建议单独立 C17 或并入本能力扩展，待主人决策。
- v1.10 (2026-08-09 18:12): 外部方案复扫（覆盖 08-02~08-07 新增/更新 9 项方案 + 官方动态）：GLM-4.6V-Flash 成为免费首选；vision-adapter-bridge 落地"路由网关"思路；GodeX v1.1.0（MiniMax-M3 原生多模态）；DSCodex v0.5.1（GPT OAuth 看图）；DeepSeek-OCR 2 / DeepSeek-VL2 / Janus-Pro 补充本地与 OCR 路线；新增 §六。待主人选型转 testing。
- v1.00 (2026-08-09 17:45): 创建。登记 C15-DeepSeek视觉能力（candidate）：基于 2026-08-05 调研与四方案实测，待主人选定正式接入方案后转 testing。
