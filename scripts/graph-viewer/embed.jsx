// Copyright Francesco Di Blasi 2026 - All Rights Reserved

class CrimsonVisualGraph extends HTMLElement {
  static observedAttributes = ['data-snapshot', 'data-label'];

  connectedCallback() {
    this.renderGraph();
  }

  attributeChangedCallback() {
    if (this.isConnected) this.renderGraph();
  }

  disconnectedCallback() {
    // A move within the page preserves the viewport. Removal releases the React root.
    queueMicrotask(() => {
      if (this.isConnected || !this.view) return;
      this.view.unmount();
      this.view = undefined;
    });
  }

  async renderGraph() {
    const snapshot = this.getAttribute('data-snapshot');
    if (snapshot === null) return;

    // Mintlify includes this script everywhere. Initialize React Flow on pages with a graph.
    const { mountGraph } = await import('./mount.jsx');
    if (!this.isConnected || snapshot !== this.getAttribute('data-snapshot')) return;
    this.view ??= mountGraph(this);
    this.view.render(snapshot, this.getAttribute('data-label'));
  }
}

if (!customElements.get('crimson-visual-graph')) {
  customElements.define('crimson-visual-graph', CrimsonVisualGraph);
}
