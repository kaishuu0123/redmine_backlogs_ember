/** 現在のオン・オフが見た目で分かる切り替えスイッチ */
export function Switch({ label, checked, onChange }: { label: string; checked: boolean; onChange: () => void }) {
  return (
    <button type="button" role="switch" aria-checked={checked} className="rbx-switch" onClick={onChange}>
      {label}
      <span className="rbx-switch-track" aria-hidden="true" />
      <span className="rbx-switch-state" aria-hidden="true">
        {checked ? 'ON' : 'OFF'}
      </span>
    </button>
  );
}
