
/*
----------------------------------------------------------------------------------------------------
View: Fabric Statistics Operations Run History

Author: Tiago Balabuch
Date Created: 14/03/2025
Last Modified: 14/03/2025
Version: 1.0 
Environment: Microsoft Fabric Warehouse & SQL Endpoints

Purpose:
    This view provides a consolidated view of statistics maintenance execution history
    for monitoring and analysis of Fabric Statistics Operations runs.

Description:
    A view that exposes execution history from the FSO_RunHeader table,
    providing visibility into:
    - Run execution details and duration
    - Configuration parameters used in each run
    - Success/failure counters and performance metrics
    - Execution context and user information

Features:
    - Complete run history with timestamps and duration
    - Parameter visibility for configuration analysis
    - Execution counters for performance monitoring
    - User tracking for audit purposes
    - Easy filtering and reporting capabilities

Usage:
    -- View all runs
    SELECT * FROM dbo.vw_FSO_Runs;
    
    -- Recent runs with errors
    SELECT * FROM dbo.vw_FSO_Runs 
    WHERE CtErrors > 0 AND RunStartTime >= DATEADD(day, -7, GETDATE());
    
    -- Performance analysis
    SELECT AVG(DurationSeconds), AVG(CtProcessed), ExecuteMode
    FROM dbo.vw_FSO_Runs 
    GROUP BY ExecuteMode;

Columns:
    RunId           - Unique identifier for each statistics maintenance run
    RunStartTime    - When the maintenance run was initiated
    RunEndTime      - When the maintenance run completed
    DurationSeconds - Total execution time in seconds
    StartedBy       - User or service that initiated the run
    DaysOldThreshold- Age threshold setting used for the run
    UseFullScan     - Whether FULLSCAN was used (1) or sampling (0)
    SamplePercent   - Sample percentage when not using FULLSCAN
    ExecuteMode     - Execution mode: Execute (1) or Simulate (0)
    Verbose         - Verbose logging setting used
    SchemaFilter    - Schema filter applied (NULL = all schemas)
    TableFilter     - Table filter applied (NULL = all tables)
    CtProcessed     - Number of statistics processed
    CtUpdated       - Number of statistics actually updated
    CtSkipped       - Number of statistics skipped
    CtErrors        - Number of errors encountered

Related Objects:
    - dbo.FSO_RunHeader (base table)
    - dbo.usp_FabricStatsOps_Run (main procedure)
    - dbo.FSO_MaintenanceLog (detailed execution log)

**DISCLAIMER:**
    This script is provided "as is" without any support or guarantee. The user assumes
    all responsibility for its use. It is recommended to thoroughly test and understand
    the script's behavior in a non-production environment before applying it to a
    production system. The author(s) and provider(s) of this script shall not be held
    liable for any damages or losses resulting from its use.

    Always consult your database administrator or performance tuning specialist for guidance on
    statistics management and performance best practices.
----------------------------------------------------------------------------------------------------
*/
CREATE OR ALTER VIEW dbo.vw_FSO_Runs
AS
SELECT
      h.RunId
    , h.StartedAt                     AS RunStartTime
    , h.FinishedAt                    AS RunEndTime
    , h.DurationSeconds
    , h.ExecutedBy                    AS StartedBy

    -- Parameters
    , h.DaysOldThreshold
    , h.UseFullScan
    , h.SamplePercent
    , h.ExecuteMode
    , h.Verbose
    , h.SchemaFilter
    , h.TableFilter

    -- Derived counters
    , h.CtProcessed                   AS CountProcessed
    , h.CtUpdated                     AS CountUpdated
    , h.CtSkipped                     AS CountSkipped
    , h.CtErrors                      AS CountErrors

    -- Optional derived status
    , CASE 
        WHEN h.FinishedAt IS NULL THEN 'Running'
        ELSE 'Completed'
      END AS RunStatus
FROM dbo.FSO_RunHeader AS h;
GO




CREATE OR ALTER VIEW dbo.vw_FSO_RunDetails
AS
SELECT
      ExecutionID
    , RunId
    , SchemaName
    , TableName
    , StatsName
    , SampleMethod

    , StartTime
    , EndTime
    , DATEDIFF(SECOND, StartTime, EndTime) AS DurationSeconds

    , ExecutedBy

    -- Error info
    , ErrorNumber
    , NULLIF(LTRIM(RTRIM(ErrorMessage)), '') AS ErrorMessage
    , CommandExecuted

    -- Optional derived status
    , CASE 
        WHEN ErrorNumber IS NULL THEN 'Success'
        ELSE 'Error'
      END AS Status
FROM dbo.FSO_StatsMaintenanceLog;
GO




CREATE OR ALTER VIEW dbo.vw_FSO_RunErrors
AS
SELECT
      d.ExecutionID
    , d.RunId
    , d.SchemaName
    , d.TableName
    , d.StatsName
    , d.SampleMethod

    , d.StartTime
    , d.EndTime
    , d.DurationSeconds

    , d.ExecutedBy

    , d.ErrorNumber
    , d.ErrorMessage
    , d.CommandExecuted

    , d.Status   -- Optional: remove if not added in vw_FSO_RunDetails
FROM dbo.vw_FSO_RunDetails AS d
WHERE d.ErrorNumber IS NOT NULL;
GO

