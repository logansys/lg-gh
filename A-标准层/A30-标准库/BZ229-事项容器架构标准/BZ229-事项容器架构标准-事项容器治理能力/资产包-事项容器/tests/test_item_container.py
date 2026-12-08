#!/usr/bin/env python3

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from validate_item_container import parse_registry, validate  # noqa: E402


HEADER_V2 = (
    "| 话题文件夹 | 资料对象 | 来源 | 内容日期 | 登记时间 | 标签 | 摘要 | 关联章节 | 状态 |"
)
HEADER_V1 = (
    "| 资料组 | 资料对象 | 来源 | 内容日期 | 登记时间 | 标签 | 摘要 | 关联文档 | 状态 |"
)
SEPARATOR = "|---|---|---|---|---|---|---|---|---|"


class ItemContainerTests(unittest.TestCase):
    def make_v2_item(self, root: Path) -> Path:
        item = root / "SX999-测试事项"
        item.mkdir()
        (item / f"{item.name}-事项工作台.md").write_text(
            "---\n"
            'container_profile: "BZ229-v2"\n'
            "doc_scope: item\n"
            'parent_item: "SX999"\n'
            "---\n"
            f"# {item.name}-事项工作台\n\n"
            "## 3. 关键归纳\n"
            "| 归纳ID | 主题 | 核心结论 | 价值或影响 | 依据 | 状态 |\n"
            "|---|---|---|---|---|---|\n",
            encoding="utf-8-sig",
        )
        (item / f"{item.name}-文件库注册表.md").write_text(
            "---\n"
            'container_profile: "BZ229-v2"\n'
            "---\n"
            f"{HEADER_V2}\n{SEPARATOR}\n",
            encoding="utf-8-sig",
        )
        (item / f"{item.name}-70-文件库").mkdir()
        return item

    def make_legacy_item(self, root: Path) -> Path:
        item = root / "SX998-历史事项"
        item.mkdir()
        for suffix in ("10-主文档.md", "20-需求说明.md", "30-待办任务.md", "40-专属标准.md"):
            (item / f"{item.name}-{suffix}").write_text(
                f"---\ncontainer_profile: \"BZ229-v1\"\n---\n# {item.name}-{suffix}\n",
                encoding="utf-8-sig",
            )
        registry_dir = item / f"{item.name}-50-文件库注册表"
        registry_dir.mkdir()
        (item / f"{item.name}-60-文件库导航表").mkdir()
        (item / f"{item.name}-70-文件库").mkdir()
        (registry_dir / f"{registry_dir.name}.md").write_text(
            f"---\ncontainer_profile: \"BZ229-v1\"\n---\n{HEADER_V1}\n{SEPARATOR}\n",
            encoding="utf-8-sig",
        )
        return item

    def add_topic(
        self,
        item: Path,
        topic_name: str = "261202-话题A",
        with_workbench: bool = True,
    ) -> tuple[Path, Path]:
        topic = item / f"{item.name}-70-文件库" / f"{item.name}-{topic_name}"
        topic.mkdir()
        topic_workbench = topic / f"{topic.name}-话题工作台.md"
        if with_workbench:
            topic_workbench.write_text(
                "---\n"
                'container_profile: "BZ229-v2"\n'
                "doc_scope: topic\n"
                'parent_item: "SX999"\n'
                "topic_id: topic-a\n"
                "---\n"
                f"# {topic.name}-话题工作台\n\n"
                "## 3. 关键归纳\n"
                "| 归纳ID | 主题 | 核心结论 | 价值或影响 | 依据 | 状态 |\n"
                "|---|---|---|---|---|---|\n",
                encoding="utf-8-sig",
            )
        return topic, topic_workbench

    def write_v2_registry(self, item: Path, rows: list[str]) -> None:
        (item / f"{item.name}-文件库注册表.md").write_text(
            "---\n"
            'container_profile: "BZ229-v2"\n'
            "---\n"
            f"{HEADER_V2}\n{SEPARATOR}\n"
            + "\n".join(rows)
            + "\n",
            encoding="utf-8-sig",
        )

    def test_v2_default_initialization(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_v2_item(Path(tmp))
            result = validate(item, mode="init")
            self.assertTrue(result["ok"], result)
            self.assertEqual(result["container_profile"], "BZ229-v2")

    def test_v2_topic_workbench_and_registration(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_v2_item(Path(tmp))
            topic, topic_workbench = self.add_topic(item)
            evidence = topic / "证据.md"
            evidence.write_text("# 证据\n", encoding="utf-8-sig")
            group = topic.name[len(item.name) + 1 :]
            self.write_v2_registry(
                item,
                [
                    f"| {group} | {topic_workbench.name} | 会话 | 261202 | 20261202-215317 | #资料/工作台 | 话题入口 | 事项工作台#任务 | active |",
                    f"| {group} | {evidence.name} | 会话 | 261202 | 20261202-215317 | #资料/证据 | 原始证据 | 事项工作台#任务 | active |",
                ],
            )
            result = validate(item, mode="runtime")
            self.assertTrue(result["ok"], result)
            self.assertEqual(result["topic_directories"], 1)

    def test_v2_topic_requires_workbench(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_v2_item(Path(tmp))
            self.add_topic(item, with_workbench=False)
            result = validate(item, mode="runtime")
            self.assertFalse(result["ok"])
            self.assertTrue(
                any(error.startswith("missing_topic_workbench:") for error in result["errors"]),
                result,
            )

    def test_v2_topic_requires_key_synthesis(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_v2_item(Path(tmp))
            topic, topic_workbench = self.add_topic(item)
            topic_workbench.write_text(
                "---\n"
                'container_profile: "BZ229-v2"\n'
                "doc_scope: topic\n"
                'parent_item: "SX999"\n'
                "topic_id: topic-a\n"
                "---\n"
                f"# {topic.name}-话题工作台\n",
                encoding="utf-8-sig",
            )
            result = validate(item, mode="runtime")
            self.assertFalse(result["ok"])
            self.assertIn(
                f"topic_workbench_missing_key_synthesis:{topic.name}",
                result["errors"],
            )

    def test_v2_rejects_direct_file_in_library(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_v2_item(Path(tmp))
            (item / f"{item.name}-70-文件库" / "散文件.md").write_text(
                "# 不应出现\n", encoding="utf-8-sig"
            )
            result = validate(item, mode="runtime")
            self.assertFalse(result["ok"])
            self.assertIn("library_direct_file_forbidden:散文件.md", result["errors"])

    def test_v2_missing_registration_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_v2_item(Path(tmp))
            topic, _ = self.add_topic(item)
            (topic / "证据.md").write_text("# 证据\n", encoding="utf-8-sig")
            result = validate(item, mode="runtime")
            self.assertFalse(result["ok"])
            self.assertTrue(
                any(error.startswith("missing_registration:") for error in result["errors"]),
                result,
            )

    def test_legacy_v1_remains_valid(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_legacy_item(Path(tmp))
            result = validate(item, mode="runtime")
            self.assertTrue(result["ok"], result)
            self.assertEqual(result["container_profile"], "BZ229-v1")

    def test_owner_exception_allows_custom_shape(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = Path(tmp) / "SX997-自定义事项"
            item.mkdir()
            (item / f"{item.name}-10-主文档.md").write_text(
                "---\n"
                'container_profile: "custom"\n'
                "architecture_exception: true\n"
                'architecture_approved_by: "主人"\n'
                "---\n"
                "# 自定义\n",
                encoding="utf-8-sig",
            )
            result = validate(item, mode="init")
            self.assertTrue(result["ok"], result)
            self.assertIn("owner_authorized_custom_container", result["warnings"])

    def test_registry_parser_reports_header(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "registry.md"
            path.write_text("---\n---\n| 错误的表 |\n", encoding="utf-8-sig")
            rows, errors = parse_registry(path)
            self.assertEqual(rows, [])
            self.assertIn("registry_missing_header", errors)

    def test_legacy_navigation_generator(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_legacy_item(Path(tmp))
            group = item / f"{item.name}-70-文件库" / f"{item.name}-261124-需求原文"
            group.mkdir()
            (group / "需求.docx").write_bytes(b"document")
            registry = (
                item
                / f"{item.name}-50-文件库注册表"
                / f"{item.name}-50-文件库注册表.md"
            )
            registry.write_text(
                f"---\ncontainer_profile: \"BZ229-v1\"\n---\n{HEADER_V1}\n{SEPARATOR}\n"
                "| 261124-需求原文 | 需求.docx | 产品 | 261124 | 20261124-153045 | #资料类型/需求 #业务域/充值 | 摘要 | 20/1 | active |\n",
                encoding="utf-8-sig",
            )
            completed = subprocess.run(
                [
                    sys.executable,
                    str(ROOT / "scripts" / "generate_library_views.py"),
                    "--item-root",
                    str(item),
                ],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            nav_dir = item / f"{item.name}-60-文件库导航表"
            theme = (nav_dir / f"{item.name}-60-按业务主题.md").read_text(
                encoding="utf-8-sig"
            )
            self.assertIn("充值", theme)

    def test_v2_generator_requires_external_output_directory(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_v2_item(Path(tmp))
            topic, topic_workbench = self.add_topic(item)
            group = topic.name[len(item.name) + 1 :]
            self.write_v2_registry(
                item,
                [
                    f"| {group} | {topic_workbench.name} | 会话 | 261202 | 20261202-215317 | #资料类型/工作台 #业务域/充值 | 话题入口 | 事项工作台#任务 | active |",
                ],
            )
            blocked = subprocess.run(
                [
                    sys.executable,
                    str(ROOT / "scripts" / "generate_library_views.py"),
                    "--item-root",
                    str(item),
                ],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertNotEqual(blocked.returncode, 0)
            self.assertIn("--output-dir", blocked.stderr)
            out = Path(tmp) / "external-view"
            completed = subprocess.run(
                [
                    sys.executable,
                    str(ROOT / "scripts" / "generate_library_views.py"),
                    "--item-root",
                    str(item),
                    "--output-dir",
                    str(out),
                ],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            self.assertTrue((out / f"{item.name}-60-按业务主题.md").is_file())


if __name__ == "__main__":
    unittest.main()
