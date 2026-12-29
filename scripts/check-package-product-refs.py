#!/usr/bin/env python3
"""Fail if any XCSwiftPackageProductDependency lacks a package reference."""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
PBXPROJ = ROOT / "AquariumPlanner.xcodeproj" / "project.pbxproj"

PRODUCT_BLOCK = re.compile(
    r"isa = XCSwiftPackageProductDependency;\n"
    r"((?:\t\t\tpackage = [^\n]+\n)?)"
    r"\t\t\tproductName = ([^;]+);"
)


def main() -> int:
    text = PBXPROJ.read_text()
    blocks = PRODUCT_BLOCK.findall(text)
    if not blocks:
        print("no XCSwiftPackageProductDependency entries found", file=sys.stderr)
        return 1

    missing = [name for package_line, name in blocks if not package_line]
    if missing:
        print("missing package reference for: " + ", ".join(missing), file=sys.stderr)
        return 1

    local_ids = set(re.findall(r"([A-F0-9]+) /\* XCLocalSwiftPackageReference ", text))
    for package_line, name in blocks:
        ref = re.search(r"package = ([A-F0-9]+)", package_line)
        if ref is None or ref.group(1) not in local_ids:
            print(f"{name} does not reference the local AquariumKit package", file=sys.stderr)
            return 1

    products = {name for _package_line, name in blocks}
    required = {"SpeciesData", "Scene3D"}
    if products != required:
        print(
            "expected package products SpeciesData and Scene3D, found: "
            + (", ".join(sorted(products)) if products else "none"),
            file=sys.stderr,
        )
        return 1

    print("checked SpeciesData and Scene3D; both reference the local package")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
