-- Run-level parameters + summary, one row per RunId
IF OBJECT_ID('dbo.FSO_RunHeader', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.FSO_RunHeader
    (
        RunId               UNIQUEIDENTIFIER   NOT NULL PRIMARY KEY,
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
END;
GO

-- Per-table stats operation results, one row per table per RunId and per stats name
 IF OBJECT_ID('dbo.FSO_MaintenanceLog', 'U') IS NULL
    BEGIN
        CREATE TABLE dbo.FSO_MaintenanceLog (
            ExecutionID      BIGINT IDENTITY,
            RunId            UNIQUEIDENTIFIER NULL,
            SchemaName       VARCHAR(256),
            TableName        VARCHAR(256),
            StatsName        VARCHAR(256),
            CommandExecuted  VARCHAR(4000),
            SampleMethod     VARCHAR(50),
            StartTime        DATETIME2(0),
            EndTime          DATETIME2(0),
            ExecutedBy       VARCHAR(256),
            ErrorNumber      INT,
            ErrorMessage     VARCHAR(4000)
        );
    END