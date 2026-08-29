#!/usr/bin/env python3
"""
Fix SQL Server PFS XML restore scripts that fail with:

  XML parsing: line 1, character 4000, unexpected end of input

Root cause
----------
SQL Server types bare N'...' literals as nvarchar(1..4000). Concatenating
those literals (N'a' + N'b' + ...) silently truncates the result at 4000
Unicode characters unless at least one operand is nvarchar(max). CAST of the
truncated string to xml then fails at character 4000.

Also fixes a generator bug: XPath predicates with a leading space inside the
path, e.g. '( PfsID/text())[1]', which never matches and breaks skip-if-exists.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path


# CAST( <string expr> AS xml) where the expr uses N'...' and possibly +
CAST_XML_RE = re.compile(
    r"CAST\(\s*((?:N?'(?:[^']|'')*'\s*\+\s*)*N?'(?:[^']|'')*')\s*AS\s+xml\s*\)",
    re.IGNORECASE | re.DOTALL,
)

# Leading space after '(' in .value('( Col/...') XPath strings
XPATH_SPACE_RE = re.compile(
    r"(\.value\(\s*')\(\s+([A-Za-z_][A-Za-z0-9_]*/)",
)


def wrap_concat_as_nvarchar_max(expr: str) -> str:
    """Ensure nvarchar concatenation is nvarchar(max), not truncated at 4000."""
    expr = expr.strip()
    # Already safe
    if re.search(r"AS\s+nvarchar\s*\(\s*max\s*\)", expr, re.IGNORECASE):
        return expr
    # Single literal under 4000 chars is fine, but wrap anyway for consistency
    # when there is any '+' concatenation.
    if "+" not in expr:
        return f"CAST({expr} AS nvarchar(max))"
    # Wrap the whole concatenation: CAST(N'a' + N'b' AS nvarchar(max))
    # Prefer wrapping the first literal so each + promotes to max:
    #   CAST(N'first' AS nvarchar(max)) + N'second' + ...
    parts = re.split(r"(\s*\+\s*)", expr)
    if not parts:
        return f"CAST({expr} AS nvarchar(max))"
    first = parts[0].strip()
    if first.upper().startswith("N'") or first.startswith("'"):
        parts[0] = f"CAST({first} AS nvarchar(max))"
        return "".join(parts)
    return f"CAST(({expr}) AS nvarchar(max))"


def fix_cast_xml(match: re.Match[str]) -> str:
    expr = match.group(1)
    fixed_expr = wrap_concat_as_nvarchar_max(expr)
    return f"CAST(\n{fixed_expr}\nAS xml)"


def fix_xpath_spaces(sql: str) -> str:
    return XPATH_SPACE_RE.sub(r"\1(\2", sql)


def fix_sql(sql: str) -> str:
    sql = CAST_XML_RE.sub(fix_cast_xml, sql)
    sql = fix_xpath_spaces(sql)
    return sql


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="Broken .sql restore script")
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        help="Output path (default: <input>_fixed.sql)",
    )
    parser.add_argument(
        "--inplace",
        action="store_true",
        help="Overwrite the input file",
    )
    args = parser.parse_args()

    text = args.input.read_text(encoding="utf-8")
    fixed = fix_sql(text)

    if args.inplace:
        out = args.input
    elif args.output:
        out = args.output
    else:
        out = args.input.with_name(args.input.stem + "_fixed.sql")

    out.write_text(fixed, encoding="utf-8")

    n_cast = len(CAST_XML_RE.findall(text))
    n_xpath = len(XPATH_SPACE_RE.findall(text))
    print(f"Wrote {out}")
    print(f"  CAST(... AS xml) blocks seen: {n_cast}")
    print(f"  XPath leading-space fixes applied on input: {n_xpath}")
    if fixed == text:
        print("  Note: output identical to input (already fixed, or no matches).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
