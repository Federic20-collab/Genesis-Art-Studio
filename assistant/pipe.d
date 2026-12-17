// SPDX-License-Identifier: 0BSD
module assistant.pipe;

import core.sys.windows.windef;
import core.sys.windows.winbase;
import core.sys.windows.winnt;
import core.sys.windows.winerror : ERROR_IO_PENDING, ERROR_PIPE_BUSY, ERROR_SEM_TIMEOUT;
import std.algorithm : canFind, countUntil;
import std.utf : validate;
import assistant.catalog : check;
import studio.document : liveLineBytes;

private enum endpoint = "\\\\.\\pipe\\GenesisArtStudio.Live.v1"w;
private enum unavailable = "Open a saved drawing in Studio, enable Live and check that another client is not using it.";
private enum disconnected = "Studio disconnected. Inspect the drawing before trying another edit.";

// Wait only while another local client owns the single instance. Never
// reconnect from transfer(), where a write may already have reached Studio.
private HANDLE openLive(const(wchar)* name, HANDLE cancelled)
{
    enum budget = 250u;
    const start = GetTickCount();
    for (;;)
    {
        check(WaitForSingleObject(cancelled,0) == WAIT_TIMEOUT, "Request cancelled.");
        auto file = CreateFileW(name, GENERIC_READ | GENERIC_WRITE, 0, null,
                                OPEN_EXISTING, FILE_FLAG_OVERLAPPED, null);
        if (file != INVALID_HANDLE_VALUE) return file;
        check(GetLastError() == ERROR_PIPE_BUSY, unavailable);
        const elapsed = GetTickCount()-start;
        check(elapsed < budget, "Studio Live is busy. No command was sent. Check the current drawing again.");
        const left = budget-elapsed;
        // A free instance wakes this wait immediately. Check cancellation
        // between short waits even if the previous client never releases it.
        if (!WaitNamedPipeW(name,left < 10 ? left : 10))
            check(GetLastError() == ERROR_SEM_TIMEOUT, unavailable);
    }
}

version (BridgeTests)
{
    HANDLE openTestPipe(const(wchar)* name, HANDLE cancelled) { return openLive(name,cancelled); }
}

// A call owns a single connection, including every chunk of a preview.
// Only the worker issues I/O. It drains any aborted operation before returning.
struct LivePipe
{
    HANDLE cancelled;
    private HANDLE pipe = INVALID_HANDLE_VALUE;
    private HANDLE done;

    @disable this(this);

    void close()
    {
        if (pipe != INVALID_HANDLE_VALUE) CloseHandle(pipe);
        if (done) CloseHandle(done);
        pipe = INVALID_HANDLE_VALUE;
        done = null;
    }

    private uint transfer(void* bytes, uint size, bool writing)
    {
        check(WaitForSingleObject(cancelled, 0) == WAIT_TIMEOUT, "Request cancelled.");
        OVERLAPPED operation;
        operation.hEvent = done;
        ResetEvent(done);
        DWORD transferred;
        auto success = writing ? WriteFile(pipe, bytes, size, &transferred, &operation)
                               : ReadFile(pipe, bytes, size, &transferred, &operation);
        if (!success)
        {
            check(GetLastError() == ERROR_IO_PENDING, disconnected);
            HANDLE[2] events = [cancelled, done];
            auto result = WaitForMultipleObjects(2, events.ptr, false, 4000);
            if (result != WAIT_OBJECT_0 + 1)
            {
                CancelIo(pipe);
                GetOverlappedResult(pipe, &operation, &transferred, true);
                throw new Exception("Request cancelled or timed out. Inspect the drawing before retrying.");
            }
            check(GetOverlappedResult(pipe, &operation, &transferred, false) != 0, disconnected);
        }
        check(transferred > 0, disconnected);
        return transferred;
    }

    string send(string command)
    {
        if (pipe == INVALID_HANDLE_VALUE)
        {
            done = CreateEventW(null, true, false, null);
            check(done !is null, unavailable);
            pipe = openLive(endpoint.ptr,cancelled);
        }
        check(command.length < liveLineBytes && !command.canFind('\n') && !command.canFind('\r') &&
              !command.canFind('\0'), "Expected a single Live command of at most 65535 bytes.");
        auto line = command ~ "\n";
        check(transfer(cast(void*)line.ptr, cast(uint)line.length, true) == line.length, disconnected);
        char[liveLineBytes] buffer = void;
        uint used;
        while (used < buffer.length)
        {
            auto n = transfer(buffer.ptr + used, cast(uint)buffer.length - used, false);
            auto end = buffer[used .. used+n].countUntil('\n');
            used += n;
            if (end < 0) continue;
            check(end == n-1, disconnected);
            auto reply = buffer[0 .. used-1].idup;
            validate(reply);
            return reply;
        }
        throw new Exception(disconnected);
    }
}
