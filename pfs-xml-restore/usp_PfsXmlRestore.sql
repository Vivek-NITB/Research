/* =============================================================================
   PFS XML RESTORE — stored procedures
   -----------------------------------------------------------------------------
   Avoids the SSMS/script error:
     XML parsing: line 1, character 4000, unexpected end of input

   Cause of that error: N'...' + N'...' literals truncate at 4000 chars.
   These procs accept xml / nvarchar(max) parameters (no giant literals in batches).

   Usage (recommended):
     1) Deploy this script once.
     2) Pass each table's XML as nvarchar(max) or xml from the client/app,
        or build nvarchar(max) in SQL then call the proc.

   XML shape (same as your generator):
     <rows>
       <row>
         <Col1>...</Col1>
         <Col2>...</Col2>
       </row>
     </rows>
   ============================================================================= */

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.usp_PfsXmlRestore_OneTable
    @TableName   sysname,
    @XmlText     nvarchar(max) = NULL,  -- preferred for large payloads
    @XmlData     xml = NULL,            -- optional if you already have xml
    @RowsInserted int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @X xml = @XmlData;
    DECLARE @Inserted int = 0;

    IF @X IS NULL
    BEGIN
        IF @XmlText IS NULL OR LEN(@XmlText) = 0
        BEGIN
            RAISERROR('Provide @XmlData or non-empty @XmlText.', 16, 1);
            RETURN;
        END;
        BEGIN TRY
            SET @X = CAST(@XmlText AS xml);
        END TRY
        BEGIN CATCH
            DECLARE @Len int = LEN(@XmlText);
            DECLARE @Msg nvarchar(4000) =
                N'Invalid XML for ' + QUOTENAME(@TableName)
                + N' (nvarchar length=' + CONVERT(nvarchar(20), @Len) + N'). '
                + ERROR_MESSAGE();
            RAISERROR(@Msg, 16, 1);
            RETURN;
        END CATCH;
    END;

    /* -------------------------------------------------------------------------
       Tbl_PfsPre
       ------------------------------------------------------------------------- */
    IF @TableName = N'Tbl_PfsPre'
    BEGIN
        INSERT INTO dbo.[Tbl_PfsPre]
            ([PfsID], [EventDateID], [PfsNo], [PfsStatus],
             [CreatedBy], [CreatedDate], [UpdatedBy], [UpdatedDate])
        SELECT
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(EventDateID/text())[1]', 'nvarchar(100)'), N'')),
            NULLIF(R.value('(PfsNo/text())[1]', 'nvarchar(100)'), N''),
            NULLIF(R.value('(PfsStatus/text())[1]', 'nvarchar(100)'), N''),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(CreatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(CreatedDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UpdatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(UpdatedDate/text())[1]', 'nvarchar(50)'), N''))
        FROM @X.nodes('/rows/row') AS N(R)
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.[Tbl_PfsPre] T
            WHERE T.[PfsID] = TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsID/text())[1]', 'nvarchar(100)'), N''))
        );
        SET @Inserted = @@ROWCOUNT;
    END

    /* -------------------------------------------------------------------------
       Tbl_PfsPreEmpAdvReq
       ------------------------------------------------------------------------- */
    ELSE IF @TableName = N'Tbl_PfsPreEmpAdvReq'
    BEGIN
        INSERT INTO dbo.[Tbl_PfsPreEmpAdvReq]
            ([PfsAdvReqID], [PfsID], [EmployeeID], [PaymentDate], [ExpenseTypeID],
             [Amount], [CreatedBy], [CreatedDate])
        SELECT
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsAdvReqID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(EmployeeID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(date, NULLIF(R.value('(PaymentDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(ExpenseTypeID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(Amount/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(CreatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(CreatedDate/text())[1]', 'nvarchar(50)'), N''))
        FROM @X.nodes('/rows/row') AS N(R)
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.[Tbl_PfsPreEmpAdvReq] T
            WHERE T.[PfsAdvReqID] = TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsAdvReqID/text())[1]', 'nvarchar(100)'), N''))
        );
        SET @Inserted = @@ROWCOUNT;
    END

    /* -------------------------------------------------------------------------
       Tbl_PfsPreVendor
       ------------------------------------------------------------------------- */
    ELSE IF @TableName = N'Tbl_PfsPreVendor'
    BEGIN
        INSERT INTO dbo.[Tbl_PfsPreVendor]
            ([PfsVenID], [PfsID], [VendorID], [Basic], [GstAmount], [NetTotal],
             [AdvReqPercent], [AdvReqAmount], [DateAdvance], [Remark],
             [CreatedBy], [CreatedDate], [UpdatedBy], [UpdatedDate])
        SELECT
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsVenID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(VendorID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(Basic/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(GstAmount/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(NetTotal/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(AdvReqPercent/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(AdvReqAmount/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(date, NULLIF(R.value('(DateAdvance/text())[1]', 'nvarchar(50)'), N'')),
            NULLIF(R.value('(Remark/text())[1]', 'nvarchar(max)'), N''),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(CreatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(CreatedDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UpdatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(UpdatedDate/text())[1]', 'nvarchar(50)'), N''))
        FROM @X.nodes('/rows/row') AS N(R)
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.[Tbl_PfsPreVendor] T
            WHERE T.[PfsVenID] = TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsVenID/text())[1]', 'nvarchar(100)'), N''))
        );
        SET @Inserted = @@ROWCOUNT;
    END

    /* -------------------------------------------------------------------------
       Tbl_PfsPreDetail
       ------------------------------------------------------------------------- */
    ELSE IF @TableName = N'Tbl_PfsPreDetail'
    BEGIN
        INSERT INTO dbo.[Tbl_PfsPreDetail]
            ([PfsDetID], [PfsID], [EntityType], [VendorID], [ElementID],
             [Basic], [GstPercent], [GstAmount], [NetTotal],
             [TdsPercent], [TdsAmount], [GrandTotal], [Advance], [Balance],
             [Remarks], [CreatedBy], [CreatedDate], [UpdatedBy], [UpdatedDate])
        SELECT
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsDetID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsID/text())[1]', 'nvarchar(100)'), N'')),
            NULLIF(R.value('(EntityType/text())[1]', 'nvarchar(50)'), N''),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(VendorID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(ElementID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(Basic/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(GstPercent/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(GstAmount/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(NetTotal/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(TdsPercent/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(TdsAmount/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(GrandTotal/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(Advance/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(decimal(18,2), NULLIF(R.value('(Balance/text())[1]', 'nvarchar(50)'), N'')),
            NULLIF(R.value('(Remarks/text())[1]', 'nvarchar(max)'), N''),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(CreatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(CreatedDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UpdatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(UpdatedDate/text())[1]', 'nvarchar(50)'), N''))
        FROM @X.nodes('/rows/row') AS N(R)
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.[Tbl_PfsPreDetail] T
            WHERE T.[PfsDetID] = TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsDetID/text())[1]', 'nvarchar(100)'), N''))
        );
        SET @Inserted = @@ROWCOUNT;
    END

    /* -------------------------------------------------------------------------
       Tbl_PfsPreApproval
       ------------------------------------------------------------------------- */
    ELSE IF @TableName = N'Tbl_PfsPreApproval'
    BEGIN
        INSERT INTO dbo.[Tbl_PfsPreApproval]
            ([AppID], [PfsID], [LevelNo], [UserID], [StatusID], [AppDate],
             [CreatedBy], [CreatedDate], [UpdatedBy], [UpdatedDate])
        SELECT
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(AppID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(int, NULLIF(R.value('(LevelNo/text())[1]', 'nvarchar(20)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UserID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(int, NULLIF(R.value('(StatusID/text())[1]', 'nvarchar(20)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(AppDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(CreatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(CreatedDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UpdatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(UpdatedDate/text())[1]', 'nvarchar(50)'), N''))
        FROM @X.nodes('/rows/row') AS N(R)
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.[Tbl_PfsPreApproval] T
            WHERE T.[AppID] = TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(AppID/text())[1]', 'nvarchar(100)'), N''))
        );
        SET @Inserted = @@ROWCOUNT;
    END

    /* -------------------------------------------------------------------------
       Tbl_PfsPreEmpAdvReqApproval
       ------------------------------------------------------------------------- */
    ELSE IF @TableName = N'Tbl_PfsPreEmpAdvReqApproval'
    BEGIN
        INSERT INTO dbo.[Tbl_PfsPreEmpAdvReqApproval]
            ([AppID], [PfsAdvReqID], [LevelNo], [UserID], [StatusID], [AppDate],
             [CreatedBy], [CreatedDate], [UpdatedBy], [UpdatedDate])
        SELECT
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(AppID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsAdvReqID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(int, NULLIF(R.value('(LevelNo/text())[1]', 'nvarchar(20)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UserID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(int, NULLIF(R.value('(StatusID/text())[1]', 'nvarchar(20)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(AppDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(CreatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(CreatedDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UpdatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(UpdatedDate/text())[1]', 'nvarchar(50)'), N''))
        FROM @X.nodes('/rows/row') AS N(R)
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.[Tbl_PfsPreEmpAdvReqApproval] T
            WHERE T.[AppID] = TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(AppID/text())[1]', 'nvarchar(100)'), N''))
        );
        SET @Inserted = @@ROWCOUNT;
    END

    /* -------------------------------------------------------------------------
       Tbl_PfsPreVendorApproval
       ------------------------------------------------------------------------- */
    ELSE IF @TableName = N'Tbl_PfsPreVendorApproval'
    BEGIN
        INSERT INTO dbo.[Tbl_PfsPreVendorApproval]
            ([AppID], [PfsVenID], [LevelNo], [UserID], [StatusID], [AppDate],
             [CreatedBy], [CreatedDate], [UpdatedBy], [UpdatedDate])
        SELECT
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(AppID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsVenID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(int, NULLIF(R.value('(LevelNo/text())[1]', 'nvarchar(20)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UserID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(int, NULLIF(R.value('(StatusID/text())[1]', 'nvarchar(20)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(AppDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(CreatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(CreatedDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UpdatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(UpdatedDate/text())[1]', 'nvarchar(50)'), N''))
        FROM @X.nodes('/rows/row') AS N(R)
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.[Tbl_PfsPreVendorApproval] T
            WHERE T.[AppID] = TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(AppID/text())[1]', 'nvarchar(100)'), N''))
        );
        SET @Inserted = @@ROWCOUNT;
    END

    /* -------------------------------------------------------------------------
       Tbl_PfsPreDetailApproval
       ------------------------------------------------------------------------- */
    ELSE IF @TableName = N'Tbl_PfsPreDetailApproval'
    BEGIN
        INSERT INTO dbo.[Tbl_PfsPreDetailApproval]
            ([AppID], [PfsDetID], [LevelNo], [UserID], [StatusID], [AppDate],
             [CreatedBy], [CreatedDate], [UpdatedBy], [UpdatedDate])
        SELECT
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(AppID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(PfsDetID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(int, NULLIF(R.value('(LevelNo/text())[1]', 'nvarchar(20)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UserID/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(int, NULLIF(R.value('(StatusID/text())[1]', 'nvarchar(20)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(AppDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(CreatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(CreatedDate/text())[1]', 'nvarchar(50)'), N'')),
            TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(UpdatedBy/text())[1]', 'nvarchar(100)'), N'')),
            TRY_CONVERT(datetime, NULLIF(R.value('(UpdatedDate/text())[1]', 'nvarchar(50)'), N''))
        FROM @X.nodes('/rows/row') AS N(R)
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.[Tbl_PfsPreDetailApproval] T
            WHERE T.[AppID] = TRY_CONVERT(uniqueidentifier, NULLIF(R.value('(AppID/text())[1]', 'nvarchar(100)'), N''))
        );
        SET @Inserted = @@ROWCOUNT;
    END
    ELSE
    BEGIN
        RAISERROR('Unsupported @TableName. Use one of the Tbl_PfsPre* restore tables.', 16, 1);
        RETURN;
    END;

    SET @RowsInserted = @Inserted;
    PRINT CONCAT('Restored ', @Inserted, ' row(s) into ', @TableName, '.');
END;
GO

/* =============================================================================
   Orchestrator: restore all PFS tables in FK-safe order, one transaction.
   Pass NULL / omit for tables you do not want to restore.
   ============================================================================= */
CREATE OR ALTER PROCEDURE dbo.usp_PfsXmlRestore
    @Tbl_PfsPre                  nvarchar(max) = NULL,
    @Tbl_PfsPreEmpAdvReq         nvarchar(max) = NULL,
    @Tbl_PfsPreVendor            nvarchar(max) = NULL,
    @Tbl_PfsPreDetail            nvarchar(max) = NULL,
    @Tbl_PfsPreApproval          nvarchar(max) = NULL,
    @Tbl_PfsPreEmpAdvReqApproval nvarchar(max) = NULL,
    @Tbl_PfsPreVendorApproval    nvarchar(max) = NULL,
    @Tbl_PfsPreDetailApproval    nvarchar(max) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @n int;

        IF @Tbl_PfsPre IS NOT NULL
            EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPre', @XmlText = @Tbl_PfsPre, @RowsInserted = @n OUTPUT;

        IF @Tbl_PfsPreEmpAdvReq IS NOT NULL
            EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPreEmpAdvReq', @XmlText = @Tbl_PfsPreEmpAdvReq, @RowsInserted = @n OUTPUT;

        IF @Tbl_PfsPreVendor IS NOT NULL
            EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPreVendor', @XmlText = @Tbl_PfsPreVendor, @RowsInserted = @n OUTPUT;

        IF @Tbl_PfsPreDetail IS NOT NULL
            EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPreDetail', @XmlText = @Tbl_PfsPreDetail, @RowsInserted = @n OUTPUT;

        IF @Tbl_PfsPreApproval IS NOT NULL
            EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPreApproval', @XmlText = @Tbl_PfsPreApproval, @RowsInserted = @n OUTPUT;

        IF @Tbl_PfsPreEmpAdvReqApproval IS NOT NULL
            EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPreEmpAdvReqApproval', @XmlText = @Tbl_PfsPreEmpAdvReqApproval, @RowsInserted = @n OUTPUT;

        IF @Tbl_PfsPreVendorApproval IS NOT NULL
            EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPreVendorApproval', @XmlText = @Tbl_PfsPreVendorApproval, @RowsInserted = @n OUTPUT;

        IF @Tbl_PfsPreDetailApproval IS NOT NULL
            EXEC dbo.usp_PfsXmlRestore_OneTable @TableName = N'Tbl_PfsPreDetailApproval', @XmlText = @Tbl_PfsPreDetailApproval, @RowsInserted = @n OUTPUT;

        COMMIT TRANSACTION;
        PRINT 'PFS XML RESTORE COMPLETED SUCCESSFULLY';
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
