/* Minimal repro of: XML parsing: line 1, character 4000, unexpected end of input
   Do NOT run against production — demonstration only. */

SET NOCOUNT ON;

-- BROKEN: nvarchar literal concatenation truncates at 4000 characters.
-- Uncomment to observe the error in SSMS:
/*
DECLARE @Broken xml = CAST(
N'<rows>' + REPLICATE(N'<row><A>0123456789</A></row>', 500) + N'</rows>'
AS xml);
*/

-- The generator pattern (split N'...' + N'...') still truncates without nvarchar(max):
DECLARE @BrokenSplit xml = CAST(
N'<rows><row><Id>1</Id><Payload>' + REPLICATE(N'abcdefghij', 390) + N'</Payload></row>' +
N'<row><Id>2</Id><Payload>ok</Payload></row></rows>'
AS xml);
-- Expect failure near character 4000 when the first concat result is not nvarchar(max).
