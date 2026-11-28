#!/usr/bin/env python3
"""一键打包 dai-office-skills 为小白可直接导入的 .zip 包。

产出到 dist/ 目录：
1. 每个 skill 单独一个 <skill-name>.zip（包含 SKILL.md、references/、templates/、examples/，顶层为 <skill-name>/，原生适配 WorkBuddy Zip 导入）
2. 一份全量合集包 dai-office-skills-all.zip（含 README、安装指南、规范、LICENSE 和全部 skills/）
"""
from pathlib import Path
import zipfile

ROOT = Path(__file__).resolve().parent.parent
SKILLS_DIR = ROOT / "skills"
DIST_DIR = ROOT / "dist"


def add_dir_to_zip(zf: zipfile.ZipFile, folder: Path, arc_base: Path):
    count = 0
    for p in sorted(folder.rglob("*")):
        if p.is_file() and p.name not in (".DS_Store", "Thumbs.db"):
            zf.write(p, p.relative_to(arc_base).as_posix())
            count += 1
    return count


def main():
    DIST_DIR.mkdir(parents=True, exist_ok=True)
    skill_dirs = sorted(
        d for d in SKILLS_DIR.iterdir()
        if d.is_dir() and (d / "SKILL.md").exists()
    )
    if not skill_dirs:
        print("未找到任何包含 SKILL.md 的技能目录。")
        return

    for sd in skill_dirs:
        zpath = DIST_DIR / f"{sd.name}.zip"
        with zipfile.ZipFile(zpath, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            n = add_dir_to_zip(zf, sd, SKILLS_DIR)
        print(f"[单包] {zpath.name:<38} ({n} files, {zpath.stat().st_size:,} bytes)")

    all_zip = DIST_DIR / "dai-office-skills-all.zip"
    total_files = 0
    with zipfile.ZipFile(all_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for top_file in ("README.md", "INSTALL-GUIDE.md", "SKILL-SPEC.md", "LICENSE"):
            fp = ROOT / top_file
            if fp.exists():
                zf.write(fp, top_file)
                total_files += 1
        for sd in skill_dirs:
            total_files += add_dir_to_zip(zf, sd, ROOT)
    print(f"[全量] {all_zip.name:<38} ({total_files} files, {all_zip.stat().st_size:,} bytes)")
    print(f"打包完成，共 {len(skill_dirs)} 个办公 Skill，输出目录：{DIST_DIR}")


if __name__ == "__main__":
    main()
