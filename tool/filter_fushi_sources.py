#!/usr/bin/env python3
"""Create, inspect, and verify a pinned, path-filtered snapshot of Fushi sources."""

from __future__ import annotations

import argparse
import io
import json
import os
from pathlib import Path, PurePosixPath
import subprocess
import tarfile
import tempfile


ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "upstream" / "fushi.json"
GENERATED_PARTS = {".dart_tool", "target", "build", "__pycache__"}


def run_git(source: Path, *args: str, capture: bool = False) -> str:
    result = subprocess.run(
        ["git", "-C", str(source), *args],
        check=True,
        stdout=subprocess.PIPE if capture else None,
        text=capture,
    )
    return result.stdout.strip() if capture else ""


def safe_repo_path(value: str) -> PurePosixPath:
    path = PurePosixPath(value)
    if path.is_absolute() or not path.parts or any(p in ("", ".", "..") for p in path.parts):
        raise ValueError(f"unsafe repository path: {value!r}")
    return path


def load_manifest() -> dict:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    if not manifest.get("revision") or len(manifest["revision"]) != 40:
        raise ValueError("upstream/fushi.json must pin a full Git commit")
    paths = [safe_repo_path(value) for value in manifest.get("paths", [])]
    if not paths:
        raise ValueError("upstream/fushi.json has no source paths")
    excluded = [safe_repo_path(value) for value in manifest.get("exclude_paths", [])]
    if len(set(paths)) != len(paths) or len(set(excluded)) != len(excluded):
        raise ValueError("upstream source and exclusion paths must be unique")
    safe_repo_path(manifest["snapshot_root"])
    return manifest


def path_is_excluded(relative: PurePosixPath, excluded: list[PurePosixPath]) -> bool:
    return any(relative == path or path in relative.parents for path in excluded)


def extract_archive(
    archive: bytes,
    destination: Path,
    excluded_paths: list[PurePosixPath] | None = None,
) -> None:
    destination.mkdir(parents=True, exist_ok=True)
    base = destination.resolve()
    excluded = excluded_paths or []
    with tarfile.open(fileobj=io.BytesIO(archive), mode="r:") as bundle:
        for member in bundle.getmembers():
            relative = safe_repo_path(member.name)
            if path_is_excluded(relative, excluded):
                continue
            if GENERATED_PARTS.intersection(relative.parts):
                continue
            target = destination.joinpath(*relative.parts)
            resolved = target.resolve()
            if base not in resolved.parents and resolved != base:
                raise ValueError(f"archive entry escapes staging directory: {member.name}")
            if member.isdir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            if not member.isfile():
                raise ValueError(f"unsupported archive entry type: {member.name}")
            target.parent.mkdir(parents=True, exist_ok=True)
            stream = bundle.extractfile(member)
            if stream is None:
                raise ValueError(f"archive entry has no data: {member.name}")
            target.write_bytes(stream.read())
            target.chmod(member.mode & 0o777)


def prune_excluded_article_vectors(
    destination: Path, excluded_paths: list[PurePosixPath]
) -> None:
    article_inputs = PurePosixPath(
        "native/fushi_web_core/tests/vectors/article/inputs"
    )
    excluded_names = {
        path.name
        for path in excluded_paths
        if article_inputs in path.parents and path.suffix.lower() in {".html", ".htm"}
    }
    if not excluded_names:
        return

    expected_path = destination / "native/fushi_web_core/tests/vectors/article/expected.json"
    if not expected_path.is_file():
        return
    expected = json.loads(expected_path.read_text(encoding="utf-8"))
    cases = expected.get("cases")
    if not isinstance(cases, list):
        raise ValueError("Fushi article expected.json has no cases array")
    expected["cases"] = [
        case
        for case in cases
        if not isinstance(case, dict) or case.get("file") not in excluded_names
    ]
    expected["note"] = (
        "Otoban keeps synthetic article vectors and removes cases whose source HTML "
        "is excluded from the filtered snapshot."
    )
    expected_path.write_text(
        json.dumps(expected, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )


def verify_adapted_mappings(source: Path, manifest: dict) -> None:
    revision = manifest["revision"]
    blob_cache: dict[str, str] = {}
    for mapping in manifest.get("adapted_sources", []):
        source_path = safe_repo_path(mapping["source"])
        safe_repo_path(mapping["destination"])
        spec = f"{revision}:{source_path.as_posix()}"
        run_git(source, "cat-file", "-e", spec)
        symbols = mapping.get("required_symbols", [])
        if symbols:
            text = blob_cache.get(spec)
            if text is None:
                text = run_git(source, "show", spec, capture=True)
                blob_cache[spec] = text
            missing = [symbol for symbol in symbols if symbol not in text]
            if missing:
                raise ValueError(
                    f"missing required upstream symbol(s) in {source_path.as_posix()}: "
                    + ", ".join(missing)
                )


def verify_local_adapted_destinations(root: Path, manifest: dict) -> bool:
    for mapping in manifest.get("adapted_sources", []):
        dest = safe_repo_path(mapping["destination"])
        if not (root / dest).is_file():
            print(f"Missing local adapted destination file: {dest.as_posix()}")
            return False
    return True


def render_snapshot(source: Path, manifest: dict, destination: Path) -> None:
    revision = manifest["revision"]
    excluded = [safe_repo_path(value) for value in manifest.get("exclude_paths", [])]
    run_git(source, "cat-file", "-e", f"{revision}^{{commit}}")
    for value in manifest["paths"]:
        path = safe_repo_path(value)
        run_git(source, "cat-file", "-e", f"{revision}:{path.as_posix()}")
    verify_adapted_mappings(source, manifest)
    archive = subprocess.run(
        ["git", "-C", str(source), "archive", "--format=tar", revision,
         *manifest["paths"]],
        check=True,
        stdout=subprocess.PIPE,
    ).stdout
    extract_archive(archive, destination, excluded)
    prune_excluded_article_vectors(destination, excluded)
    provenance = {
        "repository": manifest["repository"],
        "ref": manifest["ref"],
        "revision": revision,
        "paths": manifest["paths"],
        "exclude_paths": manifest.get("exclude_paths", []),
        "adapted_sources": manifest.get("adapted_sources", []),
        "license_inventory": manifest.get("license_inventory", []),
        "transformations": manifest.get("transformations", []),
    }
    (destination / "otoban-upstream.json").write_text(
        json.dumps(provenance, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )


def export_adapted_sources(source: Path, manifest: dict, destination: Path) -> int:
    revision = manifest["revision"]
    run_git(source, "cat-file", "-e", f"{revision}^{{commit}}")
    verify_adapted_mappings(source, manifest)
    unique_sources = sorted(
        {
            safe_repo_path(mapping["source"]).as_posix()
            for mapping in manifest.get("adapted_sources", [])
        }
    )
    if not unique_sources:
        return 0
    archive = subprocess.run(
        ["git", "-C", str(source), "archive", "--format=tar", revision, *unique_sources],
        check=True,
        stdout=subprocess.PIPE,
    ).stdout
    extract_archive(archive, destination)
    return len(unique_sources)


def file_map(root: Path) -> dict[str, tuple[bytes, int]]:
    return {
        path.relative_to(root).as_posix(): (path.read_bytes(), path.stat().st_mode & 0o777)
        for path in root.rglob("*")
        if path.is_file()
        and not GENERATED_PARTS.intersection(path.relative_to(root).parts)
    }


def generated_directories(root: Path) -> list[Path]:
    found: list[Path] = []
    for current, directories, _files in os.walk(root):
        for name in tuple(directories):
            if name in GENERATED_PARTS:
                found.append(Path(current, name))
                directories.remove(name)
    return found


def move_generated_directories(source: Path, destination: Path) -> list[Path]:
    moved: list[Path] = []
    for path in generated_directories(source):
        relative = path.relative_to(source)
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists():
            raise FileExistsError(f"generated cache conflicts with snapshot: {relative}")
        os.replace(path, target)
        moved.append(relative)
    return moved


def restore_generated_directories(
    source: Path, destination: Path, relative_paths: list[Path]
) -> None:
    for relative in relative_paths:
        source_path = source / relative
        if not source_path.exists():
            continue
        destination_path = destination / relative
        destination_path.parent.mkdir(parents=True, exist_ok=True)
        if destination_path.exists():
            raise FileExistsError(f"cannot restore generated cache over snapshot: {relative}")
        os.replace(source_path, destination_path)


def source_root(value: str | None) -> Path:
    candidate = Path(value).expanduser() if value else ROOT.parent / "Fushi"
    candidate = candidate.resolve()
    if not (candidate / ".git").exists() and not (candidate / ".git").is_file():
        raise FileNotFoundError(f"Fushi Git checkout not found at {candidate}; pass --source")
    return candidate


def sync(source: Path, manifest: dict, check_only: bool) -> bool:
    target = ROOT / safe_repo_path(manifest["snapshot_root"])
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(
        prefix=".otoban-fushi-stage-", dir=target.parent
    ) as temp_name:
        stage_root = Path(temp_name)
        staged = stage_root / "fushi"
        render_snapshot(source, manifest, staged)
        if check_only:
            if not target.exists() or file_map(target) != file_map(staged):
                print("Filtered Fushi snapshot differs from the pinned source.")
                return False
            if not verify_local_adapted_destinations(ROOT, manifest):
                return False
            print(f"Filtered Fushi snapshot matches {manifest['revision']}.")
            return True

        backup = stage_root / "previous"
        cache_stage = stage_root / "generated-cache"
        cache_paths: list[Path] = []
        try:
            if target.exists():
                cache_paths = move_generated_directories(target, cache_stage)
                os.replace(target, backup)
            os.replace(staged, target)
            restore_generated_directories(cache_stage, target, cache_paths)
        except Exception:
            if target.exists() and backup.exists():
                failed = stage_root / "failed-snapshot"
                os.replace(target, failed)
            if backup.exists():
                os.replace(backup, target)
            if cache_paths:
                restore_generated_directories(cache_stage, target, cache_paths)
            raise
        if not verify_local_adapted_destinations(ROOT, manifest):
            return False
        print(f"Wrote filtered Fushi snapshot at {target} from {manifest['revision']}.")
        return True


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("sync", "check", "export-adapted"))
    parser.add_argument("--source", help="local Fushi Git checkout")
    parser.add_argument(
        "--output",
        help="output directory for export-adapted command",
    )
    args = parser.parse_args()
    try:
        manifest = load_manifest()
        source = source_root(args.source)
        if args.command == "export-adapted":
            out = (
                Path(args.output).expanduser().resolve()
                if args.output
                else ROOT / "build" / "fushi_adapted"
            )
            count = export_adapted_sources(source, manifest, out)
            print(f"Exported {count} adapted Fushi source files to {out}.")
            return 0
        return 0 if sync(source, manifest, args.command == "check") else 1
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Fushi source filtering failed: {error}")
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
