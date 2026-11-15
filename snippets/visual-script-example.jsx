// Copyright Francesco Di Blasi 2026 - All Rights Reserved

export const VisualScriptExample = ({ graph, label }) => (
  <crimson-visual-graph data-snapshot={JSON.stringify(graph)} data-label={label}>
    <p>The wiring steps describe this graph in text.</p>
  </crimson-visual-graph>
);
