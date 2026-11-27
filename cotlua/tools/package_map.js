// Shared Lua bundler and archive verifier for development and production maps.
// Always reads current sources; never uses the possibly stale .build/war3map.lua.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');

const { prepareCleanup } = require('./clean_legacy_shop_objects');
const defaultBuilder = path.resolve(__dirname, '../../../builder');
const excluded = new Set([
    'war3map.imp', 'war3map.mmp', 'war3map.w3c', 'war3map.w3r',
    'war3map.w3s', 'war3map.wct', 'war3map.wtg', 'war3mapunits.doo',
    // Trigger group metadata and the unused JASS alternative to our Lua script.
    'war3map.w3grp', 'war3map.j', 'scripts\\war3map.j',
    '(listfile)', '(attributes)', '(signature)',
]);
const required = ['war3map.lua', 'war3map.w3i', 'war3map.w3e',
    'war3map.wpm', 'war3map.doo', 'war3map.wts', 'war3map.w3a', 'war3map.w3u', 'war3map.w3t'];

function developmentModule(name) {
    return name.startsWith('devtools/') || name.startsWith('gameplay/dungeons/scarab/kit_');
}

function developmentAsset(key) {
    return key.startsWith('war3mapimported\\scarabkit\\');
}

function replaceFlag(source, name, before, after) {
    const flag = new RegExp(`\\b${name}\\s*=\\s*${before}\\b`, 'g');
    if ([...source.matchAll(flag)].length !== 1) throw new Error('Review production flag ' + name);
    return source.replace(flag, `${name} = ${after}`);
}

function productionSource(name, source) {
    if (name === 'bootstrap/root.lua') {
        return source.replace(/^dofile\(['"]([^'"]+)['"]\)[ \t]*\r?\n/gm,
            (line, module) => developmentModule(module) ? '' : line);
    }
    if (name === 'vendor/debug_utils.lua') {
        source = replaceFlag(source, 'ALLOW_INGAME_CODE_EXECUTION', 'true', 'false');
        return replaceFlag(source, 'WARNING_FOR_NIL_GLOBALS', 'true', 'false');
    }
    if (name === 'config/variables.lua') return replaceFlag(source, 'DEV_LOG_ENABLED', 'true', 'false');
    return source;
}
function walk(directory) {
    if (!fs.existsSync(directory)) return [];
    return fs.readdirSync(directory, { withFileTypes: true })
        .filter(e => !e.name.startsWith('.'))
        .sort((a, b) => a.name.localeCompare(b.name))
        .flatMap(e => e.isDirectory() ? walk(path.join(directory, e.name)) :
            e.isFile() ? [path.join(directory, e.name)] : []);
}
function read(file) { return fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''); }
function hash(file) {
    return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
}
function luaString(value) {
    let equals = '';
    while (value.includes(']' + equals + ']')) equals += '=';
    return '[' + equals + '[' + value + ']' + equals + ']';
}
function run(root, exe, args) {
    const result = spawnSync(exe, args, { cwd: root, encoding: 'utf8', windowsHide: true });
    if (result.error || result.status !== 0) {
        throw new Error(`${path.basename(exe)} failed: ${result.error || result.stderr || result.stdout}`);
    }
}
function findPacker() {
    const extensionRoot = path.join(process.env.USERPROFILE, '.vscode', 'extensions');
    const candidates = fs.readdirSync(extensionRoot)
        .filter(name => name.startsWith('dencer.warcraft-vscode-'))
        .map(name => path.join(extensionRoot, name, 'bin', 'MopaqPack-rs.exe'))
        .filter(file => fs.existsSync(file))
        .sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);
    if (!candidates.length) throw new Error('Install the dencer.warcraft-vscode extension (MPQ packer missing).');
    return candidates[0];
}

function packageMap({ builderRoot = defaultBuilder, release = false } = {}) {
    const root = path.resolve(builderRoot);
    const mode = release ? 'release' : 'beta';
    const project = JSON.parse(read(path.join(root, 'warcraft.json')));
    const mapDir = path.resolve(root, project.mapdir);
    const sourceDir = path.resolve(root, project.source || 'src');
    const check = path.resolve(sourceDir, '..', 'tools', 'check_architecture.ps1');
    if (fs.existsSync(check)) run(root, 'pwsh.exe', ['-NoProfile', '-File', check]);
    if (walk(path.join(root, 'lib')).length) {
        throw new Error('Update map bundling before adding project libraries.');
    }
    const modules = new Map();
    const omittedInitializers = new Set();
    for (const file of walk(sourceDir).filter(f => f.endsWith('.lua'))) {
        const name = path.relative(sourceDir, file).replaceAll('\\', '/');
        let code = read(file);
        if (release && developmentModule(name)) {
            for (const [, initializer] of code.matchAll(/\bOnInit\.\w+\(\s*['"]([^'"]+)['"]/g)) {
                omittedInitializers.add(initializer);
            }
            continue;
        }
        // Do not silently miscompile future extension-specific compiler features.
        if (/^\s*--@(debug|non-debug|remove|classic|non-classic|reforge|non-reforge)@/m.test(code) ||
            /\bcompiletime\s*\(/.test(code)) {
            throw new Error(`Unsupported compiler macro in ${name}; update map bundling first.`);
        }
        if (name === 'devtools/dev.lua') {
            const autoSetup = 'TimerQueue:callDelayed(1., setup, 0, 0)';
            if (code.split(autoSetup).length !== 2) {
                throw new Error('Dev auto-start changed; review it before distributing a beta.');
            }
            code = code.replace(autoSetup, '-- Beta testers use normal character selection.');
        }
        modules.set(name, release ? productionSource(name, code) : code);
    }
    for (const entry of ['root.lua', 'main.lua', 'config.lua', ...(project.files || [])]) {
        if (!modules.has(entry)) throw new Error(`Missing entrypoint: ${entry}`);
    }
    if (!release && !/DEV_ENABLED\s*=\s*true/.test(modules.get('devtools/dev.lua') || '')) {
        throw new Error('Beta must retain dev commands; DEV_ENABLED is not enabled.');
    }
    if (release) {
        const vars = modules.get('config/variables.lua');
        if (!/\bSAVE_CHANNEL\s*=\s*1\b/.test(vars) || !/\bMAP_NAME\s*=\s*"CoT Nevermore"/.test(vars)
            || !/\bDEV_ENABLED\s*=\s*false\b/.test(vars)) {
            throw new Error('Production must use the public save namespace with development disabled.');
        }
        for (const [name, code] of modules) {
            for (const [, target] of code.matchAll(/^\s*dofile\(['"]([^'"]+)['"]\)/gm)) {
                if (!modules.has(target)) throw new Error(`${name} loads missing production module ${target}`);
            }
            for (const [, target] of code.matchAll(/\bRequire\s*\(?\s*['"]([^'"]+)['"]/g)) {
                if (omittedInitializers.has(target)) {
                    throw new Error(`${name} requires omitted development initializer ${target}`);
                }
            }
        }
    }
    modules.set('origwar3map.lua', read(path.join(mapDir, 'war3map.lua')));
    const loader = read(path.join(root, 'tools', 'beta-loader.lua'));
    const bundle = [loader, ...Array.from(modules, ([name, code]) =>
        `P[ ${luaString(name)} ] = ${luaString(code)}\n`),
        "-- BEGIN MAP ENTRYPOINTS\n" +
        "dofile('origwar3map.lua')\ndofile('root.lua')\n" +
        "local original_main, original_config = main, config\n" +
        "function config() original_config(); dofile('config.lua') end\n" +
        "function main() original_main(); dofile('main.lua') end\n"].join('\n');

    const stamp = new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d+Z$/, 'Z');
    const label = path.basename(mapDir, '.w3x') + '-' + mode + '-' + stamp;
    const buildDir = path.join(root, '.build', mode, label);
    fs.mkdirSync(buildDir, { recursive: true });
    const compiled = path.join(buildDir, 'war3map.lua');
    fs.writeFileSync(compiled, bundle);
    const luaRuntime = path.join(root, '.build', 'lua-language-server', 'bin', 'lua-language-server.exe');
    if (!fs.existsSync(luaRuntime)) {
        throw new Error('Lua validation runtime is missing: ' + luaRuntime);
    }
    run(root, luaRuntime, [path.join(__dirname, 'validate_map.lua'), compiled,
        path.join(root, '.build', 'lua-language-server')]);
    console.log('Lua syntax validated: bundle and every embedded module.');
    const entries = new Map();
    const omitted = [];
    const importDirs = release ? ['imports', 'imports.reforge'] : ['imports', 'imports.debug', 'imports.reforge'];
    for (const dir of [mapDir, ...importDirs.map(d => path.join(root, d))]) {
        for (const file of walk(dir)) {
            const name = path.relative(dir, file).replaceAll('/', '\\');
            if (excluded.has(name.toLowerCase()) || (release && developmentAsset(name.toLowerCase()))
                || /\.(bak|tmp|log|psd|xcf)$/i.test(name) ||
                /(?:\.bak\.|\.backup\.|\.orig$|~$)/i.test(name)) {
                omitted.push(name);
                continue;
            }
            entries.set(name.toLowerCase(), [name, file]);
        }
    }
    const verifiedMembers = ['war3map.lua'];
    let retiredServiceItems = [];
    if (release) {
        const cleanup = prepareCleanup(mapDir, sourceDir);
        retiredServiceItems = cleanup.removedItems;
        for (const change of cleanup.changes) {
            const key = change.name.toLowerCase();
            if (entries.get(key)?.[1] !== change.file) {
                throw new Error('Review overlapping object data import: ' + change.name);
            }
            verifiedMembers.push(change.name);
            if (!change.input.equals(change.output)) {
                const staged = path.join(buildDir, change.name);
                fs.writeFileSync(staged, change.output);
                entries.set(key, [change.name, staged]);
            }
        }
    }
    entries.set('war3map.lua', ['war3map.lua', compiled]);
    for (const file of required) if (!entries.has(file)) throw new Error(`Missing runtime file: ${file}`);
    const manifest = path.join(buildDir, 'packlist.json');
    fs.writeFileSync(manifest, JSON.stringify(Array.from(entries.values())));
    const packer = findPacker();
    const staged = path.join(buildDir, label + '.w3x');
    console.log(`Packaging ${entries.size} files and ${modules.size - 1} current Lua modules...`);
    run(root, packer, ['generate', '-f', '-o', staged, '-i', manifest]);
    const listFile = path.join(buildDir, 'archive-listfile.txt');
    run(root, packer, ['extract', '-m', staged, '-f', '(listfile)', '-o', listFile]);
    const archived = new Set(read(listFile).split(/\r?\n/).filter(Boolean).map(s => s.toLowerCase()));
    for (const key of entries.keys()) if (!archived.has(key)) throw new Error(`Archive is missing ${key}`);
    for (const key of excluded) if (archived.has(key)) throw new Error(`Archive still contains ${key}`);
    for (const key of archived) {
        if (release && developmentAsset(key)) throw new Error('Archived development asset: ' + key);
    }
    for (const name of verifiedMembers) {
        const extracted = path.join(buildDir, 'verified-' + name);
        run(root, packer, ['extract', '-m', staged, '-f', name, '-o', extracted]);
        if (hash(extracted) !== hash(entries.get(name.toLowerCase())[1])) {
            throw new Error('Archived file does not match the staged input: ' + name);
        }
    }
    const outputDir = release ? path.join(root, 'dist', 'release') : path.join(root, 'dist');
    fs.mkdirSync(outputDir, { recursive: true });
    const output = path.join(outputDir, label + '.w3x');
    if (fs.existsSync(output)) throw new Error(`Refusing to overwrite ${output}`);
    fs.renameSync(staged, output);
    const report = { file: path.basename(output), builtAt: new Date().toISOString(),
        sha256: hash(output), bytes: fs.statSync(output).size, modules: modules.size - 1,
        files: entries.size, omitted: [...new Set(omitted)].sort(),
        devCommands: !release, automaticDevHero: false };
    if (release) Object.assign(report, { saveChannel: 1, saveNamespace: 'CoT Nevermore', retiredServiceItems });
    fs.writeFileSync(path.join(outputDir, label + '.json'), JSON.stringify(report, null, 2) + '\n');
    console.log(`${release ? 'Production map' : 'Beta'} ready: ${output}\nSize: ${(report.bytes / 1048576).toFixed(2)} MiB\nSHA-256: ${report.sha256}`);
    console.log(`Omitted ${report.omitted.length} entries. See the adjacent build report for the full list.`);
    return {file: output, report};
}
module.exports = { packageMap };
if (require.main === module) {
    try {
        const [mode, builderRoot] = process.argv.slice(2);
        if (mode !== '--release' || process.argv.length > 4) {
            throw new Error('Usage: node cotlua/tools/package_map.js --release [builder-directory]');
        }
        packageMap({ builderRoot, release: true });
    } catch (error) { console.error(error.message); process.exitCode = 1; }
}
