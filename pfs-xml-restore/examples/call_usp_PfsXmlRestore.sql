/* =============================================================================
   EXAMPLE: call usp_PfsXmlRestore without hitting the 4000-char literal trap.

   Build each payload into nvarchar(max) first (CAST first chunk AS nvarchar(max)),
   then EXEC the proc. Do NOT pass giant N'...' + N'...' expressions inline
   without the nvarchar(max) cast.
   ============================================================================= */

SET NOCOUNT ON;

DECLARE @Pre nvarchar(max) =
CAST(N'<rows><row>
  <PfsID>2567D27A-355C-4263-8824-D2AD9AD8979A</PfsID>
  <EventDateID>6E12352F-65EE-4BBC-945E-71EFB8411CDE</EventDateID>
  <PfsNo>PFS/2627/15</PfsNo>
  <PfsStatus>Processed</PfsStatus>
  <CreatedBy>9AA1414D-CD39-4B14-A836-C5D68CC02D50</CreatedBy>
  <CreatedDate>2026-04-27T18:14:24.217</CreatedDate>
  <UpdatedBy>9AA1414D-CD39-4B14-A836-C5D68CC02D50</UpdatedBy>
  <UpdatedDate>2026-04-27T19:12:47.320</UpdatedDate>
</row></rows>' AS nvarchar(max));

-- Single-table restore:
EXEC dbo.usp_PfsXmlRestore_OneTable
    @TableName = N'Tbl_PfsPre',
    @XmlText   = @Pre;

-- Or all tables (pass only the ones you have):
/*
EXEC dbo.usp_PfsXmlRestore
    @Tbl_PfsPre                  = @Pre,
    @Tbl_PfsPreEmpAdvReq         = @EmpAdv,
    @Tbl_PfsPreVendor            = @Vendor,
    @Tbl_PfsPreDetail            = @Detail,
    @Tbl_PfsPreApproval          = @Approval,
    @Tbl_PfsPreEmpAdvReqApproval = @EmpAdvApp,
    @Tbl_PfsPreVendorApproval    = @VendorApp,
    @Tbl_PfsPreDetailApproval    = @DetailApp;
*/

-- From an app / SSMS with a parameter (best): pass the full XML string as
-- nvarchar(max) — no script concatenation needed.
