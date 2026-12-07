import { describe, expect, test } from "bun:test";
import { extractRawJson, safeHttpUrl, summarizeRoot } from "./content.js";

function makeDoc(contentType, nodes) {
  return {
    contentType,
    body: { childNodes: nodes },
  };
}

const pre = (text) => ({ nodeType: 1, tagName: "PRE", textContent: text });
const chromeBar = () => ({
  nodeType: 1,
  tagName: "DIV",
  classList: { contains: (c) => c === "json-formatter-container" },
});
const htmlDiv = () => ({
  nodeType: 1,
  tagName: "DIV",
  classList: { contains: () => false },
});

describe("extractRawJson", () => {
  test("parses application/json with Chrome formatter container", () => {
    const res = extractRawJson(makeDoc("application/json; charset=utf-8", [pre('{"a":1}'), chromeBar()]));
    expect(res).toEqual({ raw: '{"a":1}', data: { a: 1 } });
  });

  test("parses +json vendor mime types", () => {
    const res = extractRawJson(makeDoc("application/problem+json", [pre("[1,2]")]));
    expect(res).toEqual({ raw: "[1,2]", data: [1, 2] });
  });

  test("ignores HTML pages even if they contain a JSON <pre>", () => {
    expect(extractRawJson(makeDoc("text/html", [pre('{"a":1}')]))).toBeNull();
  });

  test("ignores pages with extra non-formatter elements", () => {
    expect(extractRawJson(makeDoc("application/json", [pre('{"a":1}'), htmlDiv()]))).toBeNull();
  });

  test("parses text/plain objects/arrays but ignores plain primitives and invalid JSON", () => {
    expect(extractRawJson(makeDoc("text/plain", [pre('{"ok":true}')]))).toEqual({
      raw: '{"ok":true}',
      data: { ok: true },
    });
    expect(extractRawJson(makeDoc("text/plain", [pre("42")]))).toBeNull();
    expect(extractRawJson(makeDoc("text/plain", [pre("{broken")]))).toBeNull();
  });
});

describe("safeHttpUrl", () => {
  test("allows http/https and rejects javascript/data URLs", () => {
    expect(safeHttpUrl("https://example.com/a?b=1")).toBe("https://example.com/a?b=1");
    expect(safeHttpUrl("http://localhost:8080")).toBe("http://localhost:8080/");
    expect(safeHttpUrl("javascript:alert(1)")).toBeNull();
    expect(safeHttpUrl("data:text/html,hi")).toBeNull();
    expect(safeHttpUrl("not a url")).toBeNull();
  });
});

describe("summarizeRoot", () => {
  test("reports entry counts and byte sizes", () => {
    expect(summarizeRoot({ a: 1, b: 2 }, 2048)).toBe("2 keys · 2.0 KB");
    expect(summarizeRoot([1], 3)).toBe("1 item · 3 B");
  });
});
