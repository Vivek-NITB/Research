USE [7ty7CRM_Live]
GO

SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

/*
    Performance-tuned replacement for dbo.SP_Expenses_List.

    Main changes:
      - Removes dynamic SQL and string-concatenated predicates.
      - Filters and pages expense IDs first, then builds expensive display columns only
        for the requested page.
      - Replaces repeated scalar subqueries for amounts and latest approval with APPLY.
      - Uses EXISTS/NOT EXISTS instead of IN/NOT IN against V_ExpenseUser.
      - Converts the common 'yyyy-yyyy' financial year filter into a date range so
        Tbl_BriefCodeDetails.ETo_Date can use an index.
*/
ALTER PROCEDURE [dbo].[SP_Expenses_List]
(
    @UserID UNIQUEIDENTIFIER,
    @ListType NVARCHAR(50),
    @Year NVARCHAR(50) = '',
    @StartRowIndex INT,
    @MaximumRows INT
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @IsAdmin BIT = 0,
        @TotalRows INT = 0,
        @FYStartYear INT = TRY_CONVERT(INT, LEFT(@Year, 4)),
        @FYStartDate DATE = NULL,
        @FYEndDate DATE = NULL;

    IF ISNULL(@Year, '') <> '' AND @FYStartYear BETWEEN 1 AND 9998
    BEGIN
        -- Assumes financial years run Apr-Mar, matching values like '2026-2027'.
        SET @FYStartDate = DATEFROMPARTS(@FYStartYear, 4, 1);
        SET @FYEndDate = DATEADD(YEAR, 1, @FYStartDate);
    END

    SELECT @IsAdmin =
        CASE
            WHEN EXISTS
            (
                SELECT 1
                FROM Tbl_ModuleAccessPermission MAP
                INNER JOIN Tbl_ModuleAction MA
                    ON MA.ModuleActionId = MAP.ModuleActionId
                WHERE MAP.ModuleId = 43
                  AND MAP.UserID = @UserID
                  AND MA.ActionTitle = 'IsAdmin'
            )
            THEN 1
            ELSE 0
        END;

    CREATE TABLE #TeamHierarchy
    (
        EmployeeID UNIQUEIDENTIFIER NOT NULL PRIMARY KEY
    );

    IF @IsAdmin = 0
    BEGIN
        INSERT INTO #TeamHierarchy (EmployeeID)
        SELECT DISTINCT TH.EmployeeID
        FROM DBO.FUN_TeamHierarchy(@UserID) TH
        WHERE TH.EmployeeID IS NOT NULL;
    END

    CREATE TABLE #FilteredExpenses
    (
        ExpenseID UNIQUEIDENTIFIER NOT NULL PRIMARY KEY,
        CreatedDate DATETIME NULL
    );

    INSERT INTO #FilteredExpenses (ExpenseID, CreatedDate)
    SELECT TE.ExpenseID, TE.CreatedDate
    FROM Tbl_Expenses TE
    LEFT OUTER JOIN Tbl_BriefCodeDetails BCD
        ON BCD.ChildBriefID = TE.ChildBriefID
    WHERE
        (
            ISNULL(@Year, '') = ''
            OR
            (
                @FYStartDate IS NOT NULL
                AND BCD.ETo_Date >= @FYStartDate
                AND BCD.ETo_Date < @FYEndDate
            )
            OR
            (
                @FYStartDate IS NULL
                AND DBO.GetFinancialYear(BCD.ETo_Date) = @Year
            )
        )
        AND
        (
            @IsAdmin = 1
            OR EXISTS
            (
                SELECT 1
                FROM V_ExpenseUser VEU
                INNER JOIN #TeamHierarchy TH
                    ON TH.EmployeeID = VEU.UserID
                WHERE VEU.ExpenseID = TE.ExpenseID
            )
        )
        AND
        (
            ISNULL(@ListType, '') NOT IN
            (
                'MyApprovalPending',
                'OverallPending',
                'PendingQuery',
                'Approved'
            )
            OR
            (
                @ListType IN ('MyApprovalPending', 'OverallPending')
                AND EXISTS
                (
                    SELECT 1
                    FROM V_ExpenseUser VEU
                    WHERE VEU.ExpenseID = TE.ExpenseID
                      AND VEU.Status = 1
                )
            )
            OR
            (
                @ListType = 'PendingQuery'
                AND EXISTS
                (
                    SELECT 1
                    FROM V_ExpenseUser VEU
                    WHERE VEU.ExpenseID = TE.ExpenseID
                      AND VEU.Status = 4
                )
            )
            OR
            (
                @ListType = 'Approved'
                AND NOT EXISTS
                (
                    SELECT 1
                    FROM V_ExpenseUser VEU
                    WHERE VEU.ExpenseID = TE.ExpenseID
                      AND VEU.Status IN (1, 4, 5, 6)
                )
            )
        )
    OPTION (RECOMPILE);

    CREATE INDEX IX_FilteredExpenses_CreatedDate
        ON #FilteredExpenses (CreatedDate DESC, ExpenseID DESC);

    SELECT @TotalRows = COUNT(1)
    FROM #FilteredExpenses;

    IF @MaximumRows = 100000
    BEGIN
        SET @MaximumRows = @TotalRows;
    END

    CREATE TABLE #PageExpenses
    (
        RowNo BIGINT NOT NULL PRIMARY KEY,
        ExpenseID UNIQUEIDENTIFIER NOT NULL,
        CreatedDate DATETIME NULL
    );

    ;WITH NumberedExpenses AS
    (
        SELECT
            ROW_NUMBER() OVER (ORDER BY FE.CreatedDate DESC, FE.ExpenseID DESC) AS RowNo,
            FE.ExpenseID,
            FE.CreatedDate
        FROM #FilteredExpenses FE
    )
    INSERT INTO #PageExpenses (RowNo, ExpenseID, CreatedDate)
    SELECT RowNo, ExpenseID, CreatedDate
    FROM NumberedExpenses
    WHERE RowNo > @StartRowIndex
      AND RowNo <= (@StartRowIndex + @MaximumRows);

    SELECT
        P.RowNo,
        UM.Name AS CreatedBy,
        CASE
            WHEN BCD.JobCode IS NULL OR BCD.JobCode = '' THEN BCD.BriefCode
            ELSE BCD.JobCode
        END AS JobCode,
        BCD.Event_Detail,
        REPLACE(CONVERT(NVARCHAR(15), BCD.EFrom_Date, 106), ' ', '-') AS EFrom_Date,
        L.LocationName AS City,
        REPLACE(CONVERT(NVARCHAR(15), BCD.ETo_Date, 106), ' ', '-') AS ETo_Date,
        TE.ExpenseNo,
        AM.application_code AS ClientName,
        BCD.Venue,
        ApprovalLevel.Level,
        HardCopyLevel.HardCopyLevel,
        ApprovalExport.LevelExport,
        LastApproval.StatusText AS Status,
        TE.SubHCopy,
        TE.RecHCopy,
        TE.CreatedBy AS CreatorID,
        TE.CreatedDate,
        TE.VoucherNo,
        ExpenseAmounts.Amount,
        ExpenseAmounts.Amt,
        ExpenseAmounts.Tax,
        REPLACE(CONVERT(NVARCHAR(15), TE.CreatedDate, 106), ' ', '-') AS SubmissionDate,
        CASE
            WHEN LastApproval.Status = 2
                THEN REPLACE(CONVERT(NVARCHAR(15), LastApproval.AppDate, 106), ' ', '-')
        END AS FinalAprrovalDate,
        BC.Branch,
        TE.ExpenseID,
        TE.CreatedBy AS CreatedUser,
        TE.ChildBriefID,
        DBO.GetFinancialYear(TE.CreatedDate) AS Financial_YearPerCreatedDate,
        DBO.GetFinancialYear(BCD.ETo_Date) AS Financial_YearPerEventTo,
        UM1.Name AS VoucherUpdatedByName,
        @TotalRows AS TotalRows
    FROM #PageExpenses P
    INNER JOIN Tbl_Expenses TE
        ON TE.ExpenseID = P.ExpenseID
    LEFT OUTER JOIN Tbl_BriefCodeDetails BCD
        ON TE.ChildBriefID = BCD.ChildBriefID
    LEFT OUTER JOIN Tbl_Brief_Client BC
        ON BCD.BriefID = BC.BriefId
    LEFT OUTER JOIN applicationmaster AM
        ON BC.application_id = AM.application_id
    LEFT OUTER JOIN Tbl_Location L
        ON BCD.Location = L.LocationID
    INNER JOIN Tbl_UserMaster UM
        ON TE.CreatedBy = UM.UserID
    LEFT OUTER JOIN Tbl_UserMaster UM1
        ON TE.VoucherUpdatedBy = UM1.UserID
    OUTER APPLY
    (
        SELECT
            SUM(ISNULL(ED.Amount, 0)) AS Amount,
            SUM(ISNULL(ED.Amt, 0)) AS Amt,
            SUM(ISNULL(ED.Tax, 0)) AS Tax
        FROM Tbl_ExpensesDetail ED
        WHERE ED.ExpenseID = TE.ExpenseID
    ) ExpenseAmounts
    OUTER APPLY
    (
        SELECT TOP (1)
            EA.Status,
            CASE EA.Status WHEN 2 THEN 'Approved' ELSE 'Pending' END AS StatusText,
            EA.AppDate
        FROM Tbl_ExpenseApproval EA
        WHERE EA.ExpenseID = TE.ExpenseID
          AND EA.IsActive = 1
        ORDER BY EA.LevelNo DESC
    ) LastApproval
    OUTER APPLY
    (
        SELECT STUFF
        (
            (
                SELECT
                    ' | ' + CAST(UMAP.Name AS VARCHAR(MAX)) + ' ' +
                    CASE
                        WHEN EA.Status = 1 THEN '<img src="../Resources/Image/Yellowsignal.gif" />'
                        WHEN EA.Status = 2 THEN '<img src="../Resources/Image/Greensignal.gif" />'
                        WHEN EA.Status = 3 THEN '<img src="../Resources/Image/Redsignal.gif" />'
                        WHEN EA.Status = 4 THEN '<img src="../Resources/Image/Blacksignal.gif" />'
                        WHEN EA.Status = 5 THEN '<img src="../Resources/Image/bluesignal.gif" />'
                        WHEN EA.Status = 6 THEN '<img src="../Resources/Image/Orangesignal.gif" />'
                    END AS [text()]
                FROM Tbl_ExpenseApproval EA
                LEFT OUTER JOIN Tbl_UserMaster UMAP
                    ON EA.UserID = UMAP.UserID
                WHERE EA.IsActive = 1
                  AND EA.ExpenseID = TE.ExpenseID
                ORDER BY EA.LevelNo
                FOR XML PATH(''), TYPE
            ).value('.', 'NVARCHAR(MAX)'),
            1,
            2,
            ' '
        ) AS Level
    ) ApprovalLevel
    OUTER APPLY
    (
        SELECT STUFF
        (
            (
                SELECT
                    ' | ' + CAST(UMAH.Name AS VARCHAR(MAX)) + ' ' +
                    CASE
                        WHEN EA.Status = 1 THEN '<img src="../Resources/Image/Yellowsignal.gif" />'
                        WHEN EA.Status = 2 THEN '<img src="../Resources/Image/Greensignal.gif" />'
                        WHEN EA.Status = 3 THEN '<img src="../Resources/Image/Redsignal.gif" />'
                        WHEN EA.Status = 4 THEN '<img src="../Resources/Image/Blacksignal.gif" />'
                        WHEN EA.Status = 5 THEN '<img src="../Resources/Image/bluesignal.gif" />'
                        WHEN EA.Status = 6 THEN '<img src="../Resources/Image/Orangesignal.gif" />'
                    END AS [text()]
                FROM tbl_ExpenseAcknowledgeH EA
                LEFT OUTER JOIN Tbl_UserMaster UMAH
                    ON EA.UserID = UMAH.UserID
                WHERE EA.ExpenseID = TE.ExpenseID
                ORDER BY EA.LevelNo
                FOR XML PATH(''), TYPE
            ).value('.', 'NVARCHAR(MAX)'),
            1,
            2,
            ' '
        ) AS HardCopyLevel
    ) HardCopyLevel
    OUTER APPLY
    (
        SELECT STUFF
        (
            (
                SELECT
                    ' | ' + CAST(UMAE.Name AS VARCHAR(MAX)) + ' ' +
                    CASE
                        WHEN EA.Status = 1 THEN '- Waiting for Approval'
                        WHEN EA.Status = 2 THEN '- Approved'
                        WHEN EA.Status = 4 THEN '- Raise Question'
                        WHEN EA.Status = 6 THEN '- Next Level'
                    END AS [text()]
                FROM Tbl_ExpenseApproval EA
                LEFT OUTER JOIN Tbl_UserMaster UMAE
                    ON EA.UserID = UMAE.UserID
                WHERE EA.IsActive = 1
                  AND EA.ExpenseID = TE.ExpenseID
                ORDER BY EA.LevelNo
                FOR XML PATH(''), TYPE
            ).value('.', 'NVARCHAR(MAX)'),
            1,
            2,
            ' '
        ) AS LevelExport
    ) ApprovalExport
    ORDER BY P.RowNo;
END
GO

/*
Recommended supporting indexes to validate in a staging environment before applying:

CREATE INDEX IX_Tbl_BriefCodeDetails_ETo_Date_ChildBriefID
ON dbo.Tbl_BriefCodeDetails (ETo_Date, ChildBriefID)
INCLUDE (BriefID, JobCode, BriefCode, Event_Detail, EFrom_Date, Location, Venue);

CREATE INDEX IX_Tbl_Expenses_ChildBriefID_CreatedDate
ON dbo.Tbl_Expenses (ChildBriefID, CreatedDate DESC)
INCLUDE (ExpenseID, ExpenseNo, SubHCopy, RecHCopy, CreatedBy, VoucherNo, VoucherUpdatedBy);

CREATE INDEX IX_Tbl_ExpensesDetail_ExpenseID
ON dbo.Tbl_ExpensesDetail (ExpenseID)
INCLUDE (Amount, Amt, Tax);

CREATE INDEX IX_Tbl_ExpenseApproval_ExpenseID_IsActive_LevelNo
ON dbo.Tbl_ExpenseApproval (ExpenseID, IsActive, LevelNo)
INCLUDE (UserID, Status, AppDate);

CREATE INDEX IX_tbl_ExpenseAcknowledgeH_ExpenseID_LevelNo
ON dbo.tbl_ExpenseAcknowledgeH (ExpenseID, LevelNo)
INCLUDE (UserID, Status);
*/
