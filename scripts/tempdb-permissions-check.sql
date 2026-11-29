/*
    tempdb-permissions-check.sql
    AX 2012 DBA Toolkit - https://github.com/Joseluisillueca/ax2012-dba-toolkit

    PROBLEM
        tempdb is rebuilt every time SQL Server restarts, so any user or
        role membership created in it is lost. If the AOS service account
        is not restored in tempdb, AX fails with errors such as
        "CREATE TABLE permission denied in database 'tempdb'".

    WHAT THIS SCRIPT DOES
        Checks that the AOS service account exists as a user in tempdb and
        is a member of db_datareader, db_datawriter and db_ddladmin.
        With @Fix = 1 it creates the user and adds the missing roles.

    CHANGES ANYTHING?
        Only when @Fix = 1. With @Fix = 0 (default) it is read-only.

    NOTE
        The fix lasts until the next SQL Server restart. AX setup normally
        installs a startup procedure (CREATETEMPDBPERMISSIONS) that reapplies
        these permissions; if you hit this problem after every restart,
        check that the procedure exists and is marked to run at startup.

    REQUIREMENTS
        SQL Server 2008 R2 or later. Run as sysadmin.
*/

USE tempdb;
SET NOCOUNT ON;

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
DECLARE @AosAccount sysname = N'DOMAIN\aos_service';  -- AOS service account
DECLARE @Fix        bit     = 0;                      -- 1 = apply the fix
---------------------------------------------------------------------------

DECLARE @Sid      varbinary(85) = SUSER_SID(@AosAccount);
DECLARE @UserName sysname;
DECLARE @Sql      nvarchar(max);
DECLARE @Role     sysname;

IF @Sid IS NULL
BEGIN
    RAISERROR(N'Login "%s" was not found on this server. Check @AosAccount.', 16, 1, @AosAccount);
    RETURN;
END;

IF IS_SRVROLEMEMBER(N'sysadmin', @AosAccount) = 1
BEGIN
    PRINT N'The account is a member of sysadmin: it already has full access to tempdb. Nothing to do.';
    RETURN;
END;

DECLARE @Required TABLE (RoleName sysname PRIMARY KEY);
INSERT INTO @Required (RoleName)
VALUES (N'db_datareader'), (N'db_datawriter'), (N'db_ddladmin');

SELECT @UserName = dp.name
FROM sys.database_principals AS dp
WHERE dp.sid = @Sid;

---------------------------------------------------------------------------
-- Fix (only when requested)
---------------------------------------------------------------------------
IF @Fix = 1
BEGIN
    IF @UserName IS NULL
    BEGIN
        SET @Sql = N'CREATE USER ' + QUOTENAME(@AosAccount)
                 + N' FOR LOGIN ' + QUOTENAME(@AosAccount) + N';';
        EXEC sys.sp_executesql @Sql;
        SET @UserName = @AosAccount;
        PRINT N'Created user in tempdb: ' + @UserName;
    END;

    DECLARE MissingRoles CURSOR LOCAL FAST_FORWARD FOR
        SELECT r.RoleName
        FROM @Required AS r
        WHERE NOT EXISTS (
            SELECT 1
            FROM sys.database_role_members AS rm
            JOIN sys.database_principals AS rp ON rp.principal_id = rm.role_principal_id
            JOIN sys.database_principals AS mp ON mp.principal_id = rm.member_principal_id
            WHERE rp.name = r.RoleName
              AND mp.sid  = @Sid
        );

    OPEN MissingRoles;
    FETCH NEXT FROM MissingRoles INTO @Role;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        -- sp_addrolemember is used for compatibility with SQL Server 2008 R2
        EXEC sys.sp_addrolemember @rolename = @Role, @membername = @UserName;
        PRINT N'Added to role: ' + @Role;
        FETCH NEXT FROM MissingRoles INTO @Role;
    END;
    CLOSE MissingRoles;
    DEALLOCATE MissingRoles;
END;

---------------------------------------------------------------------------
-- Report
---------------------------------------------------------------------------
SELECT
    @AosAccount                                   AS AosAccount,
    ISNULL(@UserName, N'(no user in tempdb)')     AS TempdbUser,
    r.RoleName                                    AS RequiredRole,
    CASE WHEN EXISTS (
             SELECT 1
             FROM sys.database_role_members AS rm
             JOIN sys.database_principals AS rp ON rp.principal_id = rm.role_principal_id
             JOIN sys.database_principals AS mp ON mp.principal_id = rm.member_principal_id
             WHERE rp.name = r.RoleName
               AND mp.sid  = @Sid
         )
         THEN N'OK' ELSE N'MISSING'
    END                                           AS Status
FROM @Required AS r
ORDER BY r.RoleName;

IF @Fix = 0
    PRINT N'Read-only run. Set @Fix = 1 to create the user and add the missing roles.';
