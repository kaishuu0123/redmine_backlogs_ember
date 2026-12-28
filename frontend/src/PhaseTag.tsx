import { sprintPhase } from './logic';
import type { Labels, Sprint } from './types';

/** スプリントの時期 (開始前・期間中など) を示すタグ */
export function PhaseTag({ sprint, labels }: { sprint: Sprint; labels: Labels }) {
  const phase = sprintPhase(sprint);
  return phase && <small className={`rbx-kind rbx-phase-${phase}`}>{labels[`phase_${phase}`]}</small>;
}
