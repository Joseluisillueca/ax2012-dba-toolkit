/*
    log-growth-report.sql
    AX 2012 DBA Toolkit - https://github.com/Joseluisillueca/ax2012-dba-toolkit

    PROBLEM
        AX databases in FULL recovery model without regular log backups
        grow their transaction log until the disk is full.

    WHAT THIS SCRIPT DOES
        Result 1: one row per database with recovery model, log size and
                  usage, what is preventing log reuse, and the last full
                  and log backups.
        Result 2: the log files behind those databases, with their size,
                  autogrowth setting and maximum size.

    HOW TO READ IT
        - RecoveryModel = FULL and LastLogBackup = NULL (or very old):
          the log will never be truncated. Schedule log backups, or
          switch to SIMPLE if point-in-time restore is not required.
        - LogReuseWait tells you why the log cannot be reused right now
          (LOG_BACKUP, ACTIVE_TRANSACTION, REPLICATION, ...).

    CHANGES ANYTHING?
        No. Read-only.

    REQUIREMENTS
        SQL Server 2008 R2 or later. VIEW SERVER STATE permission.
*/

SET NOCOUNT ON;

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
DECLARE @DatabaseLike sysname = N'%';   -- e.g. N'MicrosoftDynamicsAX%'
---------------------------------------------------------------------------

IF OBJECT_ID(N'tempdb..#LogSpace') IS NOT NULL
    DROP TABLE #LogSpace;

CREATE TABLE #LogSpace (
    DatabaseName    sysname NOT NULL,
    LogSizeMB       float   NOT NULL,
    LogSpaceUsedPct float   NOT NULL,
    Status          int     NOT NULL
);

INSERT INTO #LogSpace (DatabaseName, LogSizeMB, LogSpaceUsedPct, Status)
EXEC (N'DBCC SQLPERF(LOGSPACE) WITH NO_INFOMSGS;');

-- Result 1: databases
SELECT
    d.name                                              AS DatabaseName,
    d.recovery_model_desc                               AS RecoveryModel,
    d.log_reuse_wait_desc                               AS LogReuseWait,
    CAST(ls.LogSizeMB AS decimal(18, 1))                AS LogSizeMB,
    CAST(ls.LogSpaceUsedPct AS decimal(5, 1))           AS LogUsedPct,
    bk.LastFullBackup,
    bk.LastLogBackup,
    CASE
        WHEN d.recovery_model_desc <> N'SIMPLE' AND bk.LastLogBackup IS NULL
            THEN N'No log backup on record: log will keep growing'
        WHEN d.recovery_model_desc <> N'SIMPLE'
             AND bk.LastLogBackup < DATEADD(DAY, -1, GETDATE())
            THEN N'Last log backup is older than 24 hours'
        ELSE N''
    END                                                 AS Warning
FROM sys.databases AS d
JOIN #LogSpace AS ls
    ON ls.DatabaseName = d.name
LEFT JOIN (
    SELECT
        b.database_name,
        MAX(CASE WHEN b.type = 'D' THEN b.backup_finish_date END) AS LastFullBackup,
        MAX(CASE WHEN b.type = 'L' THEN b.backup_finish_date END) AS LastLogBackup
    FROM msdb.dbo.backupset AS b
    GROUP BY b.database_name
) AS bk
    ON bk.database_name = d.name
WHERE d.name LIKE @DatabaseLike
ORDER BY ls.LogSizeMB DESC;

-- Result 2: log files
SELECT
    DB_NAME(mf.database_id)                             AS DatabaseName,
    mf.name                                             AS LogicalFileName,
    mf.physical_name                                    AS PhysicalFileName,
    CAST(mf.size * 8.0 / 1024 AS decimal(18, 1))        AS SizeMB,
    CASE
        WHEN mf.growth = 0 THEN N'Disabled'
        WHEN mf.is_percent_growth = 1
            THEN CAST(mf.growth AS nvarchar(10)) + N' %'
        ELSE CAST(CAST(mf.growth * 8.0 / 1024 AS decimal(18, 1)) AS nvarchar(20)) + N' MB'
    END                                                 AS Autogrowth,
    CASE
        WHEN mf.max_size = -1 OR mf.max_size = 268435456 THEN N'Unlimited'
        ELSE CAST(CAST(mf.max_size * 8.0 / 1024 AS decimal(18, 1)) AS nvarchar(20)) + N' MB'
    END                                                 AS MaxSize
FROM sys.master_files AS mf
WHERE mf.type_desc = N'LOG'
  AND DB_NAME(mf.database_id) LIKE @DatabaseLike
ORDER BY mf.size DESC;

DROP TABLE #LogSpace;
