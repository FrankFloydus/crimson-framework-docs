// Copyright Francesco Di Blasi 2026 - All Rights Reserved

import { createRoot } from 'react-dom/client';
import flowStyles from '@xyflow/react/dist/style.css';
import graphStyles from './visual-graph.css';
import { VisualGraph } from './viewer.jsx';

export const mountGraph = (element) => {
  const shadow = element.shadowRoot ?? element.attachShadow({ mode: 'open' });
  const style = document.createElement('style');
  style.textContent = `:host { display: block; min-width: 0; }\n${flowStyles}\n${graphStyles}`;
  const container = document.createElement('div');
  shadow.replaceChildren(style, container);

  const root = createRoot(container);
  return {
    render(snapshot, label) {
      let graph;
      try {
        graph = JSON.parse(snapshot);
      } catch {
        graph = null;
      }
      root.render(<VisualGraph graph={graph} label={label || graph?.title || 'Visual Script graph'} />);
    },
    unmount() {
      root.unmount();
    },
  };
};
