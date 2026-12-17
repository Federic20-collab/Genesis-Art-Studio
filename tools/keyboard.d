// SPDX-License-Identifier: 0BSD
module tools.keyboard;

import core.sys.windows.windows;
import tools.buildcore : fresh,absolute;
import std.exception : enforce;
import std.file : read,dirEntries,SpanMode,exists;
import std.path : buildPath,baseName;
import std.process : environment;
import std.stdio : writeln;
import std.utf : toUTF16z,toUTF16;
private extern(Windows) UINT GetDpiForWindow(HWND);

pragma(lib,"user32.lib");
private struct Window { DWORD pid; HWND handle; }
private extern(Windows) BOOL locate(HWND w,LPARAM data) nothrow
{
    auto found=cast(Window*)data;
    DWORD pid;
    GetWindowThreadProcessId(w,&pid);
    if(pid!=found.pid) return TRUE;
    wchar[128] name;
    const length=GetClassNameW(w,name.ptr,name.length);
    if(length>0 && name[0..length]=="GenesisArtWorkspace"w)
    {
        found.handle=w;
        return FALSE;
    }
    return TRUE;
}

// This probe addresses only the editor launched on its own desktop.
// No global keyboard state, cursor injection, clipboard or user profile.
void keyboardCheck(string binary)
{
    auto exe=absolute(binary), root=fresh("keyboard");
    auto name=baseName(root).toUTF16z;
    auto desktop=CreateDesktopW(name,null,null,0,GENERIC_ALL,null);
    enforce(desktop !is null,"Cannot isolate keyboard test desktop");
    scope(exit) CloseDesktop(desktop);
    string[string] old;
    scope(exit) foreach(k,v;old) environment[k]=v;
    foreach(k;["LOCALAPPDATA","APPDATA","TEMP","TMP"])
    {
        old[k]=environment.get(k,"");
        environment[k]=root;
    }
    STARTUPINFOW start;
    start.cb=start.sizeof;
    start.lpDesktop=cast(wchar*)name;
    PROCESS_INFORMATION process;
    auto cmd=("\""~exe~"\"\0").toUTF16.dup;
    enforce(CreateProcessW(exe.toUTF16z,cmd.ptr,null,null,false,0,null,root.toUTF16z,&start,&process),
        "Could not start keyboard test");
    CloseHandle(process.hThread);
    scope(exit)
    {
        if(WaitForSingleObject(process.hProcess,0)==WAIT_TIMEOUT)
        {
            TerminateProcess(process.hProcess,1);
            WaitForSingleObject(process.hProcess,5000);
        }
        CloseHandle(process.hProcess);
    }
    enforce(WaitForInputIdle(process.hProcess,15000)==0,"Keyboard test startup");
    Window target=Window(process.dwProcessId);
    foreach(i;0..80)
    {
        EnumDesktopWindows(desktop,&locate,cast(LPARAM)&target);
        if(target.handle) break;
        Sleep(25);
    }
    enforce(target.handle !is null,"No private editor window");
    void send(UINT msg,WPARAM key=0,LPARAM value=0)
    {
        DWORD pid;
        GetWindowThreadProcessId(target.handle,&pid);
        enforce(pid==target.pid && SendMessageTimeoutW(target.handle,msg,key,value,
            SMTO_ABORTIFHUNG|SMTO_BLOCK,5000,null)!=0,"No reply from private editor");
    }
    void frame()
    {
        InvalidateRect(target.handle,null,FALSE);
        send(WM_PAINT);
    }
    void key(uint k) { send(WM_KEYDOWN,k);send(WM_KEYUP,k); }
    void choose(wstring text)
    {
        frame();
        key(VK_F6);
        foreach(c;text) send(WM_CHAR,c);
        key(VK_RETURN);
    }
    // A compact monitor can hide the brush shelf. Use a known window
    // size at the editor's actual display scale on the private desktop.
    auto dpi=GetDpiForWindow(target.handle);
    ShowWindow(target.handle,SW_RESTORE);
    enforce(SetWindowPos(target.handle,null,0,0,cast(int)(1280*dpi/96),cast(int)(800*dpi/96),
             SWP_NOZORDER|SWP_NOACTIVATE)!=0,"Cannot size private editor");
    choose("soft"w);
    choose("layer 2"w);
    choose("larger"w);
    key(VK_F2);
    key(VK_RETURN);
    send(WM_MOUSEMOVE,0,40|(80<<16));
    key(VK_RIGHT);
    key(VK_DOWN);
    key(VK_RETURN);
    key(VK_F2);
    choose("lock layer 2"w);
    key(VK_F2);key(VK_RETURN);key(VK_ESCAPE);
    choose("unlock layer 2"w);
    choose("undo"w);
    choose("redo"w);
    key(VK_F2);key(VK_RETURN);key(VK_LEFT);
    send(WM_KILLFOCUS);
    send(WM_CLOSE);
    enforce(WaitForSingleObject(process.hProcess,5000)==WAIT_OBJECT_0,"Test editor did not exit");
    const drafts=buildPath(root,"Genesis Art Studio","Paint drafts");
    enforce(exists(drafts),"Keyboard test did not create an isolated draft");
    string project;
    foreach(item;dirEntries(drafts,"*.gaspaint",SpanMode.shallow))
    {
        enforce(!project.length,"Unexpected second draft");
        project=item.name;
    }
    enforce(project.length,"No keyboard draft");
    auto bytes=cast(ubyte[])read(project);
    // GSPAINT1 header, one standard 80-byte stroke entry, its samples
    // and end marker, followed by undo and redo with no extra marks.
    enforce(bytes.length>=124 && cast(char[])bytes[0..8]=="GSPAINT1","Damaged draft");
    auto words=cast(uint*)bytes.ptr;
    enforce(words[10]==1 && words[14]==1 && words[17]==1 && *(cast(float*)&words[18])>28,
        "Expected Soft round, larger size and Layer 2");
    const count=words[12];
    enforce(count==3 && bytes.length==40+3*84+16*count,"Unexpected number of samples or edits");
    // The test sends messages without modifying Windows key state.
    // Shift can be down. Each arrow must still affect just its own axis.
    auto points=cast(float*)&words[30];
    bool near(float a,float b) { return a-b<.01f && b-a<.01f; }
    bool step(float a) { return near(a,1) || near(a,16); }
    enforce(near(points[0],1024) && near(points[1],1024) &&
        step(points[4]-points[0]) && near(points[5],points[1]) &&
        near(points[8],points[4]) && step(points[9]-points[5]),"Mouse disturbed keyboard stroke");
    enforce(words[31+4*count]==2 && words[52+4*count]==3,"Undo or redo did not run");
    writeln("PASS  Isolated Windows keyboard search, Layer 2, Soft round, stroke, mouse exclusion, lock, undo, redo and focus cancellation");
}
