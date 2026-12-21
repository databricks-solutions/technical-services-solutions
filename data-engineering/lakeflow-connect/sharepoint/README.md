# Lakeflow Connect: SharePoint Ingestion Pipelines (Code)

Notebook that creates [Lakeflow Connect SharePoint](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint) ingestion pipelines **in code** through the Pipelines REST API (`POST /api/2.0/pipelines`). It covers two cases where the pipeline wizard in the UI falls short:

| Cell | Source                                | Destination                                   |
| ---- | ------------------------------------- | --------------------------------------------- |
| 1    | SharePoint **document library / folder** | One Delta table with the parsed files       |
| 2    | SharePoint **list**                   | One Delta table with the list items           |

> **Disclaimer:** This is a workaround for features that are still in **Beta / Preview**: the `FILE` data type, SharePoint list ingestion, and the `PREVIEW` pipeline channel. The connector's behavior, API fields, and UI support may change as these features move to General Availability (GA). The workaround may then stop being needed. Before you use the notebook, check the [SharePoint connector documentation](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint) for the current status.

## When to Use It

**Symptom 1: files.** The wizard fails on a document library with:

```
UNSUPPORTED_FILE_TYPE: The data type FILE is not supported
```

The wizard ingests files with the `FILE` format by default. `FILE` is in **Beta** and only works when the FILE type preview is enabled for the workspace. You can fix this in either of two ways:

- **Enable the preview.** Once the FILE type preview is enabled for the workspace, the UI wizard works for libraries with files. If you can't find the preview in the workspace, contact your Databricks account team. According to the docs, a pipeline that uses `format: "FILE"` also needs the `databricks.filespace-preview` table property set to a Unity Catalog volume path. See [Ingest files as the FILE type (Beta)](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint-pipeline).
- **Use this notebook.** Cell 1 sets an explicit `format`, such as `CSV`, `EXCEL`, `JSON`, `XML`, `PARQUET`, `AVRO`, or `ORC`. Use `BINARYFILE` for raw PDF and DOCX files. This works without the preview.

**Symptom 2: lists.** SharePoint list ingestion is in **Beta**. The docs only show it in notebook and Declarative Automation Bundles examples, because the wizard only configures file ingestion. Cell 2 creates a list pipeline with `entity_type: LIST` on the `PREVIEW` channel.

> Note that `entity_type: "FILE"` and `format: "FILE"` are different settings. `entity_type: "FILE"` tells the connector to ingest files rather than lists, and it is correct in Cell 1. `format: "FILE"` is the Beta data type that causes the error above.

## Prerequisites

- Unity Catalog and serverless compute are enabled in the workspace.
- A SharePoint **Unity Catalog connection** already exists (**Catalog → External data → Connections**). See [Configure OAuth for SharePoint ingestion](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint-source-setup-overview) and [Create a SharePoint connection](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint-connection). An admin needs to create it first when you author pipelines through the API.
- Permissions:
  - `USE CONNECTION` (or `ALL PRIVILEGES`) on the connection.
  - `USE CATALOG` on the target catalog.
  - `USE SCHEMA` + `CREATE TABLE` on the destination schema, or `CREATE SCHEMA` on the catalog.
- The pipeline schema and the destination schema (`bronze` by default) exist in the target catalog.

## Quick Start

1. Import `sharepoint-ingestion-pipelines.ipynb` into your workspace.
2. In the `CONFIGURATION` block of the cell you need, set these values:

   | Variable              | Meaning                                                                 |
   | --------------------- | ----------------------------------------------------------------------- |
   | `PIPELINE_NAME`       | Name of the pipeline to create                                          |
   | `CONNECTION_NAME`     | Name of the SharePoint UC connection                                    |
   | `CATALOG`             | Catalog for the pipeline and the destination table                      |
   | `PIPELINE_SCHEMA`     | Schema where the pipeline (event log) lives                             |
   | `DEST_SCHEMA` / `DEST_TABLE` | Destination of the ingested data                                 |
   | `SHAREPOINT_URL`      | *(Cell 1)* URL of the library or folder                                 |
   | `FILE_FORMAT`         | *(Cell 1)* `CSV`, `EXCEL`, `JSON`, `XML`, `PARQUET`, `AVRO`, `ORC`, or `BINARYFILE` |
   | `SHAREPOINT_LIST_URL` | *(Cell 2)* URL of the list                                              |

3. Run the cell. It prints the new `pipeline_id`. Each run creates a **new** pipeline, so don't re-run a cell to change settings. Edit the existing pipeline or delete it first.
4. Open **Jobs & Pipelines**, select the pipeline, and click **Start** to run the first update. To refresh on a schedule, add a schedule to the pipeline or a job with a pipeline task.

### SharePoint URL Formats

Copy URLs from the browser's address bar. Spaces are encoded as `%20`.

| Target   | URL pattern                                                                 |
| -------- | --------------------------------------------------------------------------- |
| Library  | `https://<tenant>.sharepoint.com/sites/<site>/Shared%20Documents`           |
| Folder   | `https://<tenant>.sharepoint.com/sites/<site>/Shared%20Documents/<folder>`  |
| List     | `https://<tenant>.sharepoint.com/sites/<site>/Lists/<list>` (drop the trailing `/AllItems.aspx`) |

## Pipeline Spec

Each cell sends one of these specs to the Pipelines API:

```python
# Cell 1: document library / folder
"connector_options": {
    "sharepoint_options": {
        "entity_type": "FILE",             # ingest files (not lists)
        "url": SHAREPOINT_URL,
        "file_ingestion_options": {
            "format": FILE_FORMAT,         # explicit format, not "FILE"
            "schema_evolution_mode": "NONE"
        }
    }
}

# Cell 2: list
"connector_options": {
    "sharepoint_options": {
        "entity_type": "LIST",             # no file_ingestion_options for lists
        "url": SHAREPOINT_LIST_URL
    }
}
```

Both specs use `"channel": "PREVIEW"`, as the SharePoint connector docs require.

Cell 1 sets `schema_evolution_mode: "NONE"`. The connector default is `ADD_NEW_COLUMNS_WITH_TYPE_WIDENING`, and the other options are `ADD_NEW_COLUMNS`, `RESCUE`, and `FAIL_ON_NEW_COLUMNS`. Change it if the files' columns change over time. See the [connector reference](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint-reference).

## Extending

- **Several libraries or lists in one pipeline.** Add more entries to `ingestion_definition.objects`.
- **All lists in a site.** Use a `schema` object with the site URL instead of a `table` object. Each list becomes a table named `<listName>_<listId>`.
- **Filters, schema hints, and format options.** Add `file_filters`, `schema_hints`, or `format_options` under `file_ingestion_options`.
- **Column names with invalid characters.** If you hit `DELTA_INVALID_CHARACTERS_IN_COLUMN_NAMES`, set `delta.columnMapping.mode` to `name` in the table's `table_configuration.table_properties`.

See [Ingest data from SharePoint](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint-pipeline) for the full spec, including the Declarative Automation Bundles variant.

## References

- [SharePoint connector overview](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint)
- [Ingest data from SharePoint](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint-pipeline)
- [SharePoint connector reference](https://docs.databricks.com/aws/en/ingestion/lakeflow-connect/sharepoint-reference)
