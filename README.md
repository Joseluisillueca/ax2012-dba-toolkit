# AX 2012 DBA Toolkit

SQL Server scripts for diagnosing and fixing common infrastructure
problems in Microsoft Dynamics AX 2012 environments.

## Why

AX 2012 is out of mainstream support but still runs many businesses.
Public tooling for it is scarce, and the same infrastructure problems
show up again and again. These scripts collect the checks and fixes
I use as an AX administrator, so others don't have to rediscover them.

## Scripts

| Script | What it does | Changes anything? |
|---|---|---|
| [`scripts/tempdb-permissions-check.sql`](scripts/tempdb-permissions-check.sql) | Checks whether the AOS service account has the roles it needs in `tempdb` (they are lost every time SQL Server restarts) and can restore them. | Only if you set `@Fix = 1` |
| [`scripts/log-growth-report.sql`](scripts/log-growth-report.sql) | Reports transaction log size, usage, recovery model, what is blocking log reuse, and the last full and log backups. | No (read-only) |

## Requirements

- Microsoft Dynamics AX 2012 (RTM, R2 or R3)
- SQL Server 2008 R2 or later
- A login with `sysadmin` rights (or at least `VIEW SERVER STATE` for the
  read-only report)

## Usage

1. Open the script in SQL Server Management Studio.
2. Set the variables at the top (service account, database name pattern).
3. Run it and read the result grid and the Messages tab.

## Warning

Test in a non-production environment first. Scripts are read-only by
default; anything that changes the server is behind an explicit flag
and described in the script header.

## Roadmap

- [ ] Service account permission audit
- [ ] Databases-in-recovery status and time remaining
- [ ] Batch job health report
- [ ] Index fragmentation report for the largest AX tables

## Contributing

Issues and pull requests are welcome, especially scripts for problems
you have hit in your own AX 2012 environments.

## License

[MIT](LICENSE)
