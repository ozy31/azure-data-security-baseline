# Runbook: storage mass-read alert

The `storage-mass-read` rule fires when one identity reads more blobs than
`mass_read_threshold` in 15 minutes. Shared keys and SAS are off, so every
read has a named Entra identity behind it.

## 1. Who is it? (5 minutes)

```kusto
StorageBlobLogs
| where TimeGenerated > ago(1h)
| where OperationName == "GetBlob" and StatusCode == 200
| summarize reads = count(), bytes = sum(ResponseBodySize), containers = make_set(split(Uri, "/")[3])
    by RequesterObjectId, CallerIpAddress
| order by reads desc
```

Map `RequesterObjectId` to a name in Entra ID.

## 2. Expected or not?

| Caller | Likely | Action |
|---|---|---|
| Databricks Access Connector, during a scheduled job | Backfill or full refresh | Confirm with the job owner, tune the threshold or exclude the job window |
| Purview scanner | Scheduled scan | Confirm the scan schedule |
| A user, or an identity outside its normal zone | Possible exfiltration | Go to step 3 |
| Caller IP outside the VNet ranges | Should be impossible (public access off) | Go to step 3 and check network settings |

## 3. Contain

- Remove the identity's role assignment on the container (data-lake module
  grants per container, so this is narrow).
- For a user: revoke sessions, disable sign-in until reviewed.
- Keep the logs: export the query result to the incident ticket.

## 4. Assess

- Which zone? `raw` holds unmasked PII; `curated` and `consumption` are masked
  or tokenised (docs/pii.md). A read of `raw` is the serious case.
- Personal data read by someone without a reason: legal assesses a GDPR
  breach notification (72 hours from awareness).

## 5. Tune

A rule that fires on every backfill gets ignored. After each false positive,
adjust `mass_read_threshold` from a baseline or add the job identity to an
exclusion, through a pull request.
