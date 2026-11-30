# -*- coding: utf-8 -*-
"""BZ223 YAML 元数据标准 —— 注册源（唯一真源）。

注册源 -> schema/envelope.schema.json + schema/kinds/*.json + schema/vocab/*.json
        -> registry/字段登记表.md
禁止手工编辑生成物；任何改动一律改本文件后重新生成（build-artifacts.py）。
"""

API_VERSION = "logan/v1"

DATETIME_PATTERN = r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$"
SEMVER_PATTERN = r"^\d+\.\d+\.\d+$"
ID_PATTERN = r"^[A-Za-z0-9][A-Za-z0-9-]*$"
PROFILE_PATTERN = r"^logan/[a-z_]+@\d+\.\d+\.\d+$"

LAYERS = {
    "A": "标准层",
    "K": "事项层",
}

LAYER_ALIASES = {
    "B": {"layer": "A"},
    "F": {"layer": "K"},
    "H": {"layer": "K"},
    "Q": {"layer": "K"},
    "S": {"layer": "K"},
    "T": {"layer": "K"},
    "U": {"layer": "K"},
    "V": {"layer": "K"},
    "Y": {"layer": "K"},
    "Z": {"layer": "K"},
}


def F(name, tier, **kw):
    d = {"name": name, "tier": tier}
    d.update(kw)
    return d


FIELDS = [
    F("$schema", "L1", type="string", obsidian="Text", note="JSON Schema 关联路径，供编辑器实时校验"),
    F("apiVersion", "L1", const=API_VERSION, required=True, obsidian="Text", note="信封结构版本"),
    F("kind", "L1", ref="kind", required=True, obsidian="Text", note="对象类型（受控）"),
    F("profile", "L1", type="string", pattern=PROFILE_PATTERN, required=True, obsidian="Text", note="kind 内约束版本"),
    F("id", "L1", type="string", pattern=ID_PATTERN, required=True, obsidian="Text", note="稳定身份，不可变，不承载分类"),
    F("title", "L1", type="string", required=True, obsidian="Text", note="显示标题，可修改"),
    F("status", "L1", ref="status", required=True, obsidian="Text", note="对象生命周期（受控）"),
    F("version", "L1", type="string", pattern=SEMVER_PATTERN, required=True, obsidian="Text", note="SemVer 三段"),
    F("created", "L1", type="string", pattern=DATETIME_PATTERN, required=True, obsidian="Date & time", note="文档建立时间"),
    F("updated", "L1", type="string", pattern=DATETIME_PATTERN, required=True, obsidian="Date & time", note="最后修改时间"),
    F("creator", "L1", type="string", required=True, obsidian="Text", note="创建者标识"),
    F("owner", "L1", type="string", required=True, obsidian="Text", note="所有者"),
    F("layer", "L1", ref="layer", required=True, obsidian="Text", note="归属层（受控）"),
    F("data_class", "L1", ref="data_class", required=True, obsidian="Text", note="数据分级（受控）"),
    F("manager", "L1", type="string", obsidian="Text", note="维护者"),
    F("name", "L1", type="string", obsidian="Text", note="机器可读 slug，注册表键"),
    F("description", "L1", type="string", maxLength=200, obsidian="Text", note="摘要，超出写正文"),
    F("aliases", "L1", type="array", items={"type": "string"}, obsidian="List", note="Obsidian 原生保留名"),
    F("cssclasses", "L1", type="array", items={"type": "string"}, obsidian="List", note="Obsidian 原生保留名"),
    F("tags", "L1", type="array", items={"type": "string"}, obsidian="Tags", note="Obsidian 专用 Tags 类型"),
    F("domain", "L2", type="string", obsidian="Text", note="领域概念；禁止写路径"),
    F("level", "L2", enum=["L1", "L2", "L3", "L4"], obsidian="Text", note="层级"),
    F("constraint", "L2", ref="constraint", obsidian="Text", note="约束力；kind=standard 必填"),
    F("importance", "L2", ref="importance", obsidian="Text"),
    F("confidence", "L2", ref="confidence", obsidian="Text"),
    F("state", "L2", ref="state", obsidian="Text", note="域内进展态（按 kind 取子集）"),
    F("result", "L2", ref="result", obsidian="Text", note="判定结论"),
    F("stage", "L2", ref="stage", obsidian="Text", note="孵化/开发阶段"),
    F("cycle", "L2", ref="cycle", obsidian="Text"),
    F("upgrade_target", "L2", type="string", obsidian="Text", note="事项内孵化候选的目标 A 层编号"),
    F("retrieval", "L2", ref="retrieval", obsidian="Text", note="检索准入：AI 默认可否读取"),
    F("publish_scope", "L2", ref="publish_scope", obsidian="Text", note="发布范围：是否随 A 层分发给客户端"),
    F("std_scope", "L2", ref="std_scope", obsidian="Text", note="标准范围：A 层通用或 K 层事项本地"),
    F("superseded_by", "L2", type="string", obsidian="Text", note="替代本文档的对象 id"),
    F("superseded_at", "L2", type="string", pattern=DATETIME_PATTERN, obsidian="Date & time", note="被取代时间"),
    F("retrieval_note", "L2", type="string", maxLength=200, obsidian="Text", note="降级/排除理由"),
    F("owner_item", "L2", type="string", obsidian="Text", note="归属事项 SX 编号；仅 K 层本地标准必填"),
    F("project_scope", "L2", enum=["global", "project", "shared"], obsidian="Text", note="项目作用域：全局/单项目/显式共享"),
    F("project_ids", "L2", type="array", items={"type": "string"}, obsidian="List", note="适用项目 ID；project 必须 1 个，shared 至少 2 个"),
    F("cross_project_access", "L2", enum=["allow", "explicit-only", "deny"], obsidian="Text", note="其他项目默认访问策略"),
    F("summary_only", "L2", type="boolean", obsidian="Checkbox", note="其他项目仅可读取汇总，不可展开原件"),
    F("period", "L2", type="string", obsidian="Text", note="周期表达式"),
    F("occurred_at", "L2", type="string", pattern=DATETIME_PATTERN, obsidian="Date & time", note="事件发生时间"),
    F("labels", "L2", type="object", obsidian="(不编辑)", note="冷字段：机器用键值对"),
    F("annotations", "L2", type="object", obsidian="(不编辑)", note="冷字段：外部系统引用，键形如 a/b"),
    F("relations", "L2", type="array", obsidian="(不编辑)", note="冷字段：关系对象数组",
      items={"type": "object", "required": ["type", "target"], "properties": {
          "type": {"$vocab": "relation-type"},
          "target": {"type": "string"},
          "version": {"type": "string", "pattern": SEMVER_PATTERN},
          "note": {"type": "string"}}, "additionalProperties": False}),
    F("provenance", "L2", type="object", obsidian="(不编辑)", note="冷字段：血缘",
      properties={"derived_from": {"type": "array", "items": {"type": "string"}},
                  "generated_by": {"type": "string"},
                  "attributed_to": {"type": "string"}}),
]


KIND_FIELDS = {
    "standard": {
        "title": "标准", "layers": ["A", "K"], "prefix": "BZ / LS",
        "required": {"constraint": F("constraint", "L3", ref="constraint")},
        "optional": {},
    },
    "layer_spec": {
        "title": "层规范", "layers": ["A"], "prefix": "",
        "required": {}, "optional": {"layer_spec_ref": F("layer_spec_ref", "L3", type="string")},
    },
    "skill": {
        "title": "Skill", "layers": ["A"], "prefix": "SK",
        "required": {"skill_id": F("skill_id", "L3", type="string"),
                     "contract_version": F("contract_version", "L3", type="string")},
        "optional": {"skill_trigger": F("skill_trigger", "L3", type="string")},
    },
    "capability": {
        "title": "能力", "layers": ["A"], "prefix": "NL",
        "required": {"source_standard_id": F("source_standard_id", "L3", type="string")},
        "optional": {"capability_scope": F("capability_scope", "L3", type="string")},
    },
    "template": {
        "title": "模板", "layers": ["A"], "prefix": "",
        "required": {"template_of": F("template_of", "L3", type="string")},
        "optional": {"source_standard_id": F("source_standard_id", "L3", type="string"),
                     "source_standard_title": F("source_standard_title", "L3", type="string"),
                     "source_standard_ref": F("source_standard_ref", "L3", type="string")},
    },
    "registry": {
        "title": "注册表", "layers": ["A", "K"], "prefix": "",
        "required": {"registry_scope": F("registry_scope", "L3", type="string")},
        "optional": {"registry_count": F("registry_count", "L3", type="integer")},
    },
    "nav": {
        "title": "导航", "layers": list(LAYERS.keys()), "prefix": "",
        "required": {"nav_scope": F("nav_scope", "L3", type="string")},
        "optional": {},
    },
    "report": {
        "title": "报告", "layers": ["K"], "prefix": "",
        "required": {"report_type": F("report_type", "L3", type="string")},
        "optional": {"report_target": F("report_target", "L3", type="string"),
                     "report_period": F("report_period", "L3", type="string")},
    },
    "log": {
        "title": "日志", "layers": ["K"], "prefix": "",
        "required": {"log_type": F("log_type", "L3", type="string")},
        "optional": {"run_id": F("run_id", "L3", type="string")},
    },
    "item": {
        "title": "事项", "layers": ["K"], "prefix": "SX",
        "required": {"item_type": F("item_type", "L3", type="string"),
                     "state": F("state", "L3", ref="state")},
        "optional": {"parent_ref": F("parent_ref", "L3", type="string"),
                     "framework_refs": F("framework_refs", "L3", type="array", items={"type": "string"}),
                     "child_refs": F("child_refs", "L3", type="array", items={"type": "string"}),
                     "related_refs": F("related_refs", "L3", type="array", items={"type": "string"})},
    },
    "framework": {
        "title": "框架", "layers": ["K"], "prefix": "SX",
        "required": {"framework_goal": F("framework_goal", "L3", type="string")},
        "optional": {"framework_refs": F("framework_refs", "L3", type="array", items={"type": "string"}),
                     "child_refs": F("child_refs", "L3", type="array", items={"type": "string"})},
    },
    "comm_record": {
        "title": "沟通记录", "layers": ["K"], "prefix": "",
        "required": {"item_ref": F("item_ref", "L3", type="string")},
        "optional": {"session_ref": F("session_ref", "L3", type="string"),
                     "turn_ref": F("turn_ref", "L3", type="string")},
    },
    "asset": {
        "title": "素材", "layers": ["K"], "prefix": "",
        "required": {"resource_kind": F("resource_kind", "L3", type="string"),
                     "asset_category": F("asset_category", "L3", ref="asset_category"),
                     "asset_file": F("asset_file", "L3", type="string")},
        "optional": {"viewbox": F("viewbox", "L3", type="string"),
                     "group_count": F("group_count", "L3", type="integer"),
                     "text_count": F("text_count", "L3", type="integer"),
                     "editable": F("editable", "L3", type="boolean"),
                     "cover": F("cover", "L3", type="string"),
                     "source_file": F("source_file", "L3", type="string"),
                     "embedded_image_count": F("embedded_image_count", "L3", type="integer")},
    },
    "input_item": {
        "title": "输入内容", "layers": ["K"], "prefix": "SR",
        "required": {"input_type": F("input_type", "L3", ref="input_type"),
                     "input_classification": F("input_classification", "L3", type="string")},
        "optional": {"source_batch": F("source_batch", "L3", type="string"),
                     "source_layer": F("source_layer", "L3", type="string"),
                     "original_filename": F("original_filename", "L3", type="string"),
                     "original_path": F("original_path", "L3", type="string"),
                     "source_format": F("source_format", "L3", type="string"),
                     "target_sx": F("target_sx", "L3", type="string"),
                     "candidate_sx": F("candidate_sx", "L3", type="string"),
                     "classification_confidence": F("classification_confidence", "L3", type="string"),
                     "classification_basis": F("classification_basis", "L3", type="string")},
    },
    "session_archive": {
        "title": "会话存档", "layers": ["K"], "prefix": "",
        "required": {
            "commander": F("commander", "L3", type="string"),
            "parent_standard": F("parent_standard", "L3", type="string"),
            "schema_version": F("schema_version", "L3", type="string"),
            "extractor": F("extractor", "L3", type="string"),
            "source": F("source", "L3", enum=["codex-jsonl", "workbuddy-jsonl", "qclaw-jsonl"]),
            "format": F("format", "L3", enum=["Codex", "WorkBuddy", "QClaw"]),
            "session_id": F("session_id", "L3", type="string"),
            "source_thread_id": F("source_thread_id", "L3", type="string"),
            "source_confidence": F("source_confidence", "L3", enum=["verified-main-thread", "unverified"]),
            "originator": F("originator", "L3", type="string"),
            "ai_tool": F("ai_tool", "L3", type="string"),
            "source_jsonl_path": F("source_jsonl_path", "L3", type="string"),
            "message_timezone": F("message_timezone", "L3", type="string"),
            "archive_date": F("archive_date", "L3", type="string"),
            "message_count": F("message_count", "L3", type="integer"),
            "archive_generated_at": F("archive_generated_at", "L3", type="string"),
            "last_byte_offset": F("last_byte_offset", "L3", type="integer"),
            "content_hash": F("content_hash", "L3", type="string"),
            "archive_complete": F("archive_complete", "L3", type="boolean"),
        },
        "optional": {
            "session_source": F("session_source", "L3", type="string"),
            "archive_date_basis": F("archive_date_basis", "L3", type="string"),
            "original_create_time": F("original_create_time", "L3", type="string"),
            "export_time": F("export_time", "L3", type="string"),
            "user_count": F("user_count", "L3", type="integer"),
            "assistant_count": F("assistant_count", "L3", type="integer"),
            "tool_call_count": F("tool_call_count", "L3", type="integer"),
            "excluded_technical_count": F("excluded_technical_count", "L3", type="integer"),
            "scope": F("scope", "L3", type="string"),
        },
    },
    "memory": {
        "title": "记忆", "layers": ["K"], "prefix": "JY",
        "required": {"importance": F("importance", "L3", ref="importance"),
                     "confidence": F("confidence", "L3", ref="confidence")},
        "optional": {"source_topic": F("source_topic", "L3", type="string"),
                     "source_session": F("source_session", "L3", type="string"),
                     "session_ref": F("session_ref", "L3", type="string")},
    },
    "run_record": {
        "title": "运行记录", "layers": ["K"], "prefix": "YX",
        "required": {"run_id": F("run_id", "L3", type="string"),
                     "record_type": F("record_type", "L3", ref="record_type")},
        "optional": {"operation": F("operation", "L3", type="string"),
                     "target": F("target", "L3", type="string"),
                     "agent": F("agent", "L3", type="string"),
                     "run_result": F("run_result", "L3", type="string"),
                     "recurrence_count": F("recurrence_count", "L3", type="integer")},
    },
    "mail_record": {
        "title": "邮件记录", "layers": ["K"], "prefix": "YJ",
        "required": {"mail_id": F("mail_id", "L3", type="string"),
                     "mail_direction": F("mail_direction", "L3", ref="mail_direction"),
                     "mail_state": F("mail_state", "L3", ref="mail_state")},
        "optional": {"mail_from": F("mail_from", "L3", type="string"),
                     "mail_to": F("mail_to", "L3", type="string"),
                     "mail_subject": F("mail_subject", "L3", type="string"),
                     "mail_message_id": F("mail_message_id", "L3", type="string"),
                     "mail_has_attachments": F("mail_has_attachments", "L3", type="boolean"),
                     "mail_source_path": F("mail_source_path", "L3", type="string"),
                     "mail_thread_id": F("mail_thread_id", "L3", type="string")},
    },
    "config": {
        "title": "配置", "layers": ["K"], "prefix": "JC",
        "required": {"config_scope": F("config_scope", "L3", type="string")},
        "optional": {"agent": F("agent", "L3", type="string"),
                     "last_sync": F("last_sync", "L3", type="string"),
                     "processed_ids": F("processed_ids", "L3", type="array", items={"type": "string"}),
                     "last_message_id": F("last_message_id", "L3", type="string"),
                     "pending_reminders": F("pending_reminders", "L3", type="array", items={"type": "string"})},
    },
    "release": {
        "title": "发布", "layers": ["K"], "prefix": "L",
        "required": {"release_version": F("release_version", "L3", type="string"),
                     "target_client": F("target_client", "L3", type="string")},
        "optional": {"release_channel": F("release_channel", "L3", type="string"),
                     "manifest_ref": F("manifest_ref", "L3", type="string")},
    },
}


VOCAB = {
    "kind": {
        "title": "对象类型",
        "values": list(KIND_FIELDS.keys()),
        "labels": {k: v["title"] for k, v in KIND_FIELDS.items()},
        "aliases": {},
    },
    "layer": {
        "title": "归属层",
        "values": list(LAYERS.keys()),
        "labels": LAYERS,
        "aliases": LAYER_ALIASES,
    },
    "status": {
        "title": "对象生命周期",
        "values": ["draft", "review", "active", "deprecated", "archived", "terminated"],
        "labels": {"draft": "起草中", "review": "评审中", "active": "生效",
                   "deprecated": "已弃用", "archived": "已归档", "terminated": "已终止"},
        "aliases": {
            "current": {"status": "active"},
            "stable": {"status": "active"},
            "现行": {"status": "active"},
            "accepted": {"status": "active"},
            "resolved": {"status": "active"},
            "已存档": {"status": "archived"},
            "absorbed": {"status": "archived"},
            "草案": {"status": "draft"},
            "草稿": {"status": "draft"},
            "proposed": {"status": "review"},
            "candidate": {"status": "review", "stage": "incubation"},
            "passed": {"status": "active", "result": "passed"},
            "评审通过（待主人授权）": {"status": "review", "result": "passed"},
            "待主人审核": {"status": "review"},
            "待主人裁定": {"status": "review"},
            "待审阅": {"status": "review"},
            "进行中": {"state": "in_progress"},
            "in_progress": {"state": "in_progress"},
            "评估中": {"state": "in_progress"},
            "testing": {"state": "testing"},
            "待归类": {"state": "unclassified"},
            "已归类": {"state": "classified"},
            "unread": {"mail_state": "unread"},
            "sent": {"mail_state": "sent"},
            "received": {"mail_state": "received"},
            "completed": {"state": "done"},
            "已完成": {"state": "done"},
            "closed": {"state": "done"},
            "open": {"state": "open"},
            "pending": {"state": "pending"},
            "paused": {"state": "paused"},
            "cancelled": {"status": "terminated"},
            "abolished": {"status": "terminated"},
            "素材库": {"status": "active"},
            "已终止": {"status": "terminated"},
            "retired": {"status": "terminated"},
            "待审核": {"status": "review"},
            "待评估": {"status": "review"},
            "待填": {"status": "draft"},
            "设计定稿（待主人批准）": {"status": "review"},
            "共识已达成": {"status": "review"},
            "孵化中（待同步服务端）": {"status": "review", "stage": "incubation"},
            "孵化中（v3 待同步服务端）": {"status": "review", "stage": "incubation"},
            "孵化中（v3.2 待同步服务端）": {"status": "review", "stage": "incubation"},
            "孵化中（v3.3 待同步服务端）": {"status": "review", "stage": "incubation"},
            "upgraded": {"status": "active"},
            "success": {"status": "active", "result": "passed"},
            "已暂停": {"state": "paused"},
            "待处理": {"state": "pending"},
            "待执行": {"state": "pending"},
            "待分析": {"state": "pending"},
            "待办": {"state": "pending"},
            "complete": {"state": "done"},
            "已执行": {"state": "done"},
            "fixed": {"state": "done"},
            "read": {"mail_state": "read"},
            "open（Windows 侧未复现）": {"state": "open"},
        },
    },
    "state": {
        "title": "域内进展态",
        "values": ["pending", "in_progress", "paused", "blocked", "done", "terminated",
                   "queued", "running", "succeeded", "failed", "skipped",
                   "unread", "read", "replied",
                   "unclassified", "classified", "mapped", "discarded",
                   "open", "closed", "testing"],
        "labels": {"pending": "待处理", "in_progress": "进行中", "paused": "已暂停",
                   "blocked": "受阻", "done": "已完成", "terminated": "已终止"},
        "aliases": {},
    },
    "result": {
        "title": "判定结论",
        "values": ["passed", "failed", "partial", "pending", "not_applicable"],
        "labels": {"passed": "通过", "failed": "未通过", "partial": "部分通过",
                   "pending": "待判定", "not_applicable": "不适用"},
        "aliases": {"success": {"result": "passed"}},
    },
    "relation-type": {
        "title": "关系类型",
        "values": ["derives-from", "generated-by", "attributed-to", "depends-on", "part-of",
                   "contains", "implements", "instance-of", "template-of", "supersedes",
                   "superseded-by", "relates-to", "references", "source-of", "documents",
                   "blocks", "blocked-by", "supplies", "supplied-by", "reuses", "reused-by",
                   "conflicts-with", "duplicates"],
        "labels": {"depends-on": "依赖", "supersedes": "取代", "part-of": "属于",
                   "contains": "包含", "template-of": "模板母体", "derives-from": "派生自",
                   "generated-by": "生成自", "attributed-to": "归属", "implements": "实现",
                   "instance-of": "实例化于", "relates-to": "相关", "references": "引用",
                   "source-of": "来源", "documents": "记载", "blocks": "阻塞",
                   "blocked-by": "被阻塞", "supplies": "供给", "supplied-by": "被供给",
                   "reuses": "复用", "reused-by": "被复用", "conflicts-with": "冲突",
                   "duplicates": "重复"},
        "aliases": {
            "depends_on": {"relation-type": "depends-on"},
            "depended_by": {"relation-type": "depends-on", "reverse": True},
            "related_standards": {"relation-type": "relates-to"},
            "related_skill": {"relation-type": "relates-to"},
            "related_topic": {"relation-type": "relates-to"},
            "related_matter": {"relation-type": "relates-to"},
            "related_refs": {"relation-type": "relates-to"},
            "supersedes": {"relation-type": "supersedes"},
            "parent_ref": {"relation-type": "part-of"},
            "parent_standard": {"relation-type": "depends-on"},
        },
    },
    "data_class": {
        "title": "数据分级",
        "values": ["public", "internal", "business", "sensitive", "secret"],
        "labels": {"public": "公开", "internal": "内部", "business": "业务",
                   "sensitive": "敏感", "secret": "机密"},
        "aliases": {"program": {"data_class": "internal"},
                    "server_only": {"data_class": "internal", "publish_scope": "server_only"},
                    "mixed": {"data_class": None, "manual_review": True}},
    },
    "retrieval": {
        "title": "检索准入",
        "values": ["preferred", "allowed", "discouraged", "excluded"],
        "labels": {"preferred": "首选依据", "allowed": "可读（默认）",
                   "discouraged": "不推荐读", "excluded": "禁止默认读取"},
        "aliases": {},
    },
    "publish_scope": {
        "title": "发布范围",
        "values": ["server_only", "client", "both"],
        "labels": {"server_only": "服务端独有，不随 A 层发布",
                   "client": "仅客户端本地",
                   "both": "随 A 层分发（默认）"},
        "aliases": {},
    },
    "std_scope": {
        "title": "标准范围",
        "values": ["global", "local"],
        "labels": {"global": "通用标准（A 层）", "local": "事项本地标准（K 层）"},
        "aliases": {"通用": {"std_scope": "global"}, "本地": {"std_scope": "local"},
                    "本地化": {"std_scope": "local"}},
    },
    "importance": {
        "title": "重要度",
        "values": ["core", "high", "medium", "low"],
        "labels": {"core": "核心", "high": "高", "medium": "中", "low": "低"},
        "aliases": {"critical": {"importance": "core"}, "🔴": {"importance": "core"},
                    "🔴 高": {"importance": "core"}, "高": {"importance": "high"},
                    "high": {"importance": "high"}, "中": {"importance": "medium"},
                    "medium": {"importance": "medium"}, "🟡": {"importance": "medium"}},
    },
    "confidence": {
        "title": "可信度",
        "values": ["verified", "likely", "unverified"],
        "labels": {"verified": "已核验", "likely": "较可信", "unverified": "未核验"},
        "aliases": {"high": {"confidence": "verified"}, "medium": {"confidence": "likely"},
                    "_numeric": {"rule": ">=90 verified; 70-89 likely; <70 unverified"}},
    },
    "constraint": {
        "title": "约束力",
        "values": ["highest", "high", "medium", "low"],
        "labels": {"highest": "最高", "high": "高", "medium": "中", "low": "低"},
        "aliases": {"最高": {"constraint": "highest"}, "高": {"constraint": "high"},
                    "中": {"constraint": "medium"}, "低": {"constraint": "low"},
                    "建议": {"constraint": "low"},
                    "最高 — 所有 Agent/Skill/标准 MUST 遵守": {"constraint": "highest"}},
    },
    "stage": {
        "title": "阶段",
        "values": ["proposal", "draft", "design", "development", "verification", "release",
                   "evolution", "incubation", "archive"],
        "labels": {"incubation": "孵化中", "proposal": "提案", "design": "设计",
                   "development": "开发", "verification": "验证", "release": "发布",
                   "evolution": "演进", "archive": "归档"},
        "aliases": {},
    },
    "cycle": {
        "title": "周期类型",
        "values": ["once", "periodic", "longterm"],
        "labels": {"once": "一次性", "periodic": "定期", "longterm": "长期"},
        "aliases": {},
    },
    "input_type": {
        "title": "输入类型",
        "values": ["manual", "collected", "pushed", "perceived", "returned", "collaborative"],
        "labels": {"manual": "人工录入", "collected": "采集", "pushed": "系统推送",
                   "perceived": "感知", "returned": "回流", "collaborative": "协作"},
        "aliases": {"人工录入": {"input_type": "manual"}},
    },
    "mail_direction": {
        "title": "邮件方向",
        "values": ["inbound", "outbound", "trash"],
        "labels": {"inbound": "收件", "outbound": "发件", "trash": "回收"},
        "aliases": {},
    },
    "mail_state": {
        "title": "邮件状态",
        "values": ["unread", "read", "replied", "sent", "received", "draft", "trashed"],
        "labels": {"unread": "未读", "read": "已读", "replied": "已回复", "sent": "已发送",
                   "received": "已接收", "draft": "草稿", "trashed": "已删除"},
        "aliases": {},
    },
    "record_type": {
        "title": "运行记录类型",
        "values": ["execution", "operation", "obstacle", "evaluation", "review",
                   "release", "version", "snapshot"],
        "labels": {"execution": "执行日志", "operation": "操作日志", "obstacle": "障碍记录",
                   "evaluation": "评估报告", "review": "评审报告", "release": "发布记录",
                   "version": "版本记录", "snapshot": "历史快照"},
        "aliases": {"障碍": {"record_type": "obstacle"}, "执行日志": {"record_type": "execution"},
                    "操作日志": {"record_type": "operation"},
                    "版本发布与升级记录": {"record_type": "release"}},
    },
    "asset_category": {
        "title": "素材分类",
        "values": ["pathway", "arrow", "cell-element", "cell", "molecule", "tissue",
                   "protein", "receptor-ligand", "channel"],
        "labels": {"pathway": "细胞分子通路素材", "arrow": "箭头素材", "cell-element": "细胞元素素材",
                   "cell": "各种细胞素材", "molecule": "分子素材", "tissue": "人体组织素材",
                   "protein": "蛋白素材", "receptor-ligand": "受体-配体素材", "channel": "通道素材"},
        "aliases": {"1、细胞分子通路素材": {"asset_category": "pathway"},
                    "2、箭头素材": {"asset_category": "arrow"},
                    "3、细胞元素素材": {"asset_category": "cell-element"},
                    "4、各种细胞素材": {"asset_category": "cell"},
                    "5、分子素材": {"asset_category": "molecule"},
                    "6、人体组织素材": {"asset_category": "tissue"},
                    "7、蛋白素材": {"asset_category": "protein"},
                    "8、受体-配体素材": {"asset_category": "receptor-ligand"},
                    "9、通道素材": {"asset_category": "channel"}},
    },
}


def _fmt_spec(f):
    if "ref" in f:
        return "词表 `%s`" % f["ref"]
    if "const" in f:
        return "固定 `%s`" % f["const"]
    if "enum" in f:
        return "、".join("`%s`" % x for x in f["enum"])
    if "pattern" in f:
        return "正则 `%s`" % f["pattern"].replace("\\", "")
    if "maxLength" in f:
        return "<=%d 字符" % f["maxLength"]
    if f.get("type") == "array":
        return "数组"
    if f.get("type") == "object":
        return "映射"
    return f.get("type", "")


def _spec_to_schema(spec):
    """字段 spec -> JSON Schema 片段（自包含：词表内联为 enum）。"""
    out = {}
    if "ref" in spec:
        scheme = spec["ref"]
        out["enum"] = list(VOCAB[scheme]["values"])
        out["title"] = VOCAB[scheme]["title"]
        return out
    if "$vocab" in spec:
        out["enum"] = list(VOCAB[spec["$vocab"]]["values"])
        return out
    if "const" in spec:
        out["const"] = spec["const"]
        return out
    if "enum" in spec:
        out["enum"] = list(spec["enum"])
    if "type" in spec:
        out["type"] = spec["type"]
    if "pattern" in spec:
        out["pattern"] = spec["pattern"]
    if "maxLength" in spec:
        out["maxLength"] = spec["maxLength"]
    if "minItems" in spec:
        out["minItems"] = spec["minItems"]
    if "maxItems" in spec:
        out["maxItems"] = spec["maxItems"]
    if "items" in spec:
        items = dict(spec["items"])
        props = items.get("properties")
        if props:
            items["properties"] = {k: _spec_to_schema(v) for k, v in props.items()}
        out["items"] = items
        out.setdefault("type", "array")
    if "properties" in spec:
        out["properties"] = {k: dict(v) for k, v in spec["properties"].items()}
        out.setdefault("type", "object")
    if spec.get("note"):
        out["description"] = spec["note"]
    if spec.get("obsidian"):
        out["x-obsidian-type"] = spec["obsidian"]
    if spec.get("tier"):
        out["x-tier"] = spec["tier"]
    return out


def build_envelope_schema():
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "$id": "logan/envelope/v1",
        "title": "Logan 信封 schema（参考产物；kind schema 为自包含生成物）",
        "type": "object",
        "required": [f["name"] for f in FIELDS if f.get("required")],
        "properties": {f["name"]: _spec_to_schema(f) for f in FIELDS},
        "x-apiVersion": API_VERSION,
    }


def build_kind_schema(kind):
    kd = KIND_FIELDS[kind]
    props = {f["name"]: _spec_to_schema(f) for f in FIELDS}
    required = [f["name"] for f in FIELDS if f.get("required")]
    for name, spec in kd["required"].items():
        props[name] = _spec_to_schema(spec)
        if name not in required:
            required.append(name)
    for name, spec in kd["optional"].items():
        if name not in props:
            props[name] = _spec_to_schema(spec)
    props["kind"] = {"const": kind}
    props["profile"] = {"type": "string", "pattern": PROFILE_PATTERN}
    schema = {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "$id": "logan/kinds/%s/v1" % kind,
        "title": "Logan kind schema: %s (%s)" % (kind, kd["title"]),
        "type": "object",
        "required": required,
        "properties": props,
        "allOf": [
            {
                "if": {"properties": {"retrieval": {"const": "excluded"}}, "required": ["retrieval"]},
                "then": {"anyOf": [{"required": ["superseded_by"]}, {"required": ["retrieval_note"]}]},
            },
            {
                "if": {"properties": {"project_scope": {"const": "project"}}, "required": ["project_scope"]},
                "then": {
                    "required": ["project_ids", "cross_project_access"],
                    "properties": {
                        "project_ids": {"type": "array", "items": {"type": "string"}, "minItems": 1, "maxItems": 1},
                        "cross_project_access": {"const": "deny"},
                    },
                },
            },
            {
                "if": {"properties": {"project_scope": {"const": "shared"}}, "required": ["project_scope"]},
                "then": {
                    "required": ["project_ids", "cross_project_access"],
                    "properties": {
                        "project_ids": {"type": "array", "items": {"type": "string"}, "minItems": 2},
                        "cross_project_access": {"const": "explicit-only"},
                    },
                },
            },
            {
                "if": {"properties": {"project_scope": {"const": "global"}}, "required": ["project_scope"]},
                "then": {"properties": {"cross_project_access": {"const": "allow"}}},
            },
        ],
        "unevaluatedProperties": False,
    }
    if kind == "standard":
        schema["allOf"].extend([
            {
                "if": {"properties": {"layer": {"const": "A"}}, "required": ["layer", "std_scope"]},
                "then": {"properties": {"std_scope": {"const": "global"}}},
            },
            {
                "if": {"properties": {"layer": {"const": "K"}}, "required": ["layer"]},
                "then": {
                    "required": ["std_scope", "owner_item", "project_scope", "project_ids", "cross_project_access"],
                    "properties": {
                        "std_scope": {"const": "local"},
                        "owner_item": {"type": "string"},
                        "project_scope": {"const": "project"},
                        "project_ids": {"type": "array", "items": {"type": "string"}, "minItems": 1, "maxItems": 1},
                        "cross_project_access": {"const": "deny"},
                    },
                },
            },
        ])
    return schema


def build_vocab_schema(scheme):
    v = VOCAB[scheme]
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "$id": "logan/vocab/%s/v1" % scheme,
        "title": "Logan 词表: %s (%s)" % (scheme, v["title"]),
        "type": "string",
        "enum": list(v["values"]),
        "x-prefLabels": dict(v.get("labels", {})),
        "x-aliases": dict(v.get("aliases", {})),
    }


def build_registry_snapshot():
    return {
        "apiVersion": API_VERSION,
        "generatedBy": "scripts/build-artifacts.py",
        "layers": LAYERS,
        "fields": FIELDS,
        "kinds": {k: {"title": v["title"], "layers": v["layers"], "prefix": v["prefix"],
                      "required": sorted(v["required"].keys()),
                      "optional": sorted(v["optional"].keys())} for k, v in KIND_FIELDS.items()},
        "vocabularies": {k: {"values": v["values"], "labels": v.get("labels", {}),
                             "aliases": v.get("aliases", {})} for k, v in VOCAB.items()},
    }


def render_registry_md():
    from datetime import datetime as _dt
    ts = _dt.now().strftime("%Y-%m-%dT%H:%M:%S")
    L = []
    L.append("---")
    L.append('apiVersion: "logan/v1"')
    L.append('kind: "registry"')
    L.append('profile: "logan/registry@1.0.0"')
    L.append('title: "BZ223-字段登记表"')
    L.append('id: "bz223-field-registry"')
    L.append('status: "active"')
    L.append('version: "1.0.0"')
    L.append('created: "%s"' % ts)
    L.append('updated: "%s"' % ts)
    L.append('creator: "logan-codex-260704"')
    L.append('owner: "主人"')
    L.append('layer: "A"')
    L.append('data_class: "internal"')
    L.append('registry_scope: "BZ223 字段与词表登记"')
    L.append('description: "由 build-artifacts.py 自动生成，禁止手工编辑。"')
    L.append("---")
    L.append("")
    L.append("# BZ223-字段登记表（生成物）")
    L.append("")
    L.append("> 本表由 `scripts/build-artifacts.py` 从 `scripts/logan_registry.py` 生成，禁止手工编辑。")
    L.append("")
    L.append("## 一、L1 保留字段")
    L.append("")
    L.append("| 字段 | 类型 | 必填 | 取值/格式 | Obsidian 类型 | 说明 |")
    L.append("|---|---|---|---|---|---|")
    for f in FIELDS:
        if f["tier"] == "L1":
            L.append("| `%s` | %s | %s | %s | %s | %s |" % (
                f["name"], f.get("type", f.get("ref", "-")), "是" if f.get("required") else "",
                _fmt_spec(f), f.get("obsidian", ""), f.get("note", "")))
    L.append("")
    L.append("## 二、L2 全局登记字段")
    L.append("")
    L.append("| 字段 | 类型 | 取值/格式 | 说明 |")
    L.append("|---|---|---|---|")
    for f in FIELDS:
        if f["tier"] == "L2":
            L.append("| `%s` | %s | %s | %s |" % (
                f["name"], f.get("type", f.get("ref", "-")), _fmt_spec(f), f.get("note", "")))
    L.append("")
    L.append("## 三、kind 专用字段（L3）")
    L.append("")
    for kind, kd in KIND_FIELDS.items():
        L.append("### %s（%s）" % (kind, kd["title"]))
        L.append("")
        L.append("- 归属层：%s" % "、".join(kd["layers"]))
        L.append("- 编号前缀：%s" % (kd["prefix"] or "—"))
        L.append("- 必填：%s" % ("、".join("`%s`" % x for x in sorted(kd["required"])) or "—"))
        L.append("- 可选：%s" % ("、".join("`%s`" % x for x in sorted(kd["optional"])) or "—"))
        L.append("")
    L.append("## 四、受控词表")
    L.append("")
    for scheme, v in VOCAB.items():
        L.append("### %s（%s）" % (scheme, v["title"]))
        L.append("")
        L.append("- canonical：%s" % "、".join("`%s`" % x for x in v["values"]))
        al = v.get("aliases", {})
        if al:
            L.append("- 历史别名映射：%s" % "；".join(
                "`%s`->%s" % (k, val) for k, val in list(al.items())[:40]))
        L.append("")
    return "\n".join(L) + "\n"
