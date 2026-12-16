#!/usr/bin/env python3
"""Validate the annotated tag chain and return the outer tag object ID."""
from __future__ import annotations

import argparse
import os
from pathlib import Path
import re
import subprocess

OID = re.compile(r"(?:[0-9a-f]{40}|[0-9a-f]{64})\Z")
TAG = re.compile(r"v([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z]+(\.[0-9A-Za-z]+)*)?\Z")


def git(root, *args):
    env = os.environ.copy()
    env["GIT_NO_REPLACE_OBJECTS"] = "1"
    result = subprocess.run(["git", "-C", str(root), *args], env=env,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if result.returncode:
        raise ValueError(f"git {' '.join(args)} failed while checking release tag")
    return result.stdout


def validate(root, ref, tag, commit, expected_object=None):
    if TAG.fullmatch(tag) is None or len(tag) > 160:
        raise ValueError("invalid release tag")
    if OID.fullmatch(commit) is None:
        raise ValueError("invalid expected commit")
    if ref not in (f"refs/tags/{tag}", "FETCH_HEAD"):
        raise ValueError("invalid release tag ref")
    if expected_object is not None and OID.fullmatch(expected_object) is None:
        raise ValueError("invalid expected tag object")
    outer = git(root, "rev-parse", "--verify", ref).decode("ascii").strip()
    if OID.fullmatch(outer) is None:
        raise ValueError("invalid release tag object")
    if expected_object is not None and outer != expected_object:
        raise ValueError("remote release tag moved or annotation object changed")
    current = outer
    visited = set()
    for depth in range(5):
        if current in visited:
            raise ValueError("cyclic annotated tag")
        visited.add(current)
        if git(root, "cat-file", "-t", current).strip() != b"tag":
            raise ValueError("expected an annotated tag")
        data = git(root, "cat-file", "-p", current)
        headers = data.partition(b"\n\n")[0].splitlines()
        fields = {}
        for line in headers:
            key, sep, value = line.partition(b" ")
            if sep and key in (b"object", b"type", b"tag"):
                if key in fields:
                    raise ValueError("duplicate annotated tag header")
                fields[key] = value
        if set(fields) != {b"object", b"type", b"tag"}:
            raise ValueError("invalid annotated tag headers")
        if depth == 0 and fields[b"tag"] != tag.encode("ascii"):
            raise ValueError("annotated tag name differs")
        target = fields[b"object"].decode("ascii")
        if OID.fullmatch(target) is None:
            raise ValueError("invalid annotated tag target")
        kind = fields[b"type"]
        actual_kind = git(root, "cat-file", "-t", target).strip()
        if kind != actual_kind:
            raise ValueError("annotated tag target type differs")
        if kind == b"commit":
            if target != commit:
                raise ValueError("release tag does not identify checked source commit")
            return outer
        if kind != b"tag":
            raise ValueError("annotated tag does not target a commit")
        current = target
    raise ValueError("annotated tag nesting exceeds limit")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--ref", required=True)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--expected-object")
    args = parser.parse_args()
    try:
        print(validate(args.root, args.ref, args.tag, args.commit, args.expected_object))
    except (OSError, ValueError, UnicodeError) as error:
        parser.exit(1, f"Release tag validation failed: {error}\n")


if __name__ == "__main__":
    main()
