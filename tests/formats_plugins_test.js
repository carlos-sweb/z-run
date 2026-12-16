// End-to-end smoke test for optional z-run SDK plugins: kdl, md, xml.
function assert(cond, msg) {
  if (!cond) throw new Error("ASSERT FAILED: " + msg);
}

// 1. KDL v2.0.0 (z-kdl)
const kdlNodes = KDL.parse(`
  server "127.0.0.1" port=8080 tls=#true {
    route "/api" timeout=30.5
  }
`);
assert(kdlNodes.length === 1, "kdl root count");
assert(kdlNodes[0].name === "server", "kdl node name");
assert(kdlNodes[0].args[0] === "127.0.0.1", "kdl arg0");
assert(kdlNodes[0].props.port === 8080, "kdl prop port");
assert(kdlNodes[0].props.tls === true, "kdl prop tls");
assert(kdlNodes[0].children.length === 1, "kdl child count");
assert(kdlNodes[0].children[0].props.timeout === 30.5, "kdl child prop");
const kdlFmt = KDL.format('node "a" b=1');
assert(kdlFmt.indexOf("node a b=1") !== -1, "kdl format");
console.log("[1. KDL v2.0.0]      PASS | version=" + KDL.version());

// 2. CommonMark 0.31.2 (z-md)
const html = Markdown.toHtml("# Hello **z-run**\n\nVisit [site](https://example.com).");
assert(html === '<h1>Hello <strong>z-run</strong></h1>\n<p>Visit <a href="https://example.com">site</a>.</p>\n', "md toHtml");
const safeHtml = Markdown.toHtml("<script>x</script>\n\n[x](javascript:alert(1))", { safe: true });
assert(safeHtml.indexOf("<script>") === -1 && safeHtml.indexOf("javascript:") === -1, "md safe mode");
const mdAst = Markdown.parse("# Title\n\nBody");
assert(mdAst.type === "document" && mdAst.children.length === 2, "md ast");
assert(mdAst.children[0].type === "heading" && mdAst.children[0].level === 1, "md heading");
console.log("[2. Markdown 0.31.2] PASS | version=" + Markdown.version());

// 3. W3C XML 1.0 (z-xml)
const xmlRoot = XML.parse('<?xml version="1.0"?><feed v="2"><item id="42">Zig &amp; XML</item></feed>');
assert(xmlRoot.type === "element" && xmlRoot.name === "feed", "xml root");
assert(xmlRoot.attrs.v === "2", "xml attr");
assert(xmlRoot.children[0].name === "item" && xmlRoot.children[0].attrs.id === "42", "xml child");
assert(xmlRoot.children[0].children[0].data === "Zig & XML", "xml text entity");
const xmlFmt = XML.format('<a b="1"><c>hi</c></a>', { indent: 2, declaration: true });
assert(xmlFmt.indexOf('<?xml version="1.0"?>') === 0, "xml format decl");
console.log("[3. W3C XML 1.0]     PASS | version=" + XML.version());
