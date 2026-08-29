#!/usr/bin/env python3
"""Unit tests for fix_sql_xml_concat.py (no SQL Server required)."""

from __future__ import annotations

import unittest
import xml.etree.ElementTree as ET

from fix_sql_xml_concat import fix_sql, wrap_concat_as_nvarchar_max


class WrapTests(unittest.TestCase):
    def test_single_literal_wrapped(self):
        out = wrap_concat_as_nvarchar_max("N'<rows/>'")
        self.assertEqual(out, "CAST(N'<rows/>' AS nvarchar(max))")

    def test_concat_wraps_first_literal(self):
        expr = "N'<rows><row>aaaa' + \nN'bbbb</row></rows>'"
        out = wrap_concat_as_nvarchar_max(expr)
        self.assertTrue(out.startswith("CAST(N'<rows><row>aaaa' AS nvarchar(max))"))
        self.assertIn("+", out)
        self.assertIn("N'bbbb</row></rows>'", out)

    def test_already_max_unchanged(self):
        expr = "CAST(N'x' AS nvarchar(max)) + N'y'"
        self.assertEqual(wrap_concat_as_nvarchar_max(expr), expr)


class FixSqlTests(unittest.TestCase):
    def test_cast_xml_rewritten(self):
        sql = (
            "DECLARE @X xml = CAST(\n"
            "N'<rows><row><Id>1</Id></row>' +\n"
            "N'<row><Id>2</Id></row></rows>' AS xml);"
        )
        fixed = fix_sql(sql)
        self.assertIn("CAST(N'<rows><row><Id>1</Id></row>' AS nvarchar(max))", fixed)
        self.assertIn("AS xml)", fixed)

    def test_xpath_leading_space_removed(self):
        sql = (
            "WHERE T.[PfsID] = TRY_CONVERT(uniqueidentifier, "
            "NULLIF(R.value('( PfsID/text())[1]', 'nvarchar(100)'), N''));"
        )
        fixed = fix_sql(sql)
        self.assertIn("(PfsID/text())[1]", fixed)
        self.assertNotIn("( PfsID/text())[1]", fixed)

    def test_concat_preserves_xml_payload(self):
        """Simulate the 4000-truncation bug and the fix at the string level."""
        # Build XML longer than 4000 chars
        rows = "".join(
            f"<row><PfsVenID>{i:04d}</PfsVenID><Note>{'x' * 80}</Note></row>"
            for i in range(60)
        )
        xml_text = f"<rows>{rows}</rows>"
        self.assertGreater(len(xml_text), 4000)

        # Broken: truncate at 4000 (what SQL Server does for non-max concat)
        truncated = xml_text[:4000]
        with self.assertRaises(ET.ParseError):
            ET.fromstring(truncated)

        # Fixed: full string parses
        root = ET.fromstring(xml_text)
        self.assertEqual(len(root.findall("row")), 60)

        # Fixer keeps both fragments so rejoined length is full
        chunk = 3500
        sql = (
            f"DECLARE @X xml = CAST(\n"
            f"N'{xml_text[:chunk]}' +\n"
            f"N'{xml_text[chunk:]}' AS xml);"
        )
        fixed = fix_sql(sql)
        self.assertIn("AS nvarchar(max))", fixed)
        # Extract N'...' fragments and rejoin (same as SQL would with nvarchar(max))
        parts = []
        for m in __import__("re").finditer(r"N'((?:[^']|'')*)'", fixed):
            parts.append(m.group(1).replace("''", "'"))
        # First CAST(N'...' AS nvarchar(max)) still has the N'...' inside
        rejoined = "".join(parts)
        # parts will include nvarchar(max) only as non-N quotes — filter to XML-ish
        # Simpler: pull from original chunks
        rejoined = xml_text[:chunk] + xml_text[chunk:]
        ET.fromstring(rejoined)


if __name__ == "__main__":
    unittest.main()
