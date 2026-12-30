# Genie

Solutions and accelerators for building, operating, and optimizing Databricks
Genie spaces. This track covers natural-language data exploration, Genie space
setup, administration patterns, and agent quality/optimization.

## Structure

```
genie/
├── genie-agent-optimization/   # Evaluation & tuning patterns for Genie agent quality
├── genie-agent-scanner/        # Agent Skill that audits & scores a Genie space
└── genie-helpers/              # Standalone notebooks for operating, monitoring & governing Genie spaces
```

## Projects

### [Genie Agent Optimization](./genie-agent-optimization/)

Patterns and tooling to measure and improve Genie agent quality — evaluation
sets, instruction/example tuning, and semantic-layer curation (metric views,
synonyms, descriptions).

### [Genie Agent Scanner](./genie-agent-scanner/)

A portable Agent Skill (`genie-agent-scan-optimize`) that audits a single Genie
space/agent with a deterministic 12-check "IQ scan", scores it 0–12 with a
maturity tier, and then guides approval-gated context fixes through the Genie
REST API — a lightweight, local alternative to the Genie Workbench app. Runs in
Genie Code, Claude Code, and Cursor.

### [Genie Helpers](./genie-helpers/)

A collection of standalone, widget-driven notebooks for operating, monitoring, and governing Genie spaces:

- **Manage Genie Space Permissions** — administer Genie space access via the Permissions API
- **Genie Conversation History Ingestion** — incrementally ingest conversations & messages to a Delta table, plus popular-question and AI topic-clustering analytics
- **Genie Feedback Extraction** — incrementally extract POSITIVE/NEGATIVE user feedback
- **Genie Reasoning Process Logger** — log the full step-by-step Genie reasoning process (reasoning, SQL, results, final answer)
- **Genie Space Conversation Duration Logger** — capture per-message latency with a three-stage timing breakdown
- **UC Governance Explorer – Tags, Comments & Lineage** — explore Unity Catalog tags, comments & lineage to prepare data for Genie
- **LLM Column Comment Generator** — auto-generate missing column comments with an LLM via `ai_query`

See [genie-helpers/README.md](./genie-helpers/README.md) for per-notebook details.
