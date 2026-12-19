// Quill for Visual Studio Code: syntax highlighting, the Quill language server
// (diagnostics, completion, hover, go to definition, symbols, signature help), and
// commands to run, build, cross compile and boot Quill programs.
const vscode = require('vscode');
const path = require('path');
const fs = require('fs');
const cp = require('child_process');
const { startLanguageServer } = require('./client');
const runConsole = require('./runConsole');

const cfg = () => vscode.workspace.getConfiguration('quill');
let pythonCache;

// The interpreter that runs the compiler and the language server: the quill.python
// setting, else the first of python3, python and (Windows) py -3 that is Python 3.8+.
function detectPython() {
	const configured = cfg().get('python');
	if (configured) { return { cmd: configured, args: [] }; }
	if (pythonCache) { return pythonCache; }
	const candidates = process.platform === 'win32' ? [['py', '-3'], ['python'], ['python3']] : [['python3'], ['python']];
	for (const [cmd, ...args] of candidates) {
		const r = cp.spawnSync(cmd, [...args, '-c', 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)'], { timeout: 8000 });
		if (r.status === 0) { return (pythonCache = { cmd, args }); }
	}
	return { cmd: candidates[0][0], args: candidates[0].slice(1) };
}

// Where quill.py is, in order: the quill.compilerPath setting, a Quill checkout open in the
// workspace, the copy bundled with the extension. Undefined means: use `quill` on PATH.
function compilerFile(context) {
	const configured = cfg().get('compilerPath');
	if (configured) {
		const p = configured.replace(/^~(?=$|[\\/])/, require('os').homedir());
		const file = fs.existsSync(p) && fs.statSync(p).isDirectory() ? path.join(p, 'quill.py') : p;
		if (fs.existsSync(file)) { return file; }
		vscode.window.showWarningMessage(`quill.compilerPath: ${configured} does not exist; using the bundled compiler.`);
	}
	for (const f of vscode.workspace.workspaceFolders || []) {
		const p = path.join(f.uri.fsPath, 'quill.py');
		if (fs.existsSync(p) && fs.existsSync(path.join(f.uri.fsPath, 'std'))) { return p; }
	}
	const bundled = path.join(context.extensionPath, 'compiler', 'quill.py');
	return fs.existsSync(bundled) ? bundled : undefined;
}

// argv prefix that runs the compiler
function quillCommand(context) {
	const file = compilerFile(context);
	if (!file) { return { cmd: 'quill', args: [] }; }
	const py = detectPython();
	return { cmd: py.cmd, args: [...py.args, file] };
}

async function resolveQuillFile(uri) {
	if (uri && uri.fsPath && uri.fsPath.endsWith('.ql')) {
		const open = vscode.workspace.textDocuments.find(d => d.uri.toString() === uri.toString());
		if (open) { await open.save(); }
		return uri.fsPath;
	}
	const ed = vscode.window.activeTextEditor;
	if (!ed || ed.document.languageId !== 'quill') {
		vscode.window.showWarningMessage('Open a .ql file first.');
		return undefined;
	}
	await ed.document.save();
	return ed.document.fileName;
}

function findProject() {
	const starts = [];
	const ed = vscode.window.activeTextEditor;
	if (ed && ed.document.uri.scheme === 'file') { starts.push(path.dirname(ed.document.fileName)); }
	for (const f of vscode.workspace.workspaceFolders || []) { starts.push(f.uri.fsPath); }
	for (const start of starts) {
		for (let dir = start; ; dir = path.dirname(dir)) {
			if (fs.existsSync(path.join(dir, 'quill.pkg'))) { return dir; }
			if (path.dirname(dir) === dir) { break; }
		}
	}
	vscode.window.showWarningMessage('Open a Quill project first (a folder with quill.pkg).');
	return undefined;
}

function freePort() {
	return new Promise(resolve => {
		const srv = require('net').createServer();
		srv.listen(0, '127.0.0.1', () => { const port = srv.address().port; srv.close(() => resolve(port)); });
		srv.on('error', () => resolve(8000));
	});
}

function waitForServer(port) {
	const http = require('http');
	return new Promise(resolve => {
		let tries = 0;
		const poll = () => {
			const req = http.get({ host: '127.0.0.1', port, path: '/__quill/status', timeout: 1000 }, res => { res.resume(); resolve(true); });
			req.on('error', () => (++tries > 120 ? resolve(false) : setTimeout(poll, 500)));
			req.on('timeout', () => req.destroy());
		};
		poll();
	});
}

const TARGETS = [
	{ label: 'x86_64-bare', description: 'bootable x86_64 kernel (Multiboot, QEMU, GRUB)' },
	{ label: 'x86_64-linux-gnu', description: 'Linux x64, glibc' },
	{ label: 'aarch64-linux-gnu', description: 'Linux ARM64, glibc (Raspberry Pi 4/5, servers)' },
	{ label: 'x86_64-linux-musl', description: 'Linux x64, static musl' },
	{ label: 'aarch64-linux-musl', description: 'Linux ARM64, static musl' },
	{ label: 'riscv64-linux-musl', description: 'Linux RISC-V 64, static musl' },
	{ label: 'x86_64-windows-gnu', description: 'Windows x64' },
	{ label: 'aarch64-windows-gnu', description: 'Windows on ARM' },
	{ label: 'x86_64-apple-macos11', description: 'macOS Intel' },
	{ label: 'arm64-apple-macos11', description: 'macOS Apple Silicon' },
	{ label: 'Other…', description: 'type an LLVM target triple', other: true },
];

function crossArgs(target) {
	const args = ['--target', target];
	if (target !== 'x86_64-bare') {
		if (cfg().get('cross.compiler')) { args.push('--cc', cfg().get('cross.compiler')); }
		if (cfg().get('cross.sysroot')) { args.push('--sysroot', cfg().get('cross.sysroot')); }
	}
	return args;
}

function outputFor(file, target) {
	const base = file.replace(/\.ql$/, '');
	if (!target) { return base + (process.platform === 'win32' ? '.exe' : ''); }
	if (target === 'x86_64-bare') { return base + '.elf'; }
	return `${base}-${target}${/windows|mingw/.test(target) ? '.exe' : ''}`;
}

// "Run | Build | Boot" above each `static def main`
class MainLens {
	provideCodeLenses(doc) {
		const lenses = [];
		const bare = /^\s*bring\s+std\.bare\b/m.test(doc.getText());
		for (let i = 0; i < doc.lineCount; i++) {
			if (!/^\s*static\s+def\s+main\s*\(/.test(doc.lineAt(i).text)) { continue; }
			const r = new vscode.Range(i, 0, i, 0);
			if (!bare) {
				lenses.push(new vscode.CodeLens(r, { title: '$(play) Run', command: 'quill.run', arguments: [doc.uri] }));
				lenses.push(new vscode.CodeLens(r, { title: '$(package) Build', command: 'quill.build', arguments: [doc.uri] }));
			}
			lenses.push(new vscode.CodeLens(r, { title: '$(vm) Boot in QEMU', command: 'quill.boot', arguments: [doc.uri] }));
			lenses.push(new vscode.CodeLens(r, { title: '$(globe) Build for…', command: 'quill.buildFor', arguments: [doc.uri] }));
		}
		return lenses;
	}
}

function activate(context) {
	const q = () => quillCommand(context);
	const run = (name, icon, args, cwd) => { const c = q(); runConsole.run(name, icon, c.cmd, [...c.args, ...args], cwd); };
	const onFile = (label, icon, sub, extra = []) => async uri => {
		const file = await resolveQuillFile(uri);
		if (!file) { return; }
		run(label.replace('{0}', path.basename(file, '.ql')), icon, [sub, file, ...extra], path.dirname(file));
	};

	const compiler = compilerFile(context);
	if (cfg().get('languageServer.enabled')) {
		startLanguageServer(context, detectPython(), compiler && path.dirname(compiler));
	}

	context.subscriptions.push(
		vscode.languages.registerCodeLensProvider({ language: 'quill', scheme: 'file' }, new MainLens()),
		vscode.commands.registerCommand('quill.run', onFile('{0}', 'play', 'run')),
		vscode.commands.registerCommand('quill.runChecked', onFile('{0} (memory check)', 'shield', 'run', ['--check'])),
		vscode.commands.registerCommand('quill.emit', onFile('LLVM IR: {0}', 'file-code', 'emit')),
		vscode.commands.registerCommand('quill.hood', onFile('hood: {0}', 'eye', 'hood')),
		vscode.commands.registerCommand('quill.boot', async uri => {
			const file = await resolveQuillFile(uri);
			if (!file) { return; }
			const extra = cfg().get('boot.gui') ? ['--gui'] : [];
			run(`Boot: ${path.basename(file, '.ql')}`, 'vm', ['boot', file, '--memory', cfg().get('boot.memory') || '512M', ...extra], path.dirname(file));
		}),
		vscode.commands.registerCommand('quill.bootGui', async uri => {
			const file = await resolveQuillFile(uri);
			if (!file) { return; }
			run(`Boot: ${path.basename(file, '.ql')}`, 'vm', ['boot', file, '--gui', '--memory', cfg().get('boot.memory') || '512M'], path.dirname(file));
		}),
		vscode.commands.registerCommand('quill.build', async uri => {
			const file = await resolveQuillFile(uri);
			if (!file) { return; }
			run(`Build: ${path.basename(file, '.ql')}`, 'tools', ['build', file, '-o', outputFor(file)], path.dirname(file));
		}),
		vscode.commands.registerCommand('quill.buildFor', async (uri, target) => {
			const file = await resolveQuillFile(uri);
			if (!file) { return; }
			if (!target) {
				const last = context.workspaceState.get('quill.lastTarget');
				const items = TARGETS.map(t => ({ ...t, description: t.description + (t.label === last ? '  (last used)' : '') }));
				const pick = await vscode.window.showQuickPick(items, { placeHolder: 'Cross compile for' });
				if (!pick) { return; }
				target = pick.other ? await vscode.window.showInputBox({ prompt: 'LLVM target triple (64-bit), e.g. powerpc64le-linux-gnu', value: last }) : pick.label;
				if (!target) { return; }
				context.workspaceState.update('quill.lastTarget', target);
			}
			const out = outputFor(file, target);
			run(`Build ${target}: ${path.basename(file, '.ql')}`, 'globe', ['build', file, '-o', out, ...crossArgs(target)], path.dirname(file));
		}),
		vscode.commands.registerCommand('quill.newProject', async () => {
			const name = await vscode.window.showInputBox({ prompt: 'Project name' });
			if (!name) { return; }
			const dir = await vscode.window.showOpenDialog({ canSelectFolders: true, canSelectFiles: false, openLabel: 'Create here' });
			if (!dir || !dir[0]) { return; }
			run(`New project: ${name}`, 'new-folder', ['new', name], dir[0].fsPath);
		}),
		vscode.commands.registerCommand('quill.web.new', async () => {
			const name = await vscode.window.showInputBox({
				prompt: 'Website name (letters, digits and _)',
				validateInput: v => /^[A-Za-z_][A-Za-z0-9_]*$/.test(v) ? undefined : 'Use letters, digits and _, not starting with a digit',
			});
			if (!name) { return; }
			const dir = await vscode.window.showOpenDialog({ canSelectFolders: true, canSelectFiles: false, openLabel: 'Create here' });
			if (!dir || !dir[0]) { return; }
			const c = q();
			const r = cp.spawnSync(c.cmd, [...c.args, 'web', 'new', name], { cwd: dir[0].fsPath, encoding: 'utf8' });
			if (r.status !== 0) {
				vscode.window.showErrorMessage(`Could not create the website: ${(r.stderr || r.stdout || String(r.error)).trim()}`);
				return;
			}
			await vscode.commands.executeCommand('vscode.openFolder', vscode.Uri.file(path.join(dir[0].fsPath, name)));
		}),
		vscode.commands.registerCommand('quill.web.serve', async () => {
			const root = findProject();
			if (!root) { return; }
			await vscode.workspace.saveAll(false);
			const port = await freePort();
			run(`Website: ${path.basename(root)}`, 'globe', ['web', 'serve', '--port', String(port)], root);
			if (await waitForServer(port)) {
				await vscode.commands.executeCommand('simpleBrowser.show', `http://localhost:${port}/`);
			}
		}),
		vscode.commands.registerCommand('quill.web.build', async () => {
			const root = findProject();
			if (!root) { return; }
			await vscode.workspace.saveAll(false);
			run(`Build website: ${path.basename(root)}`, 'tools', ['web', 'build'], root);
		}),
		vscode.commands.registerCommand('quill.stop', () => runConsole.stop()),
		{ dispose: () => runConsole.dispose() }
	);
}

function deactivate() {}
module.exports = { activate, deactivate };
