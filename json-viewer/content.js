(() => {
  // shortcut: skips payloads over 5MB to avoid freezing the tab, stream or virtualize if viewing larger dumps
  const MAX_BYTES = 5 * 1024 * 1024;
  const JSON_MIME = /^application\/([a-z0-9.+-]+\+)?json$|^text\/json$/i;
  const PLAIN_MIME = /^text\/plain$/i;

  function extractRawJson(doc) {
    if (!doc.body) return null;
    const type = (doc.contentType || "").split(";")[0].trim();
    const isJson = JSON_MIME.test(type);
    const isPlain = PLAIN_MIME.test(type);
    if (!isJson && !isPlain) return null;

    let pre = null;
    for (const node of doc.body.childNodes) {
      if (node.nodeType === 3) {
        if (node.textContent.trim() !== "") return null;
        continue;
      }
      if (node.nodeType !== 1) continue;
      if (node.tagName === "PRE" && !pre) {
        pre = node;
      } else if (node.tagName === "DIV" && node.classList.contains("json-formatter-container")) {
        continue;
      } else {
        return null;
      }
    }
    if (!pre) return null;

    const raw = pre.textContent;
    if (!raw || raw.length > MAX_BYTES) return null;
    const trimmed = raw.trim();
    if (!trimmed) return null;
    if (isPlain && trimmed[0] !== "{" && trimmed[0] !== "[") return null;

    // shortcut: uses JSON.parse (ints > 2^53 lose precision in Parsed view; Raw view is exact), swap in a tokenizer if inspecting 64-bit IDs
    try {
      return { raw, data: JSON.parse(trimmed) };
    } catch {
      return null;
    }
  }

  function safeHttpUrl(value) {
    if (typeof value !== "string" || !/^https?:\/\/\S+$/i.test(value)) return null;
    try {
      const url = new URL(value);
      return url.protocol === "http:" || url.protocol === "https:" ? url.href : null;
    } catch {
      return null;
    }
  }

  function formatBytes(bytes) {
    if (bytes < 1024) return `${bytes} B`;
    if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  }

  function summarizeRoot(data, rawLength) {
    const size = formatBytes(rawLength);
    if (Array.isArray(data)) return `${data.length} ${data.length === 1 ? "item" : "items"} · ${size}`;
    if (data && typeof data === "object") {
      const n = Object.keys(data).length;
      return `${n} ${n === 1 ? "key" : "keys"} · ${size}`;
    }
    return size;
  }

  function span(doc, cls, text) {
    const el = doc.createElement("span");
    el.className = cls;
    el.textContent = text;
    return el;
  }

  function appendKey(doc, parent, key) {
    if (key === null) return;
    parent.append(span(doc, "jv-key", JSON.stringify(key)), span(doc, "jv-punct", ": "));
  }

  function renderPrimitive(doc, value) {
    if (value === null) return span(doc, "jv-null", "null");
    const kind = typeof value;
    if (kind === "boolean") return span(doc, "jv-bool", String(value));
    if (kind === "number") return span(doc, "jv-number", String(value));
    const escaped = JSON.stringify(value);
    const href = safeHttpUrl(value);
    if (!href) return span(doc, "jv-string", escaped);
    const wrap = span(doc, "jv-string", '"');
    const a = doc.createElement("a");
    a.className = "jv-link";
    a.href = href;
    a.target = "_blank";
    a.rel = "noopener noreferrer";
    a.textContent = escaped.slice(1, -1);
    wrap.append(a, '"');
    return wrap;
  }

  function renderNode(doc, value, key, isLast) {
    const isContainer = value !== null && typeof value === "object";
    const isArray = Array.isArray(value);
    const entries = isContainer ? (isArray ? value : Object.entries(value)) : null;

    if (!isContainer || entries.length === 0) {
      const line = doc.createElement("div");
      line.className = "jv-line";
      appendKey(doc, line, key);
      line.append(
        isContainer ? span(doc, "jv-punct", isArray ? "[]" : "{}") : renderPrimitive(doc, value)
      );
      if (!isLast) line.append(span(doc, "jv-punct", ","));
      return line;
    }

    const open = isArray ? "[" : "{";
    const close = isArray ? "]" : "}";
    const unit = isArray ? (entries.length === 1 ? "item" : "items") : entries.length === 1 ? "key" : "keys";

    const details = doc.createElement("details");
    details.className = "jv-node";
    details.open = true;

    const summary = doc.createElement("summary");
    summary.className = "jv-line";
    appendKey(doc, summary, key);
    summary.append(span(doc, "jv-punct", open));

    const collapsed = span(doc, "jv-collapsed", `… ${entries.length} ${unit} `);
    collapsed.append(span(doc, "jv-punct", close + (isLast ? "" : ",")));
    summary.append(collapsed);

    const children = doc.createElement("div");
    children.className = "jv-children";
    for (let i = 0; i < entries.length; i++) {
      const last = i === entries.length - 1;
      const child = isArray
        ? renderNode(doc, entries[i], null, last)
        : renderNode(doc, entries[i][1], entries[i][0], last);
      children.append(child);
    }

    const closing = doc.createElement("div");
    closing.className = "jv-close";
    closing.append(span(doc, "jv-punct", close + (isLast ? "" : ",")));

    details.append(summary, children, closing);
    return details;
  }

  async function copyText(doc, text) {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch {
      const area = doc.createElement("textarea");
      area.value = text;
      area.style.position = "fixed";
      area.style.opacity = "0";
      doc.body.append(area);
      area.select();
      const ok = doc.execCommand("copy");
      area.remove();
      return ok;
    }
  }

  function formatPage(doc = document) {
    const parsed = extractRawJson(doc);
    if (!parsed) return false;
    const { raw, data } = parsed;

    doc.documentElement.classList.add("jv-active");
    if (doc.head && !doc.head.querySelector('meta[name="color-scheme"]')) {
      const meta = doc.createElement("meta");
      meta.name = "color-scheme";
      meta.content = "light dark";
      doc.head.append(meta);
    }

    const bar = doc.createElement("header");
    bar.className = "jv-bar";
    bar.setAttribute("role", "toolbar");
    bar.setAttribute("aria-label", "JSON viewer");

    const parsedBtn = doc.createElement("button");
    parsedBtn.type = "button";
    parsedBtn.className = "jv-btn";
    parsedBtn.textContent = "Parsed";
    parsedBtn.setAttribute("aria-pressed", "true");

    const rawBtn = doc.createElement("button");
    rawBtn.type = "button";
    rawBtn.className = "jv-btn";
    rawBtn.textContent = "Raw";
    rawBtn.setAttribute("aria-pressed", "false");

    const foldBtn = doc.createElement("button");
    foldBtn.type = "button";
    foldBtn.className = "jv-btn";
    foldBtn.textContent = "Collapse";

    const copyBtn = doc.createElement("button");
    copyBtn.type = "button";
    copyBtn.className = "jv-btn";
    copyBtn.textContent = "Copy";

    const meta = span(doc, "jv-meta", summarizeRoot(data, raw.length));
    bar.append(parsedBtn, rawBtn, foldBtn, copyBtn, meta);

    const tree = doc.createElement("main");
    tree.className = "jv-tree";
    tree.append(renderNode(doc, data, null, true));

    const rawView = doc.createElement("pre");
    rawView.className = "jv-raw";
    rawView.hidden = true;
    rawView.textContent = raw;

    const allNodes = Array.from(tree.querySelectorAll("details.jv-node"));
    const nestedNodes = allNodes.slice(1);
    const foldTargets = nestedNodes.length > 0 ? nestedNodes : allNodes;
    if (foldTargets.length === 0) foldBtn.hidden = true;

    let mode = "parsed";
    let collapsed = false;

    function setMode(next) {
      mode = next;
      const isRaw = mode === "raw";
      tree.hidden = isRaw;
      rawView.hidden = !isRaw;
      parsedBtn.setAttribute("aria-pressed", String(!isRaw));
      rawBtn.setAttribute("aria-pressed", String(isRaw));
      foldBtn.disabled = isRaw;
    }

    parsedBtn.addEventListener("click", () => setMode("parsed"));
    rawBtn.addEventListener("click", () => setMode("raw"));

    foldBtn.addEventListener("click", () => {
      collapsed = !collapsed;
      for (const el of foldTargets) el.open = !collapsed;
      foldBtn.textContent = collapsed ? "Expand" : "Collapse";
    });

    let copyTimer = null;
    copyBtn.addEventListener("click", async () => {
      const text = mode === "raw" ? raw : JSON.stringify(data, null, 2);
      const ok = await copyText(doc, text);
      copyBtn.textContent = ok ? "Copied" : "Failed";
      clearTimeout(copyTimer);
      copyTimer = setTimeout(() => {
        copyBtn.textContent = "Copy";
      }, 1200);
    });

    doc.body.replaceChildren(bar, tree, rawView);
    return true;
  }

  if (typeof module !== "undefined") {
    module.exports = { extractRawJson, safeHttpUrl, summarizeRoot, renderNode, formatPage };
  } else if (typeof document !== "undefined") {
    formatPage();
  }
})();
