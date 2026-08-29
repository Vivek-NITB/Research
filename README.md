# Research

## PFS XML restore (SQL Server)

If a generated PFS XML restore script fails with:

`XML parsing: line 1, character 4000, unexpected end of input`

see **[pfs-xml-restore/README.md](pfs-xml-restore/README.md)**.

Preferred: deploy `pfs-xml-restore/usp_PfsXmlRestore.sql`, then pass XML as `nvarchar(max)`:

```sql
EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPreVendor', @XmlText = @Xml;
```

Or auto-fix a generated script:

```bash
python3 pfs-xml-restore/fix_sql_xml_concat.py your_restore.sql -o your_restore_fixed.sql
```
