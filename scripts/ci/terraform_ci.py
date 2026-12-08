#!/usr/bin/env python3
"""Terraform CI: exact provider pins, changed modules, and reproducible lock files.

Requires python-hcl2==8.2.0. Does not run plan/apply or use cloud credentials.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

import hcl2
from hcl2.utils import SerializationOptions

HCL_OPTIONS = SerializationOptions(with_comments=False, explicit_blocks=False, strip_string_quotes=True)

EXACT = re.compile(r"(?:=\s*)?(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?)")
PLATFORMS = ("linux_amd64", "linux_arm64", "darwin_amd64", "darwin_arm64")
AWS = Path("terraform/aws/modules")


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def tf_files(directory):
    return sorted([*directory.glob("*.tf"), *directory.glob("*.tf.json")])


def module_dirs(root=Path("terraform")):
    return sorted({p.parent for p in root.rglob("*.tf*")
                   if p.name.endswith((".tf", ".tf.json"))
                   and not {".terraform", ".terragrunt-cache", ".git"}.intersection(p.parts)})


def source_address(source, local):
    source = source or f"hashicorp/{local}"
    return "registry.terraform.io/" + source if source.count("/") == 1 else source


def requirements(directory):
    declared, used = {}, set()
    for path in tf_files(directory):
        with path.open() as stream:
            doc = json.load(stream) if path.name.endswith(".json") else hcl2.load(stream, serialization_options=HCL_OPTIONS)
        # Normalize Terraform JSON syntax to the block lists returned by python-hcl2.
        def blocks(key):
            value = doc.get(key, [])
            return [value] if isinstance(value, dict) else value
        for block in blocks("terraform"):
            reqs = block.get("required_providers", [])
            if isinstance(reqs, dict):
                reqs = [reqs]
            for req in reqs:
                for local, value in req.items():
                    if not isinstance(value, dict):
                        value = {"version": value}
                    if local in declared:
                        raise ValueError(f"{directory}: duplicate provider requirement {local}")
                    declared[local] = (source_address(value.get("source"), local), value.get("version", ""))
        for kind in ("resource", "data"):
            for block in blocks(kind):
                for resource_type, instances in block.items():
                    for config in instances.values():
                        provider = config.get("provider", "")
                        if provider:
                            used.add(provider.removeprefix("${").removesuffix("}").split(".")[0])
                        else:
                            used.add(resource_type.split("_")[0])
        for block in blocks("provider"):
            used.update(block)
    return declared, used - {"terraform"}  # terraform_data/terraform_remote_state are built in.


def check_pins(directory, resolved=False):
    declared, used = requirements(directory)
    errors, pins = [], {}
    for local in sorted(used - declared.keys()):
        errors.append(f"{directory}: {local} is used without an explicit required_providers pin")
    for local, (source, version) in declared.items():
        if source.startswith("terraform.io/builtin/"):
            continue
        match = EXACT.fullmatch(version) if isinstance(version, str) else None
        if not match:
            errors.append(f"{directory}: {local} must use an exact version (e.g. '= 1.2.3'), got {version!r}")
        elif source in pins and pins[source] != match[1]:
            errors.append(f"{directory}: conflicting pins for {source}")
        else:
            pins[source] = match[1]
    if resolved:
        manifest = directory / ".terraform/modules/modules.json"
        dependencies = []
        if manifest.exists():
            for module in json.loads(manifest.read_text())["Modules"]:
                if not module.get("Key"):
                    continue
                child = (directory / module["Dir"]).resolve()
                child_reqs, child_used = requirements(child)
                sources = {source for source, _ in child_reqs.values()}
                sources.update(source_address(None, local) for local in child_used - child_reqs.keys())
                dependencies.append((module["Key"], sources))
                # An exact constraint anywhere in the graph fixes the shared selection.
                for source, version in child_reqs.values():
                    match = EXACT.fullmatch(version) if isinstance(version, str) else None
                    if match:
                        if source in pins and pins[source] != match[1]:
                            errors.append(f"{directory}: dependency {module['Key']} conflicts with the pin for {source}")
                        pins[source] = match[1]
            for key, sources in dependencies:
                for source in sorted(sources - pins.keys()):
                    if not source.startswith("terraform.io/builtin/"):
                        errors.append(f"{directory}: dependency {key} uses {source}; add an exact root pin")
    if errors:
        raise ValueError("\n".join(errors))
    return pins


def missing_lock_dirs():
    tracked = set(run("git", "ls-files", "-z", "--", str(AWS), capture_output=True).stdout.split(b"\0"))
    return [directory for directory in module_dirs(AWS)
            if not (directory / ".terraform.lock.hcl").exists()
            or os.fsencode(directory / ".terraform.lock.hcl") not in tracked]


def check_locks(tracked=False):
    errors = []
    for directory in module_dirs(AWS):
        lock = directory / ".terraform.lock.hcl"
        if not lock.is_file():
            errors.append(f"{lock}: missing provider lock file")
            continue
        with lock.open() as stream:
            entries = hcl2.load(stream, serialization_options=HCL_OPTIONS).get("provider", [])
        selected = {source: attrs for entry in entries for source, attrs in entry.items()}
        for source, version in check_pins(directory).items():
            if source not in selected or selected[source].get("version") != version:
                errors.append(f"{lock}: selection for {source} does not match exact pin {version}")
        for source, attrs in selected.items():
            if not attrs.get("hashes"):
                errors.append(f"{lock}: no package checksums for {source}")
    if tracked:
        errors.extend(f"{directory}/.terraform.lock.hcl: not tracked by Git" for directory in missing_lock_dirs())
    if errors:
        raise ValueError("\n".join(errors))
    print("All AWS modules have matching provider lock files" + (" tracked by Git." if tracked else "."))


def changes(base, head):
    paths = run("git", "diff", "--name-only", "-z", f"{base}...{head}", capture_output=True).stdout
    changed = [Path(os.fsdecode(p)) for p in paths.split(b"\0") if p]
    refresh_all = any(str(p).startswith("scripts/ci/terraform") or
                      str(p).startswith(".github/workflows/terraform-") or
                      p.name == ".terraform-docs.yml" for p in changed)
    dirs = set(module_dirs(AWS)) if refresh_all else set(missing_lock_dirs())
    for path in changed:
        if path.parts[0] == "terraform" and path.parent.is_dir() and tf_files(path.parent):
            dirs.add(path.parent)
    return {"directories": [str(p) for p in sorted(dirs)],
            "files": [str(p) for p in changed if p.is_file() and p.name.endswith((".tf", ".tf.json", ".tfvars", ".tfvars.json"))]}


def prune_changed_selections(directory, pins):
    """Drop only obsolete selections; preserve hashes for unchanged versions."""
    lock = directory / ".terraform.lock.hcl"
    if not lock.exists():
        return
    with lock.open() as stream:
        entries = hcl2.load(stream, serialization_options=HCL_OPTIONS).get("provider", [])
    obsolete = set()
    for entry in entries:
        for source, value in entry.items():
            if source not in pins or value["version"] != pins[source]:
                obsolete.add(source)
    text = lock.read_text()
    for source in obsolete:
        pattern = r'^provider "' + re.escape(source) + r'" \{.*?^\}\n?'
        text, count = re.subn(pattern, "", text, flags=re.M | re.S)
        if count != 1:
            raise ValueError(f"{lock}: could not safely remove obsolete selection {source}")
    lock.write_text(text)


def documentation_dirs():
    """Use tracked module sources, never dependencies downloaded under .terraform."""
    tracked = run("git", "ls-files", "-z", "--", str(AWS), capture_output=True).stdout
    directories = {Path(os.fsdecode(path)).parent for path in tracked.split(b"\0")
                   if path and os.fsdecode(path).endswith((".tf", ".tf.json"))}
    return sorted(directory for directory in directories
                  if not {".terraform", ".terragrunt-cache", ".git"}.intersection(directory.parts))


def lock_providers(directory, pins, verified):
    """Fetch signed multi-platform checksums once per provider/version per CI run.

    init validates each module's selections against its full dependency tree. Share
    only verified package hashes; retain that module's own version constraints and
    existing hashes. This does not bypass Terraform's package checksum validation.
    """
    new = sorted(source for source, version in pins.items() if (source, version) not in verified)
    if new:
        run("terraform", f"-chdir={directory}", "providers", "lock",
            *(f"-platform={platform}" for platform in PLATFORMS), *new)
    lock = directory / ".terraform.lock.hcl"
    text = lock.read_text()
    with lock.open() as stream:
        entries = {source: attrs for entry in hcl2.load(stream, serialization_options=HCL_OPTIONS).get("provider", [])
                   for source, attrs in entry.items()}
    for source in new:
        if entries[source]["version"] != pins[source] or not entries[source].get("hashes"):
            raise ValueError(f"{lock}: unexpected selection or missing checksums for {source}")
        verified[(source, pins[source])] = set(entries[source]["hashes"])
    for source, version in pins.items():
        entry = entries[source]
        if entry["version"] != version:
            raise ValueError(f"{lock}: unexpected provider version for {source}")
        hashes = set(entry.get("hashes", [])) | verified[(source, version)]
        if hashes == set(entry.get("hashes", [])):
            continue
        pattern = r'(provider "' + re.escape(source) + r'" \{.*?\bhashes\s*=\s*)\[.*?\]'
        replacement = "[\n" + "".join(f"    {json.dumps(value)},\n" for value in sorted(hashes)) + "  ]"
        text, count = re.subn(pattern, lambda match: match[1] + replacement, text, count=1, flags=re.S)
        if count != 1:
            raise ValueError(f"{lock}: could not update package hashes for {source}")
    if text != lock.read_text():
        lock.write_text(text)


def validate(selection):
    verified = {}
    for file in selection["files"]:
        if file.endswith(".json"):
            json.loads(Path(file).read_text())
        else:
            run("terraform", "fmt", "-check", file)
    for name in selection["directories"]:
        directory = Path(name)
        print(f"::group::{directory}", flush=True)
        if not directory.resolve().is_relative_to(AWS.resolve()):
            # Preserve existing validation coverage without changing GCP provider policy.
            run("terraform", f"-chdir={directory}", "init", "-backend=false", "-input=false", "-no-color")
            run("tflint", f"--chdir={directory}", "--init")
            run("tflint", f"--chdir={directory}", "--format=compact", "--minimum-failure-severity=error")
            run("terraform", f"-chdir={directory}", "validate", "-no-color")
            print("::endgroup::", flush=True)
            continue
        check_pins(directory)
        # Download module code first, then require root pins for transitive providers too.
        # Never use init -upgrade: it would also refresh ranged module dependencies.
        run("terraform", f"-chdir={directory}", "get", "-no-color")
        pins = check_pins(directory, resolved=True)
        prune_changed_selections(directory, pins)
        run("terraform", f"-chdir={directory}", "init", "-backend=false", "-input=false", "-no-color")
        lock_providers(directory, pins, verified)
        run("terraform", f"-chdir={directory}", "init", "-backend=false", "-input=false", "-lockfile=readonly", "-no-color")
        run("tflint", f"--chdir={directory}", "--init")
        run("tflint", f"--chdir={directory}", "--format=compact", "--minimum-failure-severity=error")
        run("terraform", f"-chdir={directory}", "validate", "-no-color")
        print("::endgroup::", flush=True)


def stage(selection, destination):
    candidates = {Path(d) / ".terraform.lock.hcl" for d in selection["directories"] if Path(d).is_relative_to(AWS)}
    candidates.update(AWS.rglob("README.md"))
    destination.mkdir(parents=True, exist_ok=True)
    changed = False
    for path in sorted(candidates):
        if not path.is_file() or {".terraform", ".terragrunt-cache"}.intersection(path.parts):
            continue
        if path.is_symlink() or any(parent.is_symlink() for parent in path.parents):
            raise ValueError(f"Generated path must not be a symlink: {path}")
        previous = subprocess.run(["git", "show", f"HEAD:{path}"], capture_output=True)
        if previous.returncode == 0 and previous.stdout == path.read_bytes():
            continue
        target = destination / path
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, target)
        changed = True
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            output.write(f"changed={str(changed).lower()}\n")
    (destination / "manifest.json").write_text(json.dumps({"head": run("git", "rev-parse", "HEAD", capture_output=True, text=True).stdout.strip()}))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("changes", "check", "locks", "docs", "validate", "stage"))
    parser.add_argument("--tracked", action="store_true", help="Require lock files to be tracked by Git")
    parser.add_argument("--base")
    parser.add_argument("--head", default="HEAD")
    parser.add_argument("--selection", type=Path, default=Path("/tmp/terraform-selection.json"))
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "changes":
            if not args.base:
                parser.error("changes requires --base")
            args.selection.write_text(json.dumps(changes(args.base, args.head)))
        elif args.command == "check":
            errors = []
            dirs = module_dirs(AWS)
            for directory in dirs:
                try:
                    check_pins(directory)
                except ValueError as error:
                    errors.append(str(error))
            if errors:
                raise ValueError("\n".join(errors))
            print(f"All provider requirements in {len(dirs)} AWS modules are exactly pinned.")
        elif args.command == "docs":
            directories = ",".join(str(directory) for directory in documentation_dirs())
            if not directories:
                raise ValueError("No tracked AWS module directories found")
            if os.environ.get("GITHUB_OUTPUT"):
                with open(os.environ["GITHUB_OUTPUT"], "a") as output:
                    output.write(f"directories={directories}\n")
            print(directories)
        elif args.command == "locks":
            check_locks(tracked=args.tracked)
        elif args.command == "validate":
            validate(json.loads(args.selection.read_text()))
        else:
            if not args.output:
                parser.error("stage requires --output")
            stage(json.loads(args.selection.read_text()), args.output)
    except (ValueError, subprocess.CalledProcessError) as error:
        print(str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
