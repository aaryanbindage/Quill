// Copies the Quill compiler (quill.py and its modules, std/, boot/) from the repository
// root into compiler/, so the packaged extension works without a Quill checkout. The
// language server imports it from there.
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..', '..', '..');
const dest = path.resolve(__dirname, '..', 'compiler');
fs.rmSync(dest, { recursive: true, force: true });
fs.mkdirSync(dest, { recursive: true });
const py = fs.readdirSync(root).filter(f => /^quill.*\.py$/.test(f));
if (!py.includes('quill.py')) { throw new Error(`quill.py not found in ${root}`); }
for (const f of py) { fs.copyFileSync(path.join(root, f), path.join(dest, f)); }
const skip = new Set(['__pycache__', 'compile_flags.txt', '.DS_Store']);
for (const dir of ['std', 'boot']) {
	fs.cpSync(path.join(root, dir), path.join(dest, dir), { recursive: true, filter: src => !skip.has(path.basename(src)) });
}
fs.copyFileSync(path.join(root, 'LICENSE'), path.join(dest, 'LICENSE'));
console.log(`bundled ${py.length} compiler modules, std/ and boot/ into ${path.relative(process.cwd(), dest) || dest}`);
