import type { TestCase } from '../../shared/designer';
import type { MetricView } from '../../shared/metricView';
import { expandedQuery } from './validate';

export const MAX_SUGGESTIONS = 20;
const MAX_MEASURES = 6;
const MAX_DIMENSIONS = 3;
const TOP_VALUES = 3;
const TOLERANCE_PCT = 0.5;
const DATE = /date|time|day|week|month|quarter|year/i;

type Row = (string | null)[];

export interface BenchmarkPlan {
  measures: string[];
  /** One row: the measures over all rows. */
  total: string;
  /** For each dimension: its largest values by the first measure, then the measures. */
  byDimension: { dimension: string; sql: string }[];
}

/**
 * The plain SQL on the source tables that gives the expected values, so a benchmark does not get its answer from
 * the metric view it tests. Null when no measure has plain SQL (window measures only).
 */
export function benchmarkPlan(view: MetricView): BenchmarkPlan | null {
  const query = (dimensions: string[], measures: string[]) =>
    expandedQuery(view, { name: '', dimensions, measures })?.replace(/\nORDER BY ALL LIMIT \d+$/, '') ?? null;
  const measures = view.measures
    .map((m) => m.name)
    .filter((m) => query([], [m]) !== null)
    .slice(0, MAX_MEASURES);
  const total = query([], measures);
  if (!measures.length || !total) return null;
  const byDimension = view.dimensions
    .filter((d) => !DATE.test(d.name) && !DATE.test(d.expr))
    .slice(0, MAX_DIMENSIONS)
    .flatMap((d) => {
      const sql = query([d.name], measures);
      return sql
        ? [{ dimension: d.name, sql: `SELECT * FROM (\n${sql}\n) ORDER BY 2 DESC NULLS LAST LIMIT ${TOP_VALUES}` }]
        : [];
    });
  return { measures, total, byDimension };
}

const number = (v: string | null | undefined) => {
  if (v === null || v === undefined || v.trim() === '') return null;
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
};

/**
 * Benchmarks from the rows of the plan: each measure in total, then each measure for the top values of the
 * dimensions, in turns so every dimension and measure gets some. Tests that exist already are left out.
 */
export function benchmarkTests(
  view: MetricView,
  plan: BenchmarkPlan,
  total: Row,
  byDimension: { dimension: string; rows: Row[] }[],
  existing: TestCase[]
): TestCase[] {
  const label = (fields: { name: string; display_name?: string }[], name: string) =>
    fields.find((f) => f.name === name)?.display_name ?? name;
  const key = (t: TestCase) =>
    [t.measures[0], ...(t.expect?.filters ?? []).map((f) => `${f.dimension}=${f.value}`)].join('|').toLowerCase();
  const taken = new Set(existing.filter((t) => t.expect).map(key));
  const names = new Set(existing.map((t) => t.name.toLowerCase()));
  const out: TestCase[] = [];
  const add = (measure: string, raw: string | null | undefined, filter?: { dimension: string; value: string }) => {
    const value = number(raw);
    if (value === null || out.length >= MAX_SUGGESTIONS) return;
    const what = label(view.measures, measure);
    const name = (
      filter ? `What is ${what} for ${label(view.dimensions, filter.dimension)} ${filter.value}?` : `What is ${what}?`
    ).slice(0, 200);
    const test: TestCase = {
      name,
      dimensions: [],
      measures: [measure],
      expect: { value, tolerancePct: TOLERANCE_PCT, filters: filter ? [filter] : [] },
    };
    if (taken.has(key(test)) || names.has(name.toLowerCase())) return;
    taken.add(key(test));
    names.add(name.toLowerCase());
    out.push(test);
  };

  plan.measures.forEach((m, i) => add(m, total[i]));
  const pairs = byDimension.flatMap(({ dimension, rows }) =>
    rows.flatMap((row) => {
      const value = row[0];
      return value === null || value === undefined || value.length > 500 ? [] : [{ dimension, value, row }];
    })
  );
  for (let turn = 0; turn < plan.measures.length; turn++)
    pairs.forEach((p, i) => {
      const m = (i + turn) % plan.measures.length;
      add(plan.measures[m], p.row[m + 1], { dimension: p.dimension, value: p.value });
    });
  return out;
}
