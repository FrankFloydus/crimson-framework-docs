// Copyright Francesco Di Blasi 2026 - All Rights Reserved

import { useEffect, useId, useMemo, useRef, useState } from "react";
import {
  Background,
  BackgroundVariant,
  BaseEdge,
  Handle,
  Position,
  ReactFlow,
  ReactFlowProvider,
  useReactFlow,
} from "@xyflow/react";

const roles = new Set(["event", "control", "call", "value", "custom-code"]);
const styles = new Set(["standard", "compact-value", "variable-setter", "reroute", "comment"]);
const shapes = new Set(["scalar", "array", "dictionary", "enum"]);
const executionColor = "#ccced8";
const variantColor = "#a2a4ae";
const fitOptions = { padding: 0.12, maxZoom: 1 };

// Only documented colors are allowed to enter CSS custom properties or SVG strokes.
const hexColor = (value, fallback) =>
  typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value) ? value : fallback;

const text = (value) => (typeof value === "string" ? value : "");

const dimension = (value) => (Number.isFinite(value) && value > 0 ? value : undefined);

const readPin = (pin) => {
  if (!pin || typeof pin.id !== "string" || !pin.id) return undefined;
  const execution = pin.kind === "execution";
  return {
    id: pin.id,
    label: text(pin.label),
    type: text(pin.type) || (execution ? "Execution" : "Variant"),
    execution,
    shape: execution ? "execution" : shapes.has(pin.shape) ? pin.shape : "scalar",
    color: hexColor(pin.color, execution ? executionColor : variantColor),
    secondaryColor: hexColor(pin.secondaryColor, variantColor),
    showLabel: pin.showLabel !== false && Boolean(pin.label) &&
      !(pin.showLabel === undefined && execution && ["In", "Then"].includes(pin.label)),
  };
};

const pinDescription = (pin) =>
  pin.label && pin.label !== pin.type ? `${pin.label}, ${pin.type}` : pin.type;

// Normalize one versioned snapshot into immutable, addressable React Flow nodes and edges.
const readGraph = (graph) => {
  if (graph?.version !== 1 || !Array.isArray(graph.nodes) || !Array.isArray(graph.edges)) return null;

  const nodes = [];
  const nodesById = new Map();
  for (const node of graph.nodes) {
    if (!node || typeof node.id !== "string" || !node.id || nodesById.has(node.id) ||
        !Number.isFinite(node.x) || !Number.isFinite(node.y)) return null;

    const inputs = new Map();
    const outputs = new Map();
    const rows = [];
    for (const row of Array.isArray(node.rows) ? node.rows : []) {
      if (!row) continue;
      const input = readPin(row.input);
      const output = readPin(row.output);
      if ((input && inputs.has(input.id)) || (output && outputs.has(output.id))) return null;
      if (input) inputs.set(input.id, input);
      if (output) outputs.set(output.id, output);
      rows.push({ input, output, value: text(row.default), y: Number.isFinite(row.y) ? row.y : undefined });
    }

    const style = styles.has(node.style) ? node.style : "standard";
    const title = text(node.title) || text(node.kind) || (style === "reroute" ? "Reroute" : "Node");
    const description = [title];
    if (node.disabled) description.push("Disabled");
    if (inputs.size) description.push(`Inputs: ${Array.from(inputs.values(), pinDescription).join("; ")}`);
    if (outputs.size) description.push(`Outputs: ${Array.from(outputs.values(), pinDescription).join("; ")}`);
    const accent = inputs.get("value")?.color || outputs.values().next().value?.color || variantColor;
    nodes.push({
      id: node.id,
      type: "crimson",
      position: { x: node.x, y: node.y },
      focusable: style !== "comment",
      ariaLabel: description.join(". "),
      zIndex: style === "comment" ? 0 : 2,
      data: {
        title, style, rows, accent,
        role: roles.has(node.role) ? node.role : "control",
        width: dimension(node.width),
        height: dimension(node.height),
        disabled: Boolean(node.disabled),
      },
    });
    nodesById.set(node.id, { inputs, outputs });
  }

  const edges = [];
  const connected = new Set();
  for (const edge of graph.edges) {
    const from = edge?.from;
    const to = edge?.to;
    const source = from && nodesById.get(from.node)?.outputs.get(from.pin);
    const target = to && nodesById.get(to.node)?.inputs.get(to.pin);
    if (!source || !target) return null;

    const id = JSON.stringify([from.node, from.pin, to.node, to.pin]);
    if (connected.has(id)) continue;
    connected.add(id);
    const execution = edge.kind === "execution" || source.execution;
    edges.push({
      id,
      source: from.node,
      target: to.node,
      sourceHandle: source.id,
      targetHandle: target.id,
      type: "crimson",
      zIndex: 1,
      data: {
        execution,
        start: hexColor(edge.color, source.color),
        end: hexColor(edge.color, target.color),
      },
    });
    source.connected = true;
    target.connected = true;
  }
  return { nodes, edges };
};

const socketMark = (pin) => (pin.shape === "array" || pin.shape === "dictionary" || pin.shape === "enum" ?
  Array.from({ length: pin.shape === "enum" ? 6 : 4 }, (_, index) => <i key={index} />) : undefined);

const GraphPort = ({ pin, output, value }) => (
  <div className={`crimson-vg-port${output ? " crimson-vg-port-out" : ""}`} data-execution={pin.execution}
    style={{ "--port-ink": pin.color, "--port-second": pin.secondaryColor }} title={pinDescription(pin)}>
    <Handle id={pin.id} type={output ? "source" : "target"} position={output ? Position.Right : Position.Left}
      isConnectable={false} className="crimson-vg-socket" data-shape={pin.shape} data-connected={Boolean(pin.connected)}>
      <span className="crimson-vg-socket-mark" aria-hidden="true">{socketMark(pin)}</span>
    </Handle>
    {pin.showLabel && <span className="crimson-vg-pin-label">{pin.label}</span>}
    {value && !pin.connected && <span className="crimson-vg-literal" title={value}>{value}</span>}
  </div>
);

const GraphCard = ({ data }) => {
  const pill = data.style === "compact-value";
  const reroute = data.style === "reroute";
  const comment = data.style === "comment";
  const positioned = !pill && !reroute && !comment && data.height && data.rows.every((row) => row.y !== undefined);
  return (
    <div className="crimson-vg-card" data-role={data.role} data-style={data.style} data-positioned={Boolean(positioned)}
      data-disabled={data.disabled} style={{ width: data.width, height: positioned || comment ? data.height : undefined, "--card-ink": data.accent }}>
      {!pill && !reroute && (
        <div className="crimson-vg-title" title={data.title}>
          {!comment && <span className="crimson-vg-title-icon" aria-hidden="true" />}
          <span>{data.title}</span>
        </div>
      )}
      {reroute && <span className="crimson-vg-reroute-dot" aria-hidden="true" />}
      {data.rows.map((row, index) => (
        <div className="crimson-vg-pin-row" key={index} style={positioned ? { "--pin-y": `${row.y}px` } : undefined}>
          {row.input && <GraphPort pin={row.input} value={row.value} output={false} />}
          {pill && <span className="crimson-vg-pill-title" title={data.title}>{data.title}</span>}
          {row.output && <GraphPort pin={pill ? { ...row.output, showLabel: false } : row.output} output />}
          {!row.input && !row.output && row.value && <span className="crimson-vg-literal" title={row.value}>{row.value}</span>}
        </div>
      ))}
    </div>
  );
};

// Use the same horizontal cubic handles as the native canvas, including backward wires.
const GraphWire = ({ id, sourceX, sourceY, targetX, targetY, data }) => {
  const gradient = useId();
  const bend = Math.max(24, Math.abs(targetX - sourceX) * 0.42, Math.abs(targetY - sourceY) * 0.30);
  const path = `M${sourceX},${sourceY} C${sourceX + bend},${sourceY} ${targetX - bend},${targetY} ${targetX},${targetY}`;
  const stroke = data.execution ? executionColor : data.start === data.end ? data.start : `url(#${gradient})`;
  return (
    <>
      {stroke.startsWith("url") && (
        <defs>
          <linearGradient id={gradient} gradientUnits="userSpaceOnUse" x1={sourceX} y1={sourceY} x2={targetX} y2={targetY}>
            <stop offset="0" stopColor={data.start} />
            <stop offset="1" stopColor={data.end} />
          </linearGradient>
        </defs>
      )}
      <BaseEdge id={id} path={path} interactionWidth={0} style={{ stroke, strokeWidth: data.execution ? 1.25 : 1.5 }} />
    </>
  );
};

const nodeTypes = { crimson: GraphCard };
const edgeTypes = { crimson: GraphWire };
const accessibility = { "node.a11yDescription.default": "Read-only node. Use arrow keys to pan the graph." };

const ViewportButton = ({ label, onClick, children }) => (
  <button type="button" className="crimson-vg-tool" aria-label={label} title={label} onClick={onClick}>{children}</button>
);

const GraphViewport = ({ flow, label, height, clipboard }) => {
  const viewer = useRef(null);
  const copyButton = useRef(null);
  const copyText = useRef(null);
  const graphId = useId();
  const viewport = useReactFlow();
  const [coarsePointer, setCoarsePointer] = useState(false);
  const [touchExploring, setTouchExploring] = useState(false);
  const [copyState, setCopyState] = useState("");
  const pointerAvailable = !coarsePointer || touchExploring;

  useEffect(() => {
    const pointer = window.matchMedia("(pointer: coarse)");
    const syncPointer = () => setCoarsePointer(pointer.matches);
    syncPointer();
    pointer.addEventListener("change", syncPointer);
    return () => pointer.removeEventListener("change", syncPointer);
  }, []);

  useEffect(() => {
    if (copyState === "manual") {
      copyText.current?.select();
    } else if (copyState === "copied") {
      const timer = window.setTimeout(() => setCopyState(""), 2500);
      return () => window.clearTimeout(timer);
    }
  }, [copyState]);

  const copyGraph = async () => {
    try {
      if (!navigator.clipboard?.writeText) {
        setCopyState("manual");
        return;
      }
      await navigator.clipboard.writeText(clipboard);
      setCopyState("copied");
    } catch {
      setCopyState("manual");
    }
  };

  const closeCopyText = () => {
    setCopyState("");
    copyButton.current?.focus();
  };

  const fit = () => viewport.fitView(fitOptions);
  const keyDown = (event) => {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    if (event.key === "Escape") {
      if (copyState === "manual") {
        closeCopyText();
        return;
      }
      setTouchExploring(false);
      viewer.current?.focus({ preventScroll: true });
      return;
    }
    if (event.target === copyText.current) return;
    const panBy = event.shiftKey ? 120 : 48;
    if (["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"].includes(event.key)) {
      const current = viewport.getViewport();
      const x = event.key === "ArrowLeft" ? panBy : event.key === "ArrowRight" ? -panBy : 0;
      const y = event.key === "ArrowUp" ? panBy : event.key === "ArrowDown" ? -panBy : 0;
      viewport.setViewport({ x: current.x + x, y: current.y + y, zoom: current.zoom });
    } else if (event.key === "+" || event.key === "=") {
      viewport.zoomIn();
    } else if (event.key === "-") {
      viewport.zoomOut();
    } else if (event.key === "Home") {
      fit();
    } else {
      return;
    }
    event.preventDefault();
  };

  return (
    <section ref={viewer} className="crimson-visual-graph" aria-label={label} aria-describedby={`${graphId}-help`}
      data-touch-idle={!pointerAvailable} tabIndex={0} onKeyDown={keyDown} style={{ height }}>
      <span className="crimson-vg-sr" id={`${graphId}-help`}>
        Drag to pan or use the arrow keys. Use plus and minus to zoom. Press Home to fit the graph.
      </span>
      <ReactFlow id={graphId} nodes={flow.nodes} edges={flow.edges} nodeTypes={nodeTypes} edgeTypes={edgeTypes}
        fitView fitViewOptions={fitOptions} minZoom={0.05} maxZoom={2.5} colorMode="dark"
        nodesDraggable={false} nodesConnectable={false} elementsSelectable={false} edgesFocusable={false}
        deleteKeyCode={null} multiSelectionKeyCode={null} selectionKeyCode={null}
        panOnDrag={pointerAvailable ? [0, 1] : false} panOnScroll={false}
        zoomOnScroll={false} zoomOnPinch={pointerAvailable} zoomOnDoubleClick={false}
        zoomActivationKeyCode={["Control", "Meta"]} preventScrolling={false} ariaLabelConfig={accessibility}>
        <Background id={`${graphId}-minor`} variant={BackgroundVariant.Lines} gap={16} color="#1b1b1c" lineWidth={1} />
        <Background id={`${graphId}-major`} variant={BackgroundVariant.Lines} gap={128} color="#232325" lineWidth={1} />
      </ReactFlow>
      <div className="crimson-vg-controls" role="group" aria-label="Graph viewport controls">
        <ViewportButton label="Zoom out" onClick={() => viewport.zoomOut()}><span aria-hidden="true">−</span></ViewportButton>
        <ViewportButton label="Zoom in" onClick={() => viewport.zoomIn()}><span aria-hidden="true">+</span></ViewportButton>
        <ViewportButton label="Fit graph" onClick={fit}><span className="crimson-vg-fit" aria-hidden="true" /></ViewportButton>
        {clipboard && (
          <button ref={copyButton} type="button" className="crimson-vg-tool crimson-vg-text-tool" onClick={copyGraph}
            title="Copy this example for pasting in Godot">
            {copyState === "copied" ? "Copied" : "Copy graph"}
          </button>
        )}
        {coarsePointer && (
          <button type="button" className="crimson-vg-tool crimson-vg-text-tool" onClick={() => setTouchExploring(!touchExploring)}>
            {touchExploring ? "Exit graph" : "Explore graph"}
          </button>
        )}
      </div>
      <span className="crimson-vg-sr" role="status">{copyState === "copied" ? "Graph copied to clipboard." : ""}</span>
      {copyState === "manual" && (
        <div className="crimson-vg-copy-text">
          <label htmlFor={`${graphId}-clipboard`}>Copy the selected text to paste this graph in Godot.</label>
          <textarea ref={copyText} id={`${graphId}-clipboard`} value={clipboard} readOnly />
          <button type="button" className="crimson-vg-tool crimson-vg-text-tool" onClick={closeCopyText}>Close</button>
        </div>
      )}
    </section>
  );
};

// Render the snapshot independently of other examples on the same documentation page.
export const VisualGraph = ({ graph, label, height }) => {
  const flow = useMemo(() => readGraph(graph), [graph]);
  if (!flow || !flow.nodes.length) return <p>{flow ? "This graph is empty." : "This graph could not be displayed."}</p>;
  const clipboard = text(graph.clipboard);
  return (
    <ReactFlowProvider>
      <GraphViewport flow={flow} label={label || text(graph.title) || "Visual Script graph"} height={height}
        clipboard={clipboard.trim() ? clipboard : undefined} />
    </ReactFlowProvider>
  );
};
