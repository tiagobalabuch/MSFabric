# Microsoft Fabric Warehouse T-SQL Scripts

Welcome to this repository of T-SQL scripts specifically designed for use within Microsoft Fabric's Data Warehouse. These scripts are intended to help you manage, query, and optimize your data warehouse workloads.

## Purpose

This repository aims to provide a collection of useful T-SQL scripts for common tasks.

## Content

The repository is organized into directories based on the category of scripts. For example:

* `Schema/`: Contains scripts for schema management.
* `DataManipulation/`: Contains scripts for data manipulation.
* `QueryOptimization/`: Contains scripts for optimizing queries.
* `Security/`: Contains scripts for security related tasks.
* `Monitoring/`: Contains scripts for monitoring.

Each script file includes comments explaining its purpose and usage.

## Workspace monitoring queries

[WarehouseWorkspaceMonitoring.kql](./Monitoring/WarehouseWorkspaceMonitoring.kql) contains 22
read-only KQL queries for health dashboards, latency and failure regressions, CPU attribution,
SLO tracking, missing activity, and workload anomalies. Run one numbered section at a time
in the workspace monitoring database's KQL editor, not the Warehouse SQL editor.
The file includes setup guidance, optional item filtering, and telemetry limitations.
