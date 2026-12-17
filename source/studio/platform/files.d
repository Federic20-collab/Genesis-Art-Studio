// SPDX-License-Identifier: 0BSD
module studio.platform.files;

import core.sys.windows.winbase;
import core.sys.windows.winnt;
import core.sys.windows.windef;

enum pathLimit = 1024;
alias FilePath = wchar[pathLimit];
version (DetailProfileTests) enum maxInput = 8*1024*1024;
else enum maxInput = 16*1024*1024;

struct Block
{
    char[] bytes;
    bool allocate(size_t size)
    {
        auto p = cast(char*)VirtualAlloc(null,size,MEM_COMMIT | MEM_RESERVE,PAGE_READWRITE);
        if (!p) return false;
        bytes = p[0..size];
        return true;
    }

    void free()
    {
        if (bytes.ptr) VirtualFree(bytes.ptr,0,MEM_RELEASE);
        bytes = null;
    }
}

bool readProject(const(wchar)* path, ref Block input, size_t limit=maxInput)
{
    auto h = CreateFileW(path,GENERIC_READ,FILE_SHARE_READ,null,OPEN_EXISTING,
                         FILE_ATTRIBUTE_NORMAL,null);
    if (h == INVALID_HANDLE_VALUE) return false;
    scope(exit) CloseHandle(h);
    LARGE_INTEGER size;
    if (!GetFileSizeEx(h,&size) || size.QuadPart <= 0 || size.QuadPart > limit ||
        !input.allocate(cast(size_t)size.QuadPart)) return false;
    DWORD got;
    if (ReadFile(h,input.bytes.ptr,cast(uint)input.bytes.length,&got,null) &&
        got == input.bytes.length) return true;
    input.free();
    return false;
}

bool sameBytes(ref const Block check, ref const Block baseline)
{
    if (check.bytes.length != baseline.bytes.length) return false;
    foreach (i,c; baseline.bytes) if (c != check.bytes[i]) return false;
    return true;
}

bool unchanged(const(wchar)* path, ref const Block baseline)
{
    Block check;
    if (!readProject(path,check)) return false;
    scope(exit) check.free();
    return sameBytes(check,baseline);
}

private bool stagingPath(const(wchar)* path, ref FilePath temp)
{
    size_t i;
    for (; path[i]; ++i)
    {
        if (i >= pathLimit-12) return false;
        temp[i] = path[i];
    }
    foreach (c; ".writing"w) temp[i++] = c;
    temp[i] = 0;
    return true;
}

bool stagingExists(const(wchar)* path)
{
    FilePath temp = 0;
    return stagingPath(path,temp) && GetFileAttributesW(temp.ptr) != uint.max;
}

version (EnduranceTests) __gshared void function() afterFlush;

// Only replace a destination after its sibling has been written and flushed.
// CREATE_NEW prevents two writers from sharing or clearing a staging file.
bool writeFile(const(wchar)* path, const(void)[] bytes, bool replace = true, const(Block)* expected = null)
{
    if (!bytes.length || bytes.length > uint.max) return false;
    FilePath temp = 0;
    if (!stagingPath(path,temp)) return false;
    auto h = CreateFileW(temp.ptr,GENERIC_WRITE,0,null,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,null);
    if (h == INVALID_HANDLE_VALUE) return false;
    DWORD wrote;
    bool ok = WriteFile(h,bytes.ptr,cast(uint)bytes.length,&wrote,null) &&
              wrote == bytes.length && FlushFileBuffers(h);
    if (!CloseHandle(h)) ok = false;
    version (EnduranceTests) if (ok && afterFlush) afterFlush();
    if (ok && expected && !unchanged(path,*expected)) ok = false;
    if (ok && MoveFileExW(temp.ptr,path,MOVEFILE_WRITE_THROUGH |
                           (replace ? MOVEFILE_REPLACE_EXISTING : 0))) return true;
    DeleteFileW(temp.ptr);
    return false;
}
