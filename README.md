# Research

## PFS XML restore (SQL Server)

If a generated PFS XML restore script fails with:

`XML parsing: line 1, character 4000, unexpected end of input`

see **[pfs-xml-restore/README.md](pfs-xml-restore/README.md)**.

Quick fix:

```bash
python3 pfs-xml-restore/fix_sql_xml_concat.py your_restore.sql -o your_restore_fixed.sql
```
