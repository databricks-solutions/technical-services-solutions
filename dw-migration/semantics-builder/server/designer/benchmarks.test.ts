import { describe, expect, it } from 'vitest';
import type { MetricView } from '../../shared/metricView';
import { benchmarkPlan, benchmarkTests } from './benchmarks';

const view = {
  version: '1.1',
  source: 'main.sales.orders',
  dimensions: [
    { name: 'region', expr: 'source.region', display_name: 'Region' },
    { name: 'order_month', expr: "DATE_TRUNC('MONTH', source.order_date)" },
  ],
  measures: [
    { name: 'revenue', expr: 'SUM(source.amount)', display_name: 'Revenue' },
    { name: 'orders', expr: 'COUNT(1)' },
    { name: 'running', expr: 'SUM(source.amount)', window: [{ order: 'order_month', range: 'cumulative' }] },
  ],
} as MetricView;

describe('benchmarkPlan', () => {
  it('uses plain SQL on the source, skips window measures and date dimensions', () => {
    const plan = benchmarkPlan(view)!;
    expect(plan.measures).toEqual(['revenue', 'orders']);
    expect(plan.total).toContain('FROM `main`.`sales`.`orders` AS source');
    expect(plan.total).not.toContain('ORDER BY');
    expect(plan.byDimension.map((d) => d.dimension)).toEqual(['region']);
    expect(plan.byDimension[0].sql).toMatch(/ORDER BY 2 DESC NULLS LAST LIMIT 3$/);
  });

  it('is null when no measure has plain SQL', () => {
    expect(benchmarkPlan({ ...view, measures: [view.measures[2]] })).toBeNull();
  });
});

describe('benchmarkTests', () => {
  const plan = benchmarkPlan(view)!;
  const rows = [
    {
      dimension: 'region',
      rows: [
        ['EMEA', '70', '7'],
        [null, '5', '1'],
        ['APAC', '30', 'x'],
      ],
    },
  ];

  it('makes a total and a filtered benchmark for each measure, with the expected value', () => {
    const tests = benchmarkTests(view, plan, ['100', '10'], rows, []);
    expect(tests.map((t) => t.name)).toEqual([
      'What is Revenue?',
      'What is orders?',
      'What is Revenue for Region EMEA?',
      'What is orders for Region EMEA?',
      'What is Revenue for Region APAC?',
    ]);
    expect(tests[2]).toEqual({
      name: 'What is Revenue for Region EMEA?',
      dimensions: [],
      measures: ['revenue'],
      expect: { value: 70, tolerancePct: 0.5, filters: [{ dimension: 'region', value: 'EMEA' }] },
    });
  });

  it('leaves out a benchmark that exists already', () => {
    const existing = [
      {
        name: 'Total revenue',
        dimensions: [],
        measures: ['revenue'],
        expect: { value: 1, tolerancePct: 1, filters: [] },
      },
    ];
    const tests = benchmarkTests(view, plan, ['100', '10'], [], existing);
    expect(tests.map((t) => t.measures[0])).toEqual(['orders']);
  });
});
