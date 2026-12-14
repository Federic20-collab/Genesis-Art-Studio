// SPDX-License-Identifier: CC0-1.0
import { createConnection } from 'node:net';

// Only connect to Studio on this computer. No endpoint can be supplied
// through the tool arguments, a project file or an environment variable.
const endpoint = String.raw`\\.\pipe\GenesisArtStudio.Live.v1`;
const limit = 8192;
const unavailable = 'Open a saved drawing in Studio, enable Live and check that another client is not using it.';
const interrupted = 'Studio disconnected. Read the current object before trying another edit.';

export async function connectStudio(signal) {
    signal.throwIfAborted();
    const socket = createConnection(endpoint);
    let stopped = false;
    let pending;
    const stop = (reason = interrupted) => {
        stopped = true;
        socket.destroy();
        if (pending) {
            const { reject } = pending;
            pending = undefined;
            reject(new Error(reason));
        }
    };
    const close = () => {
        signal.removeEventListener('abort', abort);
        stop();
    };
    const abort = () => stop('The request was canceled. Check the drawing before retrying.');
    signal.addEventListener('abort', abort, { once: true });
    socket.setTimeout(4000, () => stop('Studio timed out. Check the drawing before retrying.'));
    socket.on('error', () => stop(unavailable));
    socket.on('close', () => stop());
    socket.on('data', chunk => {
        if (!pending || pending.connecting) return stop();
        const bytes = Buffer.concat([pending.bytes, chunk]);
        if (bytes.length > limit) return stop();
        const end = bytes.indexOf(10);
        if (end < 0) {
            pending.bytes = bytes;
            return;
        }
        if (end !== bytes.length - 1) return stop();
        try {
            const line = new TextDecoder('utf-8', { fatal: true }).decode(bytes.subarray(0, end));
            const { resolve } = pending;
            pending = undefined;
            resolve(line);
        } catch { stop(); }
    });
    try {
        await new Promise((resolve, reject) => {
            pending = { connecting: true, resolve, reject };
            socket.once('connect', () => {
                if (stopped) return;
                pending = undefined;
                resolve();
            });
        });
    } catch (error) {
        close();
        throw error;
    }
    const send = async line => {
        signal.throwIfAborted();
        if (stopped || pending) throw new Error(interrupted);
        if (/[\0\r\n]/u.test(line) || Buffer.byteLength(line) + 1 > limit)
            throw new Error('The operation exceeds the single-line Live command limit.');
        return new Promise((resolve, reject) => {
            pending = { bytes: Buffer.alloc(0), resolve, reject };
            socket.write(line + '\n', 'utf8');
        });
    };
    return { send, close };
}
