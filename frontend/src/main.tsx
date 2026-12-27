import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { BacklogApp } from './BacklogApp';
import { TaskboardApp } from './TaskboardApp';
import './styles.css';

const element = document.getElementById('rbx-root');
if (element) {
  const { view, url, base } = element.dataset as { view: string; url: string; base: string };
  createRoot(element).render(
    <StrictMode>
      {view === 'taskboard' ? <TaskboardApp url={url} base={base} /> : <BacklogApp url={url} base={base} />}
    </StrictMode>,
  );
}
