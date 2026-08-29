/* Fixed pattern — nvarchar(max) promotion before concatenation */

SET NOCOUNT ON;

-- FIXED: first operand promoted to nvarchar(max); concat no longer truncates.
DECLARE @Ok xml = CAST(
CAST(N'<rows><row><Id>1</Id><Payload>' AS nvarchar(max))
  + REPLICATE(N'abcdefghij', 390)
  + N'</Payload></row><row><Id>2</Id><Payload>ok</Payload></row></rows>'
AS xml);

SELECT @Ok.value('count(/rows/row)', 'int') AS RowCount;
-- Expect 2

-- Equivalent safer form used by fix_sql_xml_concat.py on generated scripts:
DECLARE @Ok2 xml = CAST(
CAST(N'<rows><row><Id>1</Id></row>' AS nvarchar(max)) +
N'<row><Id>2</Id></row></rows>'
AS xml);

SELECT @Ok2.value('count(/rows/row)', 'int') AS RowCount2;
