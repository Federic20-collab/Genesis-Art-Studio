// SPDX-License-Identifier: CC0-1.0
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { once } from 'node:events';
import { readFile } from 'node:fs/promises';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { makeServer } from '../assistant/studio-mcp.mjs';
import { catalog } from '../assistant/tools.mjs';

const script = fileURLToPath(new URL('../assistant/studio-mcp.mjs', import.meta.url));
const fixture = fileURLToPath(new URL('../build/bridge_fixture.exe', import.meta.url));
const meta = {
    'io.modelcontextprotocol/protocolVersion': '2026-07-28',
    'io.modelcontextprotocol/clientCapabilities': {}
};
let seq = 0;
const request = (method, params = {}) => ({ jsonrpc: '2.0', id: ++seq, method, params });
const modern = (method, params = {}) => request(method, { _meta: meta, ...params });
const input = (name, args = {}) => modern('tools/call', { name: 'studio_' + name, arguments: args });
const legacy = request('initialize', {
    protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'test', version: '1' }
});

function runCLI(args, stdin = '') {
    const child = spawnSync(process.execPath, [script, ...args], {
        input: stdin, encoding: 'utf8', windowsHide: true, timeout: 10000
    });
    assert.equal(child.status, 0, child.stderr || String(child.error));
    assert.equal(child.stderr, '');
    return child.stdout;
}

// This subprocess only handles discovery and invalid calls. It never opens
// the production pipe, even when a Studio window happens to be running.
const config = JSON.parse(runCLI(['--config', '--read-only']));
assert.deepEqual(config.mcpServers['genesis-art-studio'].args, [script, '--read-only']);
const messages = [
    legacy, { jsonrpc: '2.0', method: 'notifications/initialized' },
    request('tools/list'), input('remove', { revision: 1, id: 1 }),
    modern('server/discover'), modern('tools/list'), modern('ping'),
    modern('tools/list', { _meta: { ...meta, 'io.modelcontextprotocol/protocolVersion': 'unknown' } })
];
const lines = messages.map(JSON.stringify).join('\n') + '\n' + '{broken}\n' + 'x'.repeat(65537) +
    '\n' + JSON.stringify(modern('ping')) + '\n' + '{"unfinished":';
const replies = runCLI(['--read-only'], lines).trim().split('\n').map(line => JSON.parse(line));
assert.equal(replies.length, 10);
const byId = message => replies.find(r => r.id === message.id);
assert.equal(byId(legacy).result.protocolVersion, '2025-11-25');
assert.deepEqual(byId(messages[2]).result.tools.map(t => t.name).sort(),
    ['studio_get', 'studio_objects', 'studio_palette', 'studio_preview', 'studio_selection', 'studio_status']);
assert.ok(byId(messages[2]).result.tools.every(t => t.annotations.readOnlyHint === true));
assert.equal(byId(messages[3]).error.code, -32602);
assert.equal(byId(messages[4]).result.supportedVersions[0], '2026-07-28');
assert.equal(byId(messages[5]).result.cacheScope, 'private');
assert.equal(byId(messages[6]).result.resultType, 'complete');
assert.equal(byId(messages[7]).error.code, -32022);
assert.deepEqual(replies.filter(r => r.id === null).map(r => r.error.code), [-32700, -32600]);
assert.equal(replies.at(-1).result.resultType, 'complete');

const offline = makeServer({ connect: async () => { throw new Error('No connection allowed'); } });
assert.equal((await offline.handle(request('tools/list'))).error.code, -32600);
assert.equal((await offline.handle(modern('other'))).error.code, -32601);
assert.equal((await offline.handle(modern('tools/list'))).result.tools.length, catalog(false).length);
assert.equal((await offline.handle(input('status'))).result.isError, true);

const aborting = makeServer({
    connect: async signal => ({
        send: () => new Promise((resolve, reject) => {
            signal.addEventListener('abort', () => reject(new Error('aborted')), { once: true });
        }),
        close() {}
    })
});
const pending = input('status');
const waiting = aborting.handle(pending);
await new Promise(resolve => setImmediate(resolve));
assert.equal(await aborting.handle({ jsonrpc: '2.0', method: 'notifications/cancelled',
    params: { requestId: pending.id } }), undefined);
assert.equal(await waiting, undefined);

// Everything below uses the D editor, document writer and Session on a
// new file inside check.ps1's temporary directory.
const native = spawn(fixture, [], { stdio: ['pipe', 'pipe', 'inherit'], windowsHide: true });
const finished = once(native, 'exit');
const stream = createInterface({ input: native.stdout, crlfDelay: Infinity })[Symbol.asyncIterator]();
let sends = 0;
const connect = async () => ({
    async send(line) {
        assert.doesNotMatch(line, /[\r\n\0]/u);
        assert.ok(Buffer.byteLength(line) < 8192);
        sends++;
        native.stdin.write(line + '\n');
        const reply = await stream.next();
        assert.equal(reply.done, false);
        return reply.value;
    },
    close() {}
});
let server = makeServer({ connect });
const called = new Set();
async function call(name, args, fails = false) {
    const reply = await server.handle(input(name, args));
    assert.ok(reply.result, JSON.stringify(reply));
    const { content, isError } = reply.result;
    assert.equal(isError, fails, name + ' ' + content[0].text);
    if (fails) return content[0].text;
    called.add('studio_' + name);
    return JSON.parse(content[0].text);
}
let revision;
async function edit(name, args) {
    const result = await call(name, { revision, ...args });
    assert.equal(result.revision, revision + 1);
    assert.equal(result.result, 'saved');
    revision = result.revision;
    return result;
}

try {
    const initial = await call('status');
    revision = initial.revision;
    assert.equal(revision, 100);
    assert.equal(initial.objects, 0);
    assert.deepEqual(await call('selection'), { revision, primary: null, ids: [] });
    const before = sends;
    await call('move', { revision, id: 1, dx: 1, dy: 2, extra: 'invalid' }, true);
    await call('move', { revision, id: 1, dx: Infinity, dy: 2 }, true);
    await call('rename', { revision, id: 1, name: 'x"\nremove 1' }, true);
    await call('rename', { revision, id: 1, name: 'x'.repeat(49) }, true);
    await call('rename', { revision, id: 1, name: '\ud800' }, true);
    await call('point', { revision, id: 1, kind: 'anchor', node: 1, position: [-1, 100] }, true);
    await call('width', { id: 1, width: 10 }, true);
    await call('create_shape', { revision, name: 'Blank', nodes: [{ anchor: [1, 2] }, { anchor: [3, 4] }] }, true);
    assert.equal(sends, before);

    const curve = {
        name: 'Arc é 線', start: [120, 310], outgoing: [240, 40],
        incoming: [600, 150], end: [750, 250], stroke: '#1B1B25', width: 7, taper: 'start', strokeOpacity: 25
    };
    const first = await edit('create_curve', curve);
    assert.equal(first.id, 1);
    assert.match(await call('create_curve', { revision: 100, ...curve }, true), /revision changed/u);
    const second = await edit('create_shape', {
        name: 'Loop', fill: '#80C2E8', fillOpacity: 65,
        gradient: { mode: 'linear', endColor: '#0102FF', start: [90, 90], end: [220.5, 245] },
        nodes: [{ anchor: [50, 50] }, { anchor: [400, 60], outgoing: [605, 60] }, { anchor: [320, 420] }]
    });
    assert.equal(second.id, 2);
    const info = await call('get', { id: 1 });
    assert.equal(info.object.name, curve.name);
    assert.deepEqual(info.object.nodes[0].outgoing, curve.outgoing);
    const loop = await call('get', { id: 2 });
    assert.deepEqual(loop.object.nodes[0].incoming, [50, 50]);
    assert.deepEqual(loop.object.nodes[1].outgoing, [605, 60]);
    assert.equal(loop.object.stroke.enabled, false);
    assert.equal(info.object.stroke.opacity, 25);
    assert.equal(loop.object.fill.opacity, 65);
    assert.equal(loop.object.stroke.opacity, 100);
    assert.match(await readFile('bridge-test.genart', 'utf8'), /^GenesisArtStudio 5\n/u);
    const opaque = [{ position: 0, color: '#80C2E8', opacity: 100 }, { position: 100, color: '#0102FF', opacity: 100 }];
    assert.deepEqual(loop.object.gradient, { mode: 'linear', endColor: '#0102FF', start: [90, 90], end: [220.5, 245], stops: opaque });
    assert.equal(info.object.gradient, null);
    const radial = { mode: 'radial', endColor: '#3456CC', start: [175, 200], end: [265, 290] };
    await call('gradient', { revision, id: 1, ...radial }, true);
    await call('gradient', { revision, id: 2, mode: 'linear' }, true);
    await call('gradient', { revision, id: 2, ...radial, start: radial.end }, true);
    await call('gradient', { revision, id: 2, mode: 'solid', endColor: '#909090' }, true);
    await edit('gradient', { id: 2, ...radial, startColor: '#11CCEF' });
    const shaded = (await call('get', { id: 2 })).object;
    assert.deepEqual(shaded.gradient, { ...radial, stops: [{ ...opaque[0], color: '#11CCEF' }, { ...opaque[1], color: '#3456CC' }] });
    assert.equal(shaded.fill.color, '#11CCEF');
    assert.equal(shaded.fill.opacity, 65);
    const stops = [{ position: 0, color: '#00CCAA', opacity: 100 }, { position: 45, color: '#ABCDEF', opacity: 25 },
        { position: 100, color: '#FFAAAA', opacity: 0 }];
    for (const list of [[stops[0]], [stops[1], stops[2]], [...stops, stops[2]], [stops[0], stops[1]],
        [stops[0], { ...stops[1], opacity: 101 }, stops[2]], [stops[0], { ...stops[1], position: 2.5 }, stops[2]]])
        await call('stops', { revision, id: 2, stops: list }, true);
    await call('stops', { revision, id: 1, stops }, true);
    await call('gradient', { revision, id: 2, ...radial, stops }, true);
    await edit('stops', { id: 2, stops });
    const layered = (await call('get', { id: 2 })).object;
    assert.equal(layered.fill.color, '#00CCAA');
    assert.equal(layered.fill.opacity, 65);
    assert.deepEqual(layered.gradient, { ...radial, endColor: '#FFAAAA', stops });
    assert.match(await readFile('bridge-test.genart', 'utf8'), /^GenesisArtStudio 6\n/u);
    await edit('gradient', { id: 2, ...radial, mode: 'linear', endColor: '#FFAAAA' });
    assert.deepEqual((await call('get', { id: 2 })).object.gradient.stops, stops);
    await edit('gradient', { id: 2, mode: 'radial', start: radial.start, end: radial.end, stops });
    assert.deepEqual((await call('get', { id: 2 })).object, layered);
    await edit('stops', { id: 2, stops: opaque });
    assert.match(await readFile('bridge-test.genart', 'utf8'), /^GenesisArtStudio 5\n/u);
    await edit('gradient', { id: 2, mode: 'solid' });
    assert.equal((await call('get', { id: 2 })).object.gradient, null);
    assert.match(await readFile('bridge-test.genart', 'utf8'), /^GenesisArtStudio 4\n/u);
    await call('opacity', { revision, id: 1, channel: 'stroke', percent: 101 }, true);
    await call('opacity', { revision, id: 1, channel: 'stroke', percent: 3.5 }, true);
    await call('opacity', { revision, id: 1, channel: 'fill', percent: 50 }, true);
    await edit('opacity', { id: 1, channel: 'stroke', percent: 0 });
    assert.equal((await call('get', { id: 1 })).object.stroke.opacity, 0);
    await edit('opacity', { id: 1, channel: 'stroke', percent: 100 });
    await edit('opacity', { id: 2, channel: 'fill', percent: 100 });
    assert.equal((await call('objects', { query: 'é arc' })).matches[0].id, 1);
    const short = await call('objects', { limit: 1 });
    assert.equal(short.matches[0].index, 1);
    assert.equal(short.nextOffset, 1);
    assert.equal((await call('objects', { offset: 1 })).matches[0].id, 1);
    await edit('move', { id: 1, dx: 4.25, dy: 6 });
    await edit('point', { id: 2, node: 1, kind: 'anchor', position: [401.25, 55] });
    await edit('point', { id: 1, node: 1, kind: 'in', position: [500, 101] });
    await edit('paint', { id: 2, channel: 'fill', color: '#0099FF', enabled: true });
    await edit('width', { id: 1, width: 9 });
    await edit('taper', { id: 1, taper: 'both' });
    await edit('rename', { id: 2, name: 'Blue \\ sky' });
    await edit('visible', { id: 2, visible: false });
    assert.equal((await call('visible', { revision, id: 2, visible: false })).result, 'unchanged');
    await edit('order', { id: 2, index: 0 });
    const hidden = (await call('get', { id: 2 })).object;
    assert.equal(hidden.name, 'Blue \\ sky');
    assert.equal(hidden.visible, false);
    assert.equal(hidden.locked, false);
    assert.equal(hidden.fill.color, '#0099FF');
    assert.deepEqual(hidden.nodes[1].outgoing, [606.25, 55]);
    const shifted = (await call('get', { id: 1 })).object;
    assert.deepEqual(shifted.nodes[0].anchor, [124.25, 316]);
    assert.deepEqual(shifted.nodes[1].incoming, [500, 101]);
    assert.equal(shifted.width, 9);
    assert.equal(shifted.taper, 'both');
    assert.equal((await call('objects', { query: '#2' })).matches[0].index, 0);
    const render = async (args, expected) => {
        const response = await server.handle(input('preview', args));
        assert.equal(response.result.isError, false, response.result.content[0].text);
        const [text, image] = response.result.content;
        assert.equal(JSON.parse(text.text).revision, revision);
        assert.equal(image.type, 'image');
        assert.equal(image.mimeType, 'image/png');
        const png = Buffer.from(image.data, 'base64');
        assert.deepEqual([png.readUInt32BE(16), png.readUInt32BE(20)], expected);
        called.add('studio_preview');
        return png.length;
    };
    await render({}, [800, 500]);
    const start = sends;
    const bytes = await render({ scale: 100, background: 'transparent' }, [1600, 1000]);
    assert.ok(bytes > 6000);
    assert.equal(sends - start, Math.ceil(bytes / 6000));
    await render({ crop: { x: 100, y: 160, width: 240, height: 150 }, scale: 400 }, [960, 600]);
    await call('preview', { scale: 400 }, true);
    await call('preview', { scale: 72 }, true);
    await call('preview', { crop: { x: 1560, y: 0, width: 50, height: 80 } }, true);
    const disk = await readFile('bridge-test.genart', 'utf8');
    assert.match(disk, /^GenesisArtStudio 2\n/u);
    assert.match(disk, /state hidden editable/u);
    await call('move', { revision, id: 1, dx: -2000, dy: 0 }, true);
    await call('remove', { revision: 1, id: 1 }, true);
    assert.equal(await readFile('bridge-test.genart', 'utf8'), disk);
    await call('transform', { revision, id: 2, scaleX: 0, scaleY: 1, degrees: 90 }, true);
    await edit('transform', { id: 1, scaleX: -1, scaleY: 1, degrees: 0, pivot: [600, 400] });
    const reflected = await call('get', { id: 1 });
    assert.deepEqual(reflected.object.nodes[0].anchor, [1075.75, 316]);
    assert.deepEqual(reflected.object.nodes[1].incoming, [700, 101]);
    const refine = { id: 2, node: 2, operation: 'split' };
    await call('node', { revision, ...refine }, true);
    await call('node', { revision, ...refine, t: 1 }, true);
    await call('node', { revision, ...refine, operation: 'corner', t: 0.5 }, true);
    await edit('node', { ...refine, t: 0.5 });
    const divided = (await call('get', { id: 2 })).object;
    assert.equal(divided.nodes.length, 4);
    assert.deepEqual(divided.nodes[3].anchor, [185, 235]);
    await edit('node', { id: 2, node: 3, operation: 'remove' });
    assert.equal((await call('get', { id: 2 })).object.nodes.length, 3);
    await edit('node', { id: 2, node: 1, operation: 'smooth' });
    await edit('node', { id: 2, node: 1, operation: 'corner' });
    await edit('node', { id: 2, node: 1, operation: 'straighten' });
    await edit('point', { id: 2, node: 0, kind: 'in', position: [60, 75], coupling: 'mirror' });
    assert.deepEqual((await call('get', { id: 2 })).object.nodes[0].outgoing, [40, 25]);
    await call('point', { revision, id: 2, node: 0, kind: 'anchor', position: [10, 10], coupling: 'link' }, true);
    await call('transform_set', { revision, ids: [1, 1], dx: 4 }, true);
    await call('transform_set', { revision, ids: [], dx: 4 }, true);
    await call('transform_set', { revision, ids: [1, 2], dx: -51 }, true);
    const moved = await edit('transform_set', { ids: [2, 1], dx: 40, dy: 45 });
    assert.deepEqual(moved.ids, [2, 1]);
    assert.deepEqual((await call('get', { id: 2 })).object.nodes[0].anchor, [90, 95]);
    assert.deepEqual((await call('get', { id: 1 })).object.nodes[0].anchor, [1115.75, 361]);
    await edit('transform_set', { ids: [2, 1], pivot: [800, 500], degrees: 180 });
    assert.deepEqual((await call('get', { id: 2 })).object.nodes[0].anchor, [1510, 905]);
    await call('group', { revision, ids: [1, 1], group: 'Both' }, true);
    await call('group', { revision, ids: [1], group: 'invalid "' }, true);
    const grouped = await edit('group', { ids: [1, 2], group: 'Éclat & light' });
    assert.equal(grouped.group, 'Éclat & light');
    assert.equal((await call('get', { id: 2 })).object.group, grouped.group);
    const found = await call('objects', { query: 'éclat' });
    assert.equal(found.total, 2);
    assert.ok(found.matches.every(entry => entry.group === grouped.group));
    await edit('group', { ids: [2, 1], group: '' });
    assert.equal((await call('get', { id: 1 })).object.group, null);
    await edit('remove', { id: 2 });
    assert.equal((await call('status')).objects, 1);
    assert.match(await readFile('bridge-test.genart', 'utf8'), /^GenesisArtStudio 1\n/u);
    const added = await edit('create_shape', { name: 'Glow', nodes: [{ anchor: [60, 30] }, { anchor: [400, 60] },
        { anchor: [210, 230] }], gradient: { mode: 'linear', start: [70, 50], end: [218, 65], stops } });
    const glow = (await call('get', { id: added.id })).object;
    assert.deepEqual(glow.gradient.stops, stops);
    assert.equal(glow.fill.color, stops[0].color);
    await render({ scale: 100, background: 'transparent' }, [1600, 1000]);
    // A second MCP client joins the same saved drawing for palette work.
    // Keep each suite within the normal per-client request budget.
    server = makeServer({ connect });
    const lagoon = await call('palette', { palette: 'lagoon' });
    assert.equal(lagoon.revision, revision);
    assert.deepEqual(lagoon.colors[0], { slot: 1, color: '#100E29' });
    assert.equal(lagoon.gradients[3].stops.length, 6);
    assert.deepEqual(lagoon.gradients[5].stops.at(-1), { position: 100, color: '#78C8FF', opacity: 85 });
    for (const palette of ['studio', 'ember', 'personal']) {
        const page = await call('palette', { palette });
        assert.equal(page.colors.length, 16);
        assert.equal(page.gradients.length, 6);
    }
    await call('palette', { palette: 'file' }, true);
    const preset = { id: added.id, target: 'gradient', palette: 'lagoon', slot: 4 };
    for (const args of [{ id: 1 }, { slot: 0 }, { slot: 7 }, { revision: 1 }, { target: 'store' }])
        await call('preset', { revision, ...preset, ...args }, true);
    await edit('preset', preset);
    const prism = (await call('get', { id: added.id })).object;
    assert.deepEqual(prism.gradient.stops, lagoon.gradients[3].stops);
    assert.deepEqual(prism.gradient.start, glow.gradient.start);
    assert.deepEqual(prism.gradient.end, glow.gradient.end);
    assert.equal((await call('preset', { revision, ...preset })).result, 'unchanged');
    await edit('preset', { ...preset, slot: 6 });
    const reflection = (await call('get', { id: added.id })).object;
    assert.equal(reflection.gradient.mode, 'radial');
    assert.deepEqual(reflection.gradient.stops, lagoon.gradients[5].stops);
    await edit('preset', { ...preset, target: 'fill', slot: 1 });
    assert.equal((await call('get', { id: added.id })).object.fill.color, '#100E29');
    await edit('preset', { ...preset, id: 1, target: 'stroke', slot: 8 });
    assert.equal((await call('get', { id: 1 })).object.stroke.color, lagoon.colors[7].color);
    assert.deepEqual(called, new Set(catalog(false).map(tool => tool.name)));
} finally {
    native.stdin.end();
    const [exit] = await finished;
    assert.equal(exit, 0, 'Native fixture failed');
}
console.log('PASS  MCP discovery, read-only mode, cancellation and all ' + called.size + ' tools against D Live');
