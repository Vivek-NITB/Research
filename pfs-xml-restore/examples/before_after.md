-- BEFORE (fails at char 4000 when XML payload > 4000 chars):
DECLARE @X_Tbl_PfsPreVendor xml = CAST(
N'<rows><row>....long xml....' +
N'....continuation....</rows>' AS xml);

-- AFTER (safe):
DECLARE @X_Tbl_PfsPreVendor xml = CAST(
CAST(N'<rows><row>....long xml....' AS nvarchar(max)) +
N'....continuation....</rows>' AS xml);

-- Also fix skip-if-exists XPath (leading space breaks the match):
-- BEFORE: R.value('( PfsVenID/text())[1]', 'nvarchar(100)')
-- AFTER:  R.value('(PfsVenID/text())[1]', 'nvarchar(100)')
