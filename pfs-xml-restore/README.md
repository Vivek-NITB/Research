# PFS XML restore — SQL Server "character 4000" fix

## Error

```
XML parsing: line 1, character 4000, unexpected end of input
```

## Cause

The generated script builds large XML with Unicode string concatenation:

```sql
DECLARE @X xml = CAST(
N'<rows>....first chunk....' +
N'....second chunk....</rows>' AS xml);
```

SQL Server types each `N'...'` literal as `nvarchar(1..4000)`. Concatenating those
literals **truncates at 4000 characters** unless an operand is `nvarchar(max)`.
`CAST` then parses a cut-off XML document and fails at character 4000.

Your script already splits long literals with `+`, but it never promotes the
expression to `nvarchar(max)`, so truncation still happens.

## Fix (required)

Promote the first fragment before concatenating:

```sql
DECLARE @X xml = CAST(
CAST(N'<rows>....first chunk....' AS nvarchar(max)) +
N'....second chunk....</rows>' AS xml);
```

Or assign into an `nvarchar(max)` variable, then cast once:

```sql
DECLARE @s nvarchar(max) = CAST(N'<rows>....' AS nvarchar(max));
SET @s = @s + N'....</rows>';
DECLARE @X xml = CAST(@s AS xml);
```

## Extra bug in the generated script

Several `NOT EXISTS` predicates use a leading space in the XPath:

```sql
R.value('( PfsID/text())[1]', 'nvarchar(100)')   -- wrong
R.value('(PfsID/text())[1]', 'nvarchar(100)')    -- correct
```

That prevents skip-if-exists matching even after XML parses.

## Preferred: stored procedure restore

Deploy once:

```bash
# in SSMS / sqlcmd against the target database
# file: pfs-xml-restore/usp_PfsXmlRestore.sql
```

Then restore one table:

```sql
DECLARE @Xml nvarchar(max) = CAST(N'<rows>...</rows>' AS nvarchar(max));
-- If XML is huge, build with: SET @Xml = CAST(N'chunk1' AS nvarchar(max)) + N'chunk2' + ...

EXEC dbo.usp_PfsXmlRestore_OneTable
    @TableName = N'Tbl_PfsPreVendor',
    @XmlText   = @Xml;
```

Or restore all PFS tables (FK-safe order, one transaction):

```sql
EXEC dbo.usp_PfsXmlRestore
    @Tbl_PfsPre                  = @Pre,
    @Tbl_PfsPreEmpAdvReq         = @EmpAdv,
    @Tbl_PfsPreVendor            = @Vendor,
    @Tbl_PfsPreDetail            = @Detail,
    @Tbl_PfsPreApproval          = @Approval,
    @Tbl_PfsPreEmpAdvReqApproval = @EmpAdvApp,
    @Tbl_PfsPreVendorApproval    = @VendorApp,
    @Tbl_PfsPreDetailApproval    = @DetailApp;
```

See `examples/call_usp_PfsXmlRestore.sql`.

## Auto-fix a generated .sql file

```bash
python3 pfs-xml-restore/fix_sql_xml_concat.py your_restore.sql -o your_restore_fixed.sql
```

Then run `your_restore_fixed.sql` in the target database.
