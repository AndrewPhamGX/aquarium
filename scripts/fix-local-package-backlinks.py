#!/usr/bin/env python3
"""Insert missing XCLocalSwiftPackageReference backlinks after XcodeGen.

XcodeGen 2.46.0 writes XCSwiftPackageProductDependency entries for local
packages without `package = <id>;`. Xcode then reports Missing package product.
This script is idempotent.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
PBXPROJ = ROOT / "AquariumPlanner.xcodeproj" / "project.pbxproj"

LOCAL_REF = re.compile(
    r"^\t\t([A-F0-9]+) /\* XCLocalSwiftPackageReference \"([^\"]+)\" \*/ = \{",
    re.MULTILINE,
)
PRODUCT_BLOCK = re.compile(
    r"(\t\t[A-F0-9]+ /\* [^*]+ \*/ = \{\n"
    r"\t\t\tisa = XCSwiftPackageProductDependency;\n)"
    r"((?:\t\t\tpackage = [^\n]+\n)?)"
    r"(\t\t\tproductName = ([^;]+);\n"
    r"\t\t\};)",
)


def main() -> int:
    text = PBXPROJ.read_text()
    local_refs = LOCAL_REF.findall(text)
    if len(local_refs) != 1:
        print(f"expected one local package reference, found {len(local_refs)}", file=sys.stderr)
        return 1

    ref_id, relative_path = local_refs[0]
    package_line = (
        f"\t\t\tpackage = {ref_id} /* XCLocalSwiftPackageReference \"{relative_path}\" */;\n"
    )

    def replace(match: re.Match[str]) -> str:
        prefix, existing_package, suffix, _product = match.groups()
        if existing_package:
            return match.group(0)
        return prefix + package_line + suffix

    updated, count = PRODUCT_BLOCK.subn(replace, text)
    products = {match.group(4) for match in PRODUCT_BLOCK.finditer(updated)}
    required = {"SpeciesData", "Scene3D"}
    if products != required:
        print(
            "expected package products SpeciesData and Scene3D, found: "
            + (", ".join(sorted(products)) if products else "none"),
            file=sys.stderr,
        )
        return 1

    if updated != text:
        PBXPROJ.write_text(updated)
        print(f"patched local package backlinks in {PBXPROJ}")
    else:
        print("local package backlinks already present")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
