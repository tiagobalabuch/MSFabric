# SQL analytics endpoint metadata sync upgrade

These notebooks upgrade Microsoft Fabric SQL analytics endpoints from metadata sync architecture **V1 to V2**. They check readiness, submit approved upgrades, and verify the results. They do not refresh data or fix Delta tables.

## How the notebooks fit together

| Notebook | Purpose |
| --- | --- |
| [sql-endpoint-upgrade-workflow.ipynb](./sql-endpoint-upgrade-workflow.ipynb) | **Start here.** Select endpoints and run the assessment, approval, upgrade, and validation steps. |
| [sql-endpoint-upgrade-engine.ipynb](./sql-endpoint-upgrade-engine.ipynb) | Implements the upgrade logic, safety checks, audit history, and reports. |
| [rest-api-foundation.ipynb](./rest-api-foundation.ipynb) | Provides authentication, throttling retries, operation polling, and pagination for Fabric REST calls. |

The workflow loads the engine with `%run`; the engine loads the REST foundation. Loading these dependencies alone does not call APIs or start an upgrade.

```mermaid
flowchart LR
    W["Workflow<br/>Operator steps"] --> E["Engine<br/>Checks and upgrade logic"]
    E --> F["REST foundation<br/>Requests and polling"]
    F <--> API["Fabric REST API"]
    E --> A[("Lakehouse<br/>Audit history")]
```

## Setup

1. Import all three notebooks into the **same Fabric workspace**, keeping their filename stems as notebook item names.
2. Open [sql-endpoint-upgrade-workflow.ipynb](./sql-endpoint-upgrade-workflow.ipynb) in a Fabric Spark session.
3. Attach an **audit lakehouse as the default lakehouse**. Its `dbo` schema must exist; the engine creates or verifies `dbo.md_sync_upgrade_audit`.
4. Ensure you have permission to access the endpoints, run the APIs, and create/read/append the audit table.
5. Use **one operator per endpoint** and obtain maintenance approval before upgrading.

Authentication uses the Fabric notebook identity through `notebookutils`; no manually supplied token is needed.

## Run the upgrade

Run the workflow cells in order, reviewing each stage before continuing.

### 1. Select endpoints

Replace the example workspace ID:

```python
WORKSPACE_IDS = ["<workspace-guid>"]
SQL_ENDPOINT_IDS = []
```

An empty `SQL_ENDPOINT_IDS` selects all discovered endpoints in those workspaces. To narrow the scope, supply **SQL endpoint IDs, not Lakehouse IDs**.

### 2. Initialize and review

- `initialize_upgrade_audit()` prepares audit storage and prints the run ID and destination.
- `review_upgrade_targets()` discovers endpoints and displays the selected scope.
- `check_current_versions()` checks migration status. Clean idle V2 endpoints are skipped; active or invalid states block new submissions.

### 3. Assess readiness

Run `run_preflight_assessments()` and review table counts and blockers. All evaluated tables must be eligible, with a nonzero count and no blockers.

Fix issues outside the notebook, then rerun preflight before submitting an upgrade. Keep table definitions and scope unchanged through validation.

### 4. Approve and submit

After reviewing readiness and obtaining approval, set `CONFIRM_UPGRADE = True` and run `submit_approved_upgrades()`.

The engine rechecks readiness and audit history, saves the upgrade intent, and submits the request. **Save the run ID and operation IDs. Submit only once.**

### 5. Track and validate

- `track_submitted_upgrades()` polls accepted operations or reuses retained results.
- `validate_upgrade_completion()` checks table results against preflight counts and refreshes endpoint status.

Completion requires unique, error-free V2 table results, matching counts, and a clean idle V2 endpoint. Optional `EXPECTED_TABLES` adds a table-identity check; it does not filter the upgrade.

API validation does not prove data freshness. Check synchronization health, representative queries, and downstream consumers separately.

## Reports and safe recovery

Use `show_results(details=True)` to redisplay retained results without API calls or audit writes.

| Situation | What to do |
| --- | --- |
| Tracking times out | Rerun tracking, **not submission**. |
| The session restarts | Use the workflow's recovery appendix with the original run ID, endpoint path, and accepted operation ID when applicable. Recovery resumes the original attempt without another upgrade POST. |
| An upgrade fails or remains partially migrated | Follow the controlled retry appendix. Authorization, fresh preflight, and separate upgrade approval are required. |
| Submission outcome is unknown or audit evidence conflicts | Stop and investigate; do not resubmit. |

Keep the **same audit lakehouse and table across sessions**. Audit failures stop operational actions. Never delete audit history or clear submission state to bypass checks; the audit guard does not prevent concurrent operators.
