#!/usr/bin/env python3

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from generate_library_views import main as generate_main  # noqa: E402,F401
from validate_item_container import parse_registry, validate  # noqa: E402


HEADER = "| 资料组 | 资料对象 | 来源 | 内容日期 | 登记时间 | 标签 | 摘要 | 关联文档 | 状态 |"
SEPARATOR = "|---|---|---|---|---|---|---|---|---|"


class ItemContainerTests(unittest.TestCase):
    def make_item(self, root: Path) -> Path:
        item = root / ("SX" + "999-测试事项")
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
        registry = registry_dir / f"{registry_dir.name}.md"
        registry.write_text(
            f"---\ncontainer_profile: \"BZ229-v1\"\n---\n{HEADER}\n{SEPARATOR}\n",
            encoding="utf-8-sig",
        )
        return item

    def test_default_initialization(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_item(Path(tmp))
            result = validate(item, mode="init")
            self.assertTrue(result["ok"], result)
            self.assertEqual(result["default_core_documents"], 4)
            self.assertEqual(result["default_module_directories"], 3)

    def test_valid_container(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_item(Path(tmp))
            group = item / f"{item.name}-70-文件库" / f"{item.name}-261124-需求原文"
            group.mkdir()
            (group / "需求.docx").write_bytes(b"document")
            registry = item / f"{item.name}-50-文件库注册表" / f"{item.name}-50-文件库注册表.md"
            registry.write_text(
                f"---\ncontainer_profile: \"BZ229-v1\"\n---\n{HEADER}\n{SEPARATOR}\n"
                "| 261124-需求原文 | 需求.docx | 产品 | 261124 | 20261124-153045 | #资料类型/需求 | 摘要 | 20/1 | active |\n",
                encoding="utf-8-sig",
            )
            self.assertTrue(validate(item, mode="runtime")["ok"])

    def test_missing_registration_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_item(Path(tmp))
            group = item / f"{item.name}-70-文件库" / f"{item.name}-261124-需求原文"
            group.mkdir()
            (group / "需求.docx").write_bytes(b"document")
            result = validate(item, mode="runtime")
            self.assertFalse(result["ok"])
            self.assertIn(
                "missing_registration:261124-需求原文::需求.docx",
                result["errors"],
            )

    def test_runtime_owner_adjusted_structure_is_not_a_violation(self):
        with tempfile.TemporaryDirectory() as tmp:
            item_name = "SX" + "998-自定义事项"
            item = Path(tmp) / item_name
            item.mkdir()
            (item / "项目入口").mkdir()
            (item / "项目入口" / "主文档.md").write_text("# 自定义结构\n", encoding="utf-8-sig")
            runtime = validate(item, mode="runtime")
            init = validate(item, mode="init")
            self.assertTrue(runtime["ok"], runtime)
            self.assertIn("non_default_or_owner_adjusted_structure_observed", runtime["warnings"])
            self.assertFalse(init["ok"])
            self.assertIn(f"missing_core_document:{item_name}-10-主文档.md", init["errors"])

    def test_owner_exception_allows_legacy_shape(self):
        with tempfile.TemporaryDirectory() as tmp:
            item_name = "SX" + "998-自定义事项"
            item = Path(tmp) / item_name
            item.mkdir()
            (item / f"{item_name}-10-主文档.md").write_text(
                "---\ncontainer_profile: \"custom\"\narchitecture_exception: true\narchitecture_approved_by: \"主人\"\n---\n# 主文档\n",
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

    def test_navigation_generator(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = self.make_item(Path(tmp))
            group = item / f"{item.name}-70-文件库" / f"{item.name}-261124-需求原文"
            group.mkdir()
            (group / "需求.docx").write_bytes(b"document")
            registry = item / f"{item.name}-50-文件库注册表" / f"{item.name}-50-文件库注册表.md"
            registry.write_text(
                f"---\ncontainer_profile: \"BZ229-v1\"\n---\n{HEADER}\n{SEPARATOR}\n"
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
            self.assertTrue((nav_dir / f"{item.name}-60-文件库导航.md").is_file())
            theme = (nav_dir / f"{item.name}-60-按业务主题.md").read_text(encoding="utf-8-sig")
            self.assertIn("充值", theme)
            self.assertIn("自动生成，请勿手工维护", theme)


if __name__ == "__main__":
    unittest.main()
