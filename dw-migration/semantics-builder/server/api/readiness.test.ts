import { describe, expect, it } from 'vitest';
import { buildView, joinGroups, mapLimit } from './readiness';

describe('mapLimit', () => {
  it('keeps the order and never runs more than the limit at once', async () => {
    let running = 0;
    let most = 0;
    const out = await mapLimit([30, 10, 20, 5, 15], 2, async (ms) => {
      most = Math.max(most, ++running);
      await new Promise((r) => setTimeout(r, ms));
      running--;
      return ms * 2;
    });
    expect(out).toEqual([60, 20, 40, 10, 30]);
    expect(most).toBe(2);
  });
});

describe('buildView', () => {
  it('gives the score now and the score once the open fixes run', () => {
    const profile = {
      fullName: 'a.b.orders',
      comment: '',
      columns: [{ name: 'order_id', type: 'bigint', comment: '' }],
      primaryKey: [],
      foreignKeys: [],
    };
    const source = {
      id: 's1',
      full_name: 'a.b.orders',
      role: 'fact' as const,
      report_id: 'r1',
      score: 0,
      checks: [],
      assessment: null,
      profile,
      created_at: new Date(0),
    };
    const rec = (id: string, status: 'proposed' | 'rejected', effect: object) => ({
      id,
      full_name: 'a.b.orders',
      kind: 'table_comment' as const,
      title: '',
      rationale: null,
      statements: [],
      status,
      error: null,
      decided_by: null,
      decided_at: null,
      effect,
    });
    const view = buildView(
      [source],
      [
        rec('1', 'proposed', { tableComment: true, columns: ['order_id'] }),
        rec('2', 'proposed', { primaryKey: ['order_id'] }),
        rec('3', 'rejected', { primaryKey: ['order_id'] }),
      ],
      null
    );
    expect(view.score!.score).toBeLessThan(80);
    expect(view.score!.potential).toBe(100);
    expect(buildView([source], [rec('3', 'rejected', { primaryKey: ['order_id'] })], null).score!.potential).toBe(
      view.score!.score
    );
  });
});

describe('joinGroups', () => {
  it('groups tables by joins, largest first', () => {
    const links = [
      { from: 'a.b.lineitem', column: 'l_orderkey', to: 'a.b.orders', refColumn: 'o_orderkey' },
      { from: 'a.b.orders', column: 'o_custkey', to: 'a.b.customer', refColumn: 'c_custkey' },
    ];
    expect(joinGroups(['a.b.customer', 'a.b.trips', 'a.b.orders', 'a.b.lineitem'], links)).toEqual([
      ['a.b.customer', 'a.b.orders', 'a.b.lineitem'],
      ['a.b.trips'],
    ]);
  });
});
