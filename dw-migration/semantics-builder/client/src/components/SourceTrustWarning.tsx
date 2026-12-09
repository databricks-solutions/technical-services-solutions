import { useNavigate, useParams } from 'react-router';
import { Alert, Typography } from '@databricks/design-system';
import type { SourceTrust } from '../../../shared/certify';
import { READY_SCORE } from '../../../shared/readiness';
import { useResource } from '../api';
import { subPath } from '../pages/ProjectsPage';

const short = (names: string[]) => names.map((n) => n.split('.').pop()).join(', ');

/** Warns that what is built here uses source tables that are not Ready or not certified. It blocks nothing. */
export function SourceTrustWarning({ projectId }: { projectId: string }) {
  const { parentId = '' } = useParams();
  const navigate = useNavigate();
  const t = useResource<SourceTrust>(`/api/projects/${projectId}/sources/trust`).data;
  if (!t || (!t.notReady.length && !t.uncertified?.length)) return null;
  const href = subPath(parentId, projectId, t.notReady.length ? 'sources' : 'sources?tab=certification');
  return (
    <Alert
      componentId="gsb.source_trust"
      type="warning"
      closable={false}
      message="The source tables are not all Ready and certified"
      description={
        <>
          {t.notReady.length > 0 && `Below a readiness score of ${READY_SCORE}: ${short(t.notReady)}. `}
          {!!t.uncertified?.length && `Not certified: ${short(t.uncertified)}. `}
          The metric view, Genie and dashboards on top of these tables inherit their gaps.{' '}
          <Typography.Link
            componentId="gsb.source_trust.open"
            href={href}
            onClick={(e) => {
              e.preventDefault();
              void navigate(href);
            }}
          >
            Open the sources
          </Typography.Link>
        </>
      }
    />
  );
}
