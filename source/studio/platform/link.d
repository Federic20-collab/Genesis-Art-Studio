// SPDX-License-Identifier: 0BSD
module studio.platform.link;

import core.sys.windows.windef;
import core.sys.windows.winbase;
import core.sys.windows.winnt;
import core.sys.windows.winerror : ERROR_IO_PENDING, ERROR_PIPE_CONNECTED;
import studio.platform.files : FilePath, Block;
import studio.live;
import studio.platform.png : renderPng, renderPixels, tracePixel, renderStrip, renderTile, renderOverview;
import studio.document : Writer, liveLineBytes;
import studio.editor;

private extern(Windows) int ConvertStringSecurityDescriptorToSecurityDescriptorW(
    const(wchar)*, uint, void**, uint*);

enum pipeName = "\\\\.\\pipe\\GenesisArtStudio.Live.v1"w;
private enum Operation { connect, read, write, buffered }
private enum maxLine = liveLineBytes;

struct Link
{
    alias OnPaint = bool delegate(const(char)[],ref Writer);
    Session session;
    HANDLE event, directory;
    private HANDLE pipe;
    private OVERLAPPED io;
    private Operation op;
    private bool pending;
    private uint transferred;
    private char[maxLine] input = void;
    private char[maxLine] output = void;
    private uint used, written, length;

    bool active() const { return event !is null; }

    bool start(const(wchar)* path)
    {
        if (active() || !path[0]) return false;
        FilePath folder = 0;
        size_t end;
        for (size_t i; path[i]; ++i) if (path[i] == '\\' || path[i] == '/') end = i+1;
        if (!end || end >= folder.length) return false;
        foreach (i; 0 .. end) folder[i] = path[i];
        directory = FindFirstChangeNotificationW(folder.ptr,0,FILE_NOTIFY_CHANGE_FILE_NAME |
            FILE_NOTIFY_CHANGE_SIZE | FILE_NOTIFY_CHANGE_LAST_WRITE);
        if (directory == INVALID_HANDLE_VALUE) { directory = null; return false; }
        event = CreateEventW(null,1,0,null);
        if (!event) { stop(); return false; }
        // Owner-only access, first instance only, no remote connections.
        void* descriptor;
        if (!ConvertStringSecurityDescriptorToSecurityDescriptorW("D:P(A;;GA;;;OW)"w.ptr,
                1,&descriptor,null)) { stop(); return false; }
        scope(exit) LocalFree(descriptor);
        auto security = SECURITY_ATTRIBUTES(SECURITY_ATTRIBUTES.sizeof,descriptor,0);
        enum rejectRemote = 8;
        pipe = CreateNamedPipeW(pipeName.ptr,PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED |
            FILE_FLAG_FIRST_PIPE_INSTANCE,PIPE_TYPE_BYTE | rejectRemote,1,maxLine,maxLine,0,&security);
        if (pipe == INVALID_HANDLE_VALUE) { pipe = null; stop(); return false; }
        session.revision = (GetTickCount() ^ GetCurrentProcessId()) | 1;
        session.updates = 0;
        session.mapping.revision = 0;
        session.isolated.revision = 0;
        session.clearScene();
        session.lastEdit = LiveArea.init;
        session.preview.render = &renderPng;
        session.trace = &tracePixel;
        session.strip = &renderStrip;
        session.tile = &renderTile;
        session.overview = &renderOverview;
        session.renderPixels = &renderPixels;
        session.disk = Disk.current;
        used = 0;
        if (!issue(Operation.connect)) { stop(); return false; }
        return true;
    }

    void stop()
    {
        session.preview.clear();
        session.discardProposal();
        session.clearScene();
        session.samples.clear();
        if (pipe)
        {
            if (pending)
            {
                CancelIo(pipe);
                GetOverlappedResult(pipe,&io,&transferred,1);
            }
            DisconnectNamedPipe(pipe);
            CloseHandle(pipe);
        }
        if (event) CloseHandle(event);
        if (directory) FindCloseChangeNotification(directory);
        event = directory = pipe = null;
        pending = false;
    }

    bool rearm()
    {
        if (FindNextChangeNotification(directory)) return true;
        stop();
        return false;
    }

    // One operation in flight. Synchronous completions use the same event
    // path as pending IO, so a busy client cannot recurse on the UI stack.
    private bool issue(Operation action)
    {
        op = action;
        io = OVERLAPPED.init;
        io.hEvent = event;
        ResetEvent(event);
        transferred = 0;
        pending = false;
        int ok;
        final switch (op)
        {
            case Operation.connect: ok = ConnectNamedPipe(pipe,&io); break;
            case Operation.read:
                ok = ReadFile(pipe,input.ptr+used,maxLine-used,&transferred,&io); break;
            case Operation.write:
                ok = WriteFile(pipe,output.ptr+written,length-written,&transferred,&io); break;
            case Operation.buffered: ok = 1; break;
        }
        if (!ok)
        {
            const error = GetLastError();
            if (error == ERROR_IO_PENDING) { pending = true; return true; }
            if (op != Operation.connect || error != ERROR_PIPE_CONNECTED) return false;
        }
        SetEvent(event);
        return true;
    }

    private void reconnect()
    {
        session.preview.clear();
        DisconnectNamedPipe(pipe);
        used = 0;
        if (!issue(Operation.connect)) stop();
    }

    private void receive()
    {
        foreach (c; input[0..used]) if (c == '\n') { issue(Operation.buffered); return; }
        if (used == maxLine || !issue(Operation.read)) reconnect();
    }

    // Let the host paint accepted edits before acknowledging the client.
    bool step(const(wchar)* path, ref Block baseline, ref Editor e, bool held, scope ShowExpression show,
              scope OnPaint paint = null)
    {
        if (pending)
        {
            pending = false;
            if (!GetOverlappedResult(pipe,&io,&transferred,0)) { reconnect(); return false; }
        }
        final switch (op)
        {
            case Operation.connect: receive(); return false;
            case Operation.read:
                if (!transferred) { reconnect(); return false; }
                used += transferred;
                receive();
                return false;
            case Operation.write:
                if (!transferred) { reconnect(); return false; }
                written += transferred;
                if (written == length) receive();
                else if (!issue(Operation.write)) reconnect();
                return false;
            case Operation.buffered:
                uint end;
                while (end < used && input[end++] != '\n') {}
                auto w = Writer(output[]);
                const accepted = paint ? paint(input[0..end],w) :
                    session.request(input[0..end],w,path,baseline,e,held,show);
                foreach (i; end .. used) input[i-end] = input[i];
                used -= end;
                w.put('\n');
                written = 0;
                length = cast(uint)w.used;
                if (!accepted) acknowledge();
                return accepted;
        }
    }

    void acknowledge()
    {
        if (!issue(Operation.write)) reconnect();
    }
}
