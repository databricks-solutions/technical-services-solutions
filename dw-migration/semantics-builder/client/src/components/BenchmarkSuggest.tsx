import { useState } from 'react';
import { Alert, Button, Checkbox, SparkleIcon, Typography } from '@databricks/design-system';
import type { TestCase } from '../../../shared/designer';
import { api } from '../api';

/** The save schema holds at most this many tests in a version. */
const MAX_TESTS = 20;

/**
 * Suggests benchmarks (tests with an expected value) for the saved version. The expected values come from plain SQL
 * on the source tables, as the user. The user picks which ones become tests.
 */
export function BenchmarkSuggest({
  projectId,
  version,
  tests,
  disabled,
  saving,
  onAdd,
}: {
  projectId: string;
  version: number;
  tests: TestCase[];
  disabled: boolean;
  saving: boolean;
  onAdd: (tests: TestCase[]) => void;
}) {
  const [suggestions, setSuggestions] = useState<TestCase[]>();
  const [picked, setPicked] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string>();
  const room = MAX_TESTS - tests.length;
  const benchmarks = tests.filter((t) => t.expect).length;

  const suggest = () => {
    setBusy(true);
    setError(undefined);
    api<{ suggestions: TestCase[] }>(`/api/projects/${projectId}/designs/${version}/benchmarks`, {}).then(
      (r) => {
        setBusy(false);
        setSuggestions(r.suggestions);
        setPicked(r.suggestions.slice(0, room).map((t) => t.name));
      },
      (err: unknown) => {
        setBusy(false);
        setError((err as Error).message);
      }
    );
  };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
      <div style={{ display: 'flex', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}>
        <Button
          componentId="gsb.designer.suggest_benchmarks"
          icon={<SparkleIcon />}
          loading={busy}
          disabled={disabled || busy || room <= 0}
          onClick={suggest}
        >
          Suggest benchmarks
        </Button>
        <Typography.Text color="secondary">
          {benchmarks} benchmark{benchmarks === 1 ? '' : 's'} now. A benchmark is a test with an expected value: it
          checks the metric view, and it measures the accuracy of Genie.
          {room <= 0 ? ` A version holds at most ${MAX_TESTS} tests.` : ''}
        </Typography.Text>
      </div>
      {error && <Alert componentId="gsb.designer.suggest_error" type="error" closable={false} message={error} />}
      {suggestions && !suggestions.length && (
        <Typography.Text>No new benchmark to suggest for this version.</Typography.Text>
      )}
      {!!suggestions?.length && (
        <>
          <Typography.Text color="secondary">
            The expected values are from plain SQL on the source tables, as of now. Check them, then add the ones you
            trust. On a table that still loads data, a total changes: edit the test to widen its tolerance.
          </Typography.Text>
          <div
            role="group"
            aria-label="Suggested benchmarks"
            style={{ display: 'flex', flexDirection: 'column', gap: 4 }}
          >
            {suggestions.map((t) => (
              <Checkbox
                key={t.name}
                componentId="gsb.designer.suggested_benchmark"
                isChecked={picked.includes(t.name)}
                isDisabled={!picked.includes(t.name) && picked.length >= room}
                onChange={(on) => setPicked((p) => (on ? [...p, t.name] : p.filter((n) => n !== t.name)))}
              >
                {t.name} = {t.expect?.value.toLocaleString()} +/- {t.expect?.tolerancePct}%
              </Checkbox>
            ))}
          </div>
          <div>
            <Button
              componentId="gsb.designer.add_benchmarks"
              type="primary"
              loading={saving}
              disabled={disabled || !picked.length}
              onClick={() => onAdd(suggestions.filter((t) => picked.includes(t.name)))}
            >
              Add {picked.length} benchmark{picked.length === 1 ? '' : 's'} to the tests
            </Button>
          </div>
        </>
      )}
    </div>
  );
}
