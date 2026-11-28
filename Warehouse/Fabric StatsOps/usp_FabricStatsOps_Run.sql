/*
----------------------------------------------------------------------------------------------------
Script: Statistics Maintenance Procedure

Author: Tiago Balabuch
Date Created: 14/03/2025
Last Modified: 14/03/2025
Version: 1.0 
Environment: Microsoft Fabric Warehouse & SQL Endpoints

Purpose:
    This procedure maintains table statistics by updating stale or missing statistics
    based on configurable thresholds and sampling methods.

Description:
    A comprehensive statistics maintenance solution that provides:
    - Configurable age-based statistics updates
    - Full scan or percentage-based sampling
    - Execute or simulation modes
    - Comprehensive logging with unique run tracking
    - Schema and table filtering capabilities
    - Detailed progress reporting

Features:
    - Age threshold filtering (updates stats older than N days)
    - Flexible sampling methods (FULLSCAN or percentage-based)
    - Safe simulation mode for testing
    - Complete audit trail with execution history
    - Real-time progress reporting with structured logging
    - Error handling and recovery
    - Exclusion of system-generated statistics

Usage:
    EXEC dbo.usp_FabricStatsOps_Run 
        @DaysOldThreshold = 7,     -- Update stats older than 7 days
        @UseFullScan = 0,          -- Use sampling
        @SamplePercent = 30,       -- 30% sample rate
        @ExecuteMode = 1,          -- Execute (not simulate)
        @Verbose = 1,              -- Detailed output
        @SchemaFilter = 'dbo',     -- Specific schema
        @TableFilter = NULL;       -- All tables

Parameters:
    @DaysOldThreshold - Minimum age in days for statistics to be updated (0 = all)
    @UseFullScan      - Use FULLSCAN (1) or SAMPLE (0)
    @SamplePercent    - Sample percentage when not using FULLSCAN
    @ExecuteMode      - Execute commands (1) or simulate only (0)
    @Verbose          - Enable detailed logging (1) or minimal output (0)
    @SchemaFilter     - Target specific schema or NULL for all
    @TableFilter      - Target specific table or NULL for all

Output:
    - Real-time progress messages with timestamps and run IDs
    - Final summary with execution statistics
    - Complete execution history in FSO_MaintenanceLog table
    - Detailed results when @Verbose = 1

Log Tags:
    INFO       - General informational messages
    SIMULATION - Commands logged but not executed
    EXECUTION  - Actual command execution
    SKIP       - Statistics skipped (too recent or excluded)
    ERROR      - Execution errors
    DONE       - Completion summary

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
CREATE OR ALTER PROCEDURE dbo.usp_FabricStatsOps_Run
    @DaysOldThreshold   INT          = 0,      -- Update stats older than this number of days
    @UseFullScan        BIT          = 0,      -- 1 = FULLSCAN, 0 = SAMPLE
    @SamplePercent      INT          = 20,     -- Used when UseFullScan = 0
    @ExecuteMode        BIT          = 1,      -- 1 = execute, 0 = simulate/log-only
    @Verbose            BIT          = 1,      -- 1 = verbose prints
    @SchemaFilter       VARCHAR(256) = NULL,   -- NULL or schema name
    @TableFilter        VARCHAR(256) = NULL    -- NULL or table name
AS
BEGIN
    SET NOCOUNT ON;

    -----------------------------------------------------------------------------------------
    -- Run context
    -----------------------------------------------------------------------------------------
    DECLARE
        @statsDateNow   DATETIME2(0)     = SYSUTCDATETIME(),
        @RunId          UNIQUEIDENTIFIER = NEWID(),
        @startedAt      DATETIME2(0)     = SYSUTCDATETIME(),
        @executedBy     VARCHAR(256)     = SESSION_USER,
        @executeModeDesc VARCHAR(12)     = CASE WHEN @executeMode = 1 THEN 'EXECUTION' ELSE 'SIMULATION' END;

    DECLARE @LogPrefix NVARCHAR(164) = 'Run ID: ' + CONVERT(VARCHAR(36), @RunId) + + ' | Timestamp: ' + CONVERT(CHAR(19), SYSUTCDATETIME(), 126) + 'Z | ';

    DECLARE @Msg NVARCHAR(MAX);

    -- Tags
    DECLARE @INFO NVARCHAR(10) = N'INFO';
    DECLARE @SIMU NVARCHAR(12) = N'SIMULATION';
    DECLARE @EXEC NVARCHAR(12) = N'EXECUTION';
    DECLARE @SKIP NVARCHAR(10) = N'SKIP';
    DECLARE @ERR  NVARCHAR(10) = N'ERROR';

    -----------------------------------------------------------------------------------------
    -- Initialization: ensure log table exists
    -----------------------------------------------------------------------------------------
    IF OBJECT_ID('dbo.FSO_MaintenanceLog', 'U') IS NULL
    BEGIN
        CREATE TABLE dbo.FSO_MaintenanceLog (
            ExecutionID      BIGINT IDENTITY,
            RunId            UNIQUEIDENTIFIER NULL,
            SchemaName       VARCHAR(256),
            TableName        VARCHAR(256),
            StatsName        VARCHAR(256),
            ExecuteModeDesc  VARCHAR(12),
            CommandExecuted  VARCHAR(4000),
            SampleMethod     VARCHAR(50),
            StartTime        DATETIME2(0),
            EndTime          DATETIME2(0),
            ExecutedBy       VARCHAR(256),
            ErrorNumber      INT,
            ErrorMessage     VARCHAR(4000)
        );

        SET @Msg = @LogPrefix + @INFO + N' | Pre-Initialization | Log table [FSO_MaintenanceLog] created successfully';
        RAISERROR(@Msg, 0, 1) WITH NOWAIT;
    END
    ELSE
    BEGIN
        SET @Msg = @LogPrefix + @INFO + N' | Pre-Initialization | Log table [FSO_MaintenanceLog] already exists — no action taken';
        RAISERROR(@Msg, 0, 1) WITH NOWAIT;
    END

-- Run-level parameters + summary, one row per RunId
IF OBJECT_ID('dbo.FSO_RunHeader', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.FSO_RunHeader
    (
        RunId               UNIQUEIDENTIFIER   NOT NULL,
        StartedAt           DATETIME2(0)       NOT NULL,
        FinishedAt          DATETIME2(0)       NULL,
        ExecutedBy          VARCHAR(256)       NOT NULL,

        -- Parameters captured at start
        DaysOldThreshold    INT                NOT NULL,
        UseFullScan         BIT                NOT NULL,
        SamplePercent       INT                NOT NULL,
        ExecuteMode         BIT                NOT NULL,   -- 1=execute, 0=simulate
        Verbose             BIT                NOT NULL,
        SchemaFilter        VARCHAR(256)       NULL,
        TableFilter         VARCHAR(256)       NULL,

        -- Derived summary populated at end
        CtProcessed         INT                NULL,
        CtUpdated           INT                NULL,
        CtSkipped           INT                NULL,
        CtErrors            INT                NULL,
        DurationSeconds     INT                NULL
    );
        SET @Msg = @LogPrefix + @INFO + N' | Initialization | Log table [FSO_RunHeader] created successfully';
        RAISERROR(@Msg, 0, 1) WITH NOWAIT;
END
ELSE
    BEGIN
        SET @Msg = @LogPrefix + @INFO + N' | Pre-Initialization | Log table [FSO_RunHeader] already exists — no action taken';
        RAISERROR(@Msg, 0, 1) WITH NOWAIT;
    END

    -----------------------------------------------------------------------------------------
    -- Run start + parameters
    -----------------------------------------------------------------------------------------
    /* Insert RunHeader row capturing parameters */
    INSERT INTO dbo.FSO_RunHeader
    (
        RunId, StartedAt, ExecutedBy,
        DaysOldThreshold, UseFullScan, SamplePercent, ExecuteMode, Verbose,
        SchemaFilter, TableFilter
    )
    VALUES
    (
        @RunId, @startedAt, @executedBy,
        @DaysOldThreshold, @UseFullScan, @SamplePercent, @ExecuteMode, @Verbose,
        @SchemaFilter, @TableFilter
    );
    
    SET @Msg = @LogPrefix + @INFO + N' | Initialization | Stats maintenance started';
    RAISERROR(@Msg, 0, 1) WITH NOWAIT;

    SET @Msg = @LogPrefix + @INFO + N' | Parameters | DaysOldThreshold=' + CAST(@DaysOldThreshold AS VARCHAR(12)) +
               N', UseFullScan=' + CAST(@UseFullScan AS VARCHAR(1)) +
               N', SamplePercent=' + CAST(@SamplePercent AS VARCHAR(12)) +
               N', ExecuteMode=' + CAST(@ExecuteMode AS VARCHAR(1)) +
               N', Verbose=' + CAST(@Verbose AS VARCHAR(1)) +
               N', SchemaFilter=' + COALESCE(@SchemaFilter, 'NULL') +
               N', TableFilter=' + COALESCE(@TableFilter, 'NULL') +
               N', StartedBy=' + @executedBy;
    RAISERROR(@Msg, 0, 1) WITH NOWAIT;

    -----------------------------------------------------------------------------------------
    -- Discovery: gather candidate statistics
    -----------------------------------------------------------------------------------------
    DROP TABLE IF EXISTS #StatsToProcess;

    CREATE TABLE #StatsToProcess (
        RowID         INT,
        ObjectID      INT,
        StatsID       INT,
        StatsName     VARCHAR(256),
        ObjectName    VARCHAR(256),
        SchemaName    VARCHAR(256),
        LastStatsDate DATETIME2(0)
    );

    INSERT INTO #StatsToProcess (RowID, ObjectID, StatsID, StatsName, ObjectName, SchemaName, LastStatsDate)
    SELECT
        ROW_NUMBER() OVER (ORDER BY SCHEMA_NAME(o.schema_id), o.name, s.name) AS RowID,
        s.object_id,
        s.stats_id,
        s.name,
        o.name,
        SCHEMA_NAME(o.schema_id),
        STATS_DATE(s.object_id, s.stats_id)
    FROM sys.stats s
    JOIN sys.objects o ON s.object_id = o.object_id
    WHERE o.type = 'U'
      AND s.name NOT LIKE 'ACE-%'                  -- Exclude stats starting with ACE-
      AND s.name NOT IN ('ClusteredIndex')         -- Explicit exclusions
      AND (@SchemaFilter IS NULL OR SCHEMA_NAME(o.schema_id) = @SchemaFilter)
      AND (@TableFilter IS NULL OR o.name = @TableFilter);

    DECLARE @maxRowID INT = (SELECT ISNULL(MAX(RowID),0) FROM #StatsToProcess);
    DECLARE @i INT = 1;

    SET @Msg = @LogPrefix + @INFO + N' | Discovery | Candidate statistics found=' + CAST(@maxRowID AS VARCHAR(12));
    RAISERROR(@Msg, 0, 1) WITH NOWAIT;

    -----------------------------------------------------------------------------------------
    -- Counters
    -----------------------------------------------------------------------------------------
    DECLARE
        @ctProcessed INT = 0,
        @ctUpdated   INT = 0,
        @ctSkipped   INT = 0,
        @ctErrors    INT = 0;

    -----------------------------------------------------------------------------------------
    -- Processing loop
    -----------------------------------------------------------------------------------------
    WHILE @i <= @maxRowID
    BEGIN
        DECLARE
            @ObjectID      INT,
            @StatsID       INT,
            @StatsName     VARCHAR(256),
            @ObjectName    VARCHAR(256),
            @SchemaName    VARCHAR(256),
            @LastStatsDate DATETIME2(0),
            @shouldUpdate  BIT,
            @sqlCommand    NVARCHAR(512),
            @sampleMethod  VARCHAR(50),
            @startTime     DATETIME2(0),
            @endTime       DATETIME2(0),
            @errorNumber   INT,
            @errorMessage  VARCHAR(512),
            @RowContext    NVARCHAR(600);

        SELECT
            @ObjectID      = ObjectID,
            @StatsID       = StatsID,
            @StatsName     = StatsName,
            @ObjectName    = ObjectName,
            @SchemaName    = SchemaName,
            @LastStatsDate = LastStatsDate
        FROM #StatsToProcess
        WHERE RowID = @i;

        IF @ObjectID IS NULL
        BEGIN
            SET @i += 1;
            CONTINUE;
        END

        SET @ctProcessed += 1;
        SET @RowContext = QUOTENAME(@SchemaName) + N'.' + QUOTENAME(@ObjectName) + N' [' + @StatsName + N']';

        IF @Verbose = 1
        BEGIN
            SET @Msg = @LogPrefix + @INFO + N' | Inspect | ' + @RowContext +
                       N' | LastStatsDate=' + COALESCE(CONVERT(VARCHAR(19), @LastStatsDate, 126) + 'Z', 'NULL') +
                       N' | User=' + @executedBy;
            RAISERROR(@Msg, 0, 1) WITH NOWAIT;
        END

        -- Decision: should we update?
        SET @shouldUpdate = 0;
        IF @LastStatsDate IS NULL SET @shouldUpdate = 1;
        ELSE IF DATEDIFF(DAY, @LastStatsDate, @statsDateNow) >= @DaysOldThreshold SET @shouldUpdate = 1;

        IF @shouldUpdate = 0
        BEGIN
            SET @ctSkipped += 1;
            IF @Verbose = 1
            BEGIN
                SET @Msg = @LogPrefix + @SKIP + N' | Decision | Recent statistics — skipping | ' + @RowContext + N' | User=' + @executedBy;
                RAISERROR(@Msg, 0, 1) WITH NOWAIT;
            END
            SET @i += 1;
            CONTINUE;
        END

        -- Command build
        SET @sqlCommand = 'UPDATE STATISTICS ' + QUOTENAME(@SchemaName) + '.' + QUOTENAME(@ObjectName) +
                          ' (' + QUOTENAME(@StatsName) + ')';
        IF @UseFullScan = 1
        BEGIN
            SET @sqlCommand += ' WITH FULLSCAN;';
            SET @sampleMethod = 'FULLSCAN';
        END
        ELSE
        BEGIN
            SET @sqlCommand += ' WITH SAMPLE ' + CAST(@SamplePercent AS VARCHAR(10)) + ' PERCENT;';
            SET @sampleMethod = CAST(@SamplePercent AS VARCHAR(10)) + '% SAMPLE';
        END

        SET @startTime   = SYSUTCDATETIME();
        SET @errorNumber = NULL;
        SET @errorMessage= NULL;

        -- Execute or simulate
        IF @ExecuteMode = 0  -- simulate
        BEGIN
            SET @Msg = @LogPrefix + @SIMU + N' | Command | ' + @RowContext + N' | ' + @sqlCommand + N' | User=' + @executedBy;
            RAISERROR(@Msg, 0, 1) WITH NOWAIT;

            SET @endTime = SYSUTCDATETIME();
            SET @ctUpdated += 1; -- count intended action in simulation
        END
        ELSE                 -- execute
        BEGIN
            BEGIN TRY
                SET @Msg = @LogPrefix + @EXEC + N' | Command | ' + @RowContext + N' | ' + @sqlCommand + N' | User=' + @executedBy;
                RAISERROR(@Msg, 0, 1) WITH NOWAIT;

                EXECUTE sp_executesql @sqlCommand;

                SET @endTime = SYSUTCDATETIME();
                SET @ctUpdated += 1;
            END TRY
            BEGIN CATCH
                SET @errorNumber  = ERROR_NUMBER();
                SET @errorMessage = ERROR_MESSAGE();
                SET @endTime      = SYSUTCDATETIME();
                SET @ctErrors     += 1;

                SET @Msg = @LogPrefix + @ERR + N' | Command | ' + @RowContext +
                           N' | ' + ISNULL(@errorMessage, N'Unknown error') +
                           N' | User=' + @executedBy;
                RAISERROR(@Msg, 0, 1) WITH NOWAIT;
            END CATCH
        END

        -- Insert log row
        INSERT INTO dbo.FSO_MaintenanceLog (
            RunId,
            SchemaName, TableName, StatsName, ExecuteModeDesc,
            CommandExecuted, SampleMethod,
            StartTime, EndTime,
            ExecutedBy, ErrorNumber, ErrorMessage
        )
        VALUES (
            @RunId,
            @SchemaName, @ObjectName, @StatsName, @executeModeDesc,
            @sqlCommand, @sampleMethod,
            @startTime, @endTime,
            @executedBy, @errorNumber, @errorMessage
        );

        IF @Verbose = 1
        BEGIN
            SET @Msg = @LogPrefix + @INFO + N' | InsertLog | Logged result | ' + @RowContext +
                       N' | ErrorNumber=' + COALESCE(CAST(@errorNumber AS NVARCHAR(12)), N'NULL');
            RAISERROR(@Msg, 0, 1) WITH NOWAIT;
        END

        SET @i += 1;
    END

    -----------------------------------------------------------------------------------------
    -- Finalize
    -----------------------------------------------------------------------------------------
    DECLARE @finishedAt DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @durationSeconds VARCHAR(12) = CAST(DATEDIFF(SECOND, @startedAt, @finishedAt) AS VARCHAR(12))

    UPDATE dbo.FSO_RunHeader
    SET FinishedAt      = @finishedAt,
        CtProcessed     = @ctProcessed,
        CtUpdated       = @ctUpdated,
        CtSkipped       = @ctSkipped,
        CtErrors        = @ctErrors,
        DurationSeconds = @durationSeconds --CAST(DATEDIFF(SECOND, @startedAt, @finishedAt) AS VARCHAR(12))
    WHERE RunId = @RunId;

    SET @Msg = @LogPrefix + 'DONE | Finalize | Statistics maintenance completed' +
               ' | Duration='  + @durationSeconds + 's' + -- CAST(DATEDIFF(SECOND, @startedAt, @finishedAt) AS VARCHAR(12)) + 's' +
               ' | Processed=' + CAST(@ctProcessed AS VARCHAR(12)) +
               ' | Updated='   + CAST(@ctUpdated   AS VARCHAR(12)) +
               ' | Skipped='   + CAST(@ctSkipped   AS VARCHAR(12)) +
               ' | Errors='    + CAST(@ctErrors    AS VARCHAR(12)) +
               ' | User='      + @executedBy;
    RAISERROR(@Msg, 0, 1) WITH NOWAIT;

    IF @Verbose = 1
    BEGIN
        -- Snapshot for this run
        SELECT
            h.ExecutionID,
            h.RunId,
            h.SchemaName,
            h.TableName,
            h.StatsName,
            h.SampleMethod,
            h.ExecuteModeDesc,
            h.StartTime,
            h.EndTime,
            DATEDIFF(SECOND, h.StartTime, h.EndTime) AS DurationSeconds,
            h.ExecutedBy,
            h.ErrorNumber,
            h.ErrorMessage,
            h.CommandExecuted
        FROM dbo.FSO_MaintenanceLog AS h
        WHERE h.RunId = @RunId
        ORDER BY h.StartTime DESC;
       END
END
GO