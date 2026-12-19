// Checks the extension's pieces without starting VS Code: the manifest, grammar and
// snippets parse, and the bundled language server answers initialize and reports a real
// compiler error for a broken file.
const assert = require('assert');
const cp = require('child_process');
const fs = require('fs');
const path = require('path');

const here = path.resolve(__dirname, '..');
const pkg = JSON.parse(fs.readFileSync(path.join(here, 'package.json'), 'utf8'));
for (const g of pkg.contributes.grammars) { JSON.parse(fs.readFileSync(path.join(here, g.path), 'utf8')); }
for (const s of pkg.contributes.snippets) { JSON.parse(fs.readFileSync(path.join(here, s.path), 'utf8')); }
const ext = fs.readFileSync(path.join(here, 'extension.js'), 'utf8');
for (const c of pkg.contributes.commands) { assert(ext.includes(`'${c.command}'`), `command ${c.command} is not registered`); }
console.log(`ok   manifest, grammar, snippets, ${pkg.contributes.commands.length} commands registered`);

const compiler = fs.existsSync(path.join(here, 'compiler', 'quill.py')) ? path.join(here, 'compiler') : path.resolve(here, '..', '..');
const python = process.platform === 'win32' ? 'python' : 'python3';
const srv = cp.spawn(python, [path.join(here, 'server', 'quill_lsp.py')], { env: { ...process.env, QUILL_COMPILER_DIR: compiler } });
let buf = Buffer.alloc(0);
const got = [];
const send = m => { const b = Buffer.from(JSON.stringify(m)); srv.stdin.write(`Content-Length: ${b.length}\r\n\r\n`); srv.stdin.write(b); };
srv.stdout.on('data', d => {
	buf = Buffer.concat([buf, d]);
	for (;;) {
		const end = buf.indexOf('\r\n\r\n');
		if (end < 0) { return; }
		const len = parseInt(/Content-Length: *(\d+)/i.exec(buf.slice(0, end).toString())[1], 10);
		if (buf.length < end + 4 + len) { return; }
		got.push(JSON.parse(buf.slice(end + 4, end + 4 + len).toString()));
		buf = buf.slice(end + 4 + len);
	}
});
const uri = 'file://' + path.join(here, 'smoke.ql').replace(/\\/g, '/');
send({ jsonrpc: '2.0', id: 1, method: 'initialize', params: { processId: process.pid, rootUri: null, capabilities: {} } });
send({ jsonrpc: '2.0', method: 'initialized', params: {} });
send({ jsonrpc: '2.0', method: 'textDocument/didOpen', params: { textDocument: { uri, languageId: 'quill', version: 1,
	text: 'class Main:\n    static def main():\n        x: int = "not a number"\n' } } });
const deadline = Date.now() + 20000;
(function wait() {
	const init = got.find(m => m.id === 1);
	const diag = got.find(m => m.method === 'textDocument/publishDiagnostics' && m.params.diagnostics.length);
	if (init && diag) {
		assert(init.result.capabilities.completionProvider, 'no completion capability');
		console.log(`ok   language server: initialize, diagnostic "${diag.params.diagnostics[0].message}" on line ${diag.params.diagnostics[0].range.start.line + 1}`);
		srv.kill();
		return;
	}
	if (Date.now() > deadline) { srv.kill(); console.error('FAIL language server did not answer', got); process.exit(1); }
	setTimeout(wait, 100);
})();
