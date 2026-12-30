# GitHub connectivity checklist

Both assessment skills ([pbi-migration-assessment](pbi-migration-assessment) and
[tableau-migration-assessment](tableau-migration-assessment)) read
[uc-semantics-patterns](https://github.com/databricks-solutions/uc-semantics-patterns)
live at each run. They use it for the Automation Uplift section and for the
pattern-based conversion. If Genie Code can't reach the repo, the Uplift section
shows "Pattern repo unavailable — uplift not computed".

Work through the checklist below, top to bottom, until Genie Code can read the repo.

## 1. Workspace and admin setup

| # | Prerequisite | Owner | How to check | To do if it fails |
|---|---|---|---|---|
| 1.1 | The GitHub connector (`system.ai.github`) is available in Genie Code | Workspace admin | Click **+** in the Genie Code prompt bar and open the connectors list | The admin enables or allows the connector. Admins decide which connectors Genie Code can use. |
| 1.2 | The user has permission to use the connector | Workspace admin | The user can see the connector and select it | Grant the user or their group permission to use it (likely through the connector's Unity Catalog permissions). |
| 1.3 | Web search is available in the region (only needed if users paste URLs instead of using the connector) | Admin / account team | Ask Genie Code to open a public URL | If it isn't available yet, use the connector. Web search is rolling out region by region. |

## 2. User's GitHub account

| # | Prerequisite | Owner | How to check | To do if it fails |
|---|---|---|---|---|
| 2.1 | The user has connected their own GitHub account to the connector (one-time sign-in) | User | The connector shows as connected | Click **Connect** and finish the GitHub sign-in. Genie Code can't see anything the user's own account can't see. |
| 2.2 | The GitHub token is valid and has completed single sign-on approval | User | Look for 401/403 errors on a public repo | Reconnect or refresh the token and approve single sign-on for the org. GitHub rejects bad tokens even on public repos. |
| 2.3 | The organization's GitHub Enterprise policy doesn't block outside apps or OAuth | GitHub org admin | Sign-in fails with "contact the org owner" | The org owner approves the Databricks GitHub Connector app. |

## 3. Network

| # | Prerequisite | Owner | How to check | To do if it fails |
|---|---|---|---|---|
| 3.1 | Outbound traffic from serverless compute to `github.com`, `api.github.com` and `raw.githubusercontent.com` is allowed | Account / workspace admin | Run `curl -I https://api.github.com/repos/databricks-solutions/uc-semantics-patterns` in a serverless notebook | Add these domains to the allowed list in the serverless network policy. |
| 3.2 | The organization's firewall, proxy or private connection (Private Link) setup doesn't block GitHub | Network team | Same `curl` test; it times out or returns a proxy error page | Allow the GitHub domains or send them through the proxy. |
| 3.3 | The Git URL allowlist (if there is one) includes GitHub | Workspace admin | **Admin settings → Git folders** | Add `https://github.com/databricks-solutions/`. |
| 3.4 | No rate limiting on anonymous requests | User | The error says "API rate limit exceeded" | Use the signed-in connector (2.1) so requests count against the user's own limit, not the 60-requests-per-hour anonymous limit. |

## Fallback

If none of this can be unblocked, download the repo files, upload them to a
Unity Catalog Volume or a workspace folder, and point Genie Code at that path.
