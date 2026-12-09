# Data flows: what happens on each request

Two walk-throughs that show how the controls in this repo work together.
Each step names the control and where it is set.

## A query to the database

An application on AKS reads customer rows from PostgreSQL (the same path
applies to Azure SQL).

| # | Step | Control | Where |
|---|---|---|---|
| 1 | The pod asks Entra ID for a token with its workload identity | No password or connection string in the app | AKS workload identity (outside this repo) |
| 2 | The app resolves `psql-demo-data.postgres.database.azure.com` | Private DNS returns a private IP inside the VNet | `examples/complete`: private DNS zones |
| 3 | TLS handshake, then the token is sent as the password | TLS 1.2+, secure transport required, Entra-only auth | `postgres`: server parameters, `authentication` block |
| 4 | The server maps the token to a database role | `GRANT`s per role, row-level security where needed | Schema migrations (outside this repo) |
| 5 | Pages are read from disk | Data encryption key unwrapped with the CMK in Key Vault | `postgres` + `key-vault` |
| 6 | Rows are returned | – | – |
| 7 | The access is recorded | pgaudit, connection logs, Key Vault audit logs, `alerts` rules | `postgres`, `key-vault`, `alerts` |

## A read from the data lake

A Databricks job reads a curated table on ADLS Gen2.

| # | Step | Control | Where |
|---|---|---|---|
| 1 | Unity Catalog asks Entra ID for a token for the Access Connector | Managed identity, no storage key | `databricks`: Access Connector |
| 2 | The cluster resolves `<account>.dfs.core.windows.net` | Private endpoint for `dfs` | `storage`: `hns_enabled`, dfs private endpoint |
| 3 | The request carries `Authorization: Bearer <token>` | Shared keys disabled; account SAS cannot work | `storage` |
| 4 | Storage checks RBAC, then ACLs | Data role at container scope; folder ACLs | `data-lake` |
| 5 | Storage decrypts the blocks | Encryption with the CMK, plus infrastructure encryption | `storage` + `key-vault` |
| 6 | Data is returned to the cluster | Cluster has no public IP; traffic stays in the VNet | `databricks`: Secure Cluster Connectivity |
| 7 | The access is recorded | Storage audit logs, `storage-mass-read` alert, Defender for Storage | `storage`, `alerts`, `defender` |

### Sharing a file with someone outside

With shared keys disabled, the only SAS that still works is a **user
delegation SAS**: it is signed with an Entra ID credential, is limited to
seven days, and is revoked by revoking that identity's delegation key. Prefer
it, with the shortest expiry and narrowest scope that does the job.
