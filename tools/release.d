// SPDX-License-Identifier: 0BSD
module tools.release;

import tools.buildcore;
import core.sys.windows.windows;
import core.sys.windows.tlhelp32;
import std.process : environment;
import std.exception : enforce;
import std.file : mkdir,copy,exists,write,append,dirEntries,SpanMode;
import std.range : walkLength;
import std.utf : toUTF16z,toUTF8,toUTF16;
import std.string : strip,toLower,startsWith,fromStringz,indexOf,splitLines,join;
import std.path : buildPath;
import std.regex : matchFirst,matchAll,regex;
import std.stdio : writeln;
import std.json : J=JSONValue;
import std.conv : to;

pragma(lib,"user32.lib");
private enum repository="Federic20-collab/Genesis-Art-Studio";
private enum artifact="Genesis-Art-Studio.exe";
private string env(string name){return environment.get(name,"");}
private string systemPath()
{
    auto root=env("SystemRoot");
    enforce(root.length,"Missing Windows system location");
    return root~"\\System32;"~root;
}
private string revision()
{
    auto sha=env("GITHUB_SHA");
    enforce(env("GITHUB_ACTIONS")=="true" && env("GITHUB_REPOSITORY")==repository &&
        env("GITHUB_REF")=="refs/heads/main" && !matchFirst(sha,regex("^[0-9a-f]{40}$")).empty &&
        invoke(["git.exe","rev-parse","HEAD"]).strip==sha,"Wrong release revision");
    return sha;
}

void prepareRunner()
{
    revision();
    auto compiler=buildPath(env("RUNNER_TEMP"),"dmd2","windows","bin64");
    enforce(exists(buildPath(compiler,"dmd.exe")),"Missing pinned DMD");
    environment["PATH"]=compiler~";"~systemPath();
}

private void standalone(string dir,string scratch)
{
    auto exe=buildPath(dir,artifact);
    enforce(dirEntries(dir,SpanMode.shallow).walkLength==1,"Extra standalone files");
    string[string] old;
    foreach(key;["PATH","APPDATA","LOCALAPPDATA","TEMP","TMP"]) old[key]=env(key);
    scope(exit) foreach(key,value;old) environment[key]=value;
    environment["PATH"]=systemPath();
    foreach(key;["APPDATA","LOCALAPPDATA","TEMP","TMP"]) environment[key]=scratch;
    foreach(p;[dir,env("SystemRoot"),buildPath(env("SystemRoot"),"System32")])
        enforce(!exists(buildPath(p,"dmd.exe")),"Compiler visible to the editor");
    STARTUPINFOW start;
    start.cb=start.sizeof;
    start.dwFlags=STARTF_USESHOWWINDOW;
    start.wShowWindow=SW_HIDE;
    PROCESS_INFORMATION process;
    auto cmd=("\""~exe~"\"\0").toUTF16.dup;
    enforce(CreateProcessW(exe.toUTF16z,cmd.ptr,null,null,false,0,null,dir.toUTF16z,&start,&process),
        "Standalone editor failed to start");
    CloseHandle(process.hThread);
    scope(exit)
    {
        if(WaitForSingleObject(process.hProcess,0)==WAIT_TIMEOUT)
        {
            TerminateProcess(process.hProcess,0);
            WaitForSingleObject(process.hProcess,5000);
        }
        CloseHandle(process.hProcess);
    }
    enforce(WaitForInputIdle(process.hProcess,15000)==0 &&
        WaitForSingleObject(process.hProcess,2000)==WAIT_TIMEOUT,"Editor startup failed");
    auto snapshot=CreateToolhelp32Snapshot(TH32CS_SNAPMODULE,process.dwProcessId);
    enforce(snapshot!=INVALID_HANDLE_VALUE,"Cannot check loaded modules");
    scope(exit) CloseHandle(snapshot);
    MODULEENTRY32W entry;
    entry.dwSize=entry.sizeof;
    enforce(Module32FirstW(snapshot,&entry),"No loaded modules");
    bool seen;
    size_t count;
    do
    {
        auto path=entry.szExePath.ptr.fromStringz.toUTF8.toLower;
        if(path==exe.toLower) seen=true;
        else enforce(path.startsWith(env("SystemRoot").toLower~"\\"),"Unexpected module "~path);
        ++count;
    } while(Module32NextW(snapshot,&entry));
    enforce(GetLastError()==ERROR_NO_MORE_FILES && seen && count>1,"Incomplete module check");
    writeln("PASS  Isolated startup, ",count-1," Windows modules, editor only on disk");
}

private string stageDir(){return buildPath(env("RUNNER_TEMP"),"genesis-release");}
private string verify(string folder)
{
    auto info=jsonFile("build/BUILD.json");
    auto hash=digest(buildPath(folder,"standalone",artifact));
    enforce(hash==info["sha256"].str && info["spdx"].str=="0BSD" &&
        digest("build/Genesis Art Studio.exe")==hash,"Release hash or license mismatch");
    foreach(path,value;info["inputs_sha256"].object)
        enforce(digest(path)==value.str,"Stale build input "~path);
    return hash;
}

void stageRelease(bool ci)
{
    string folder=ci?stageDir():fresh("standalone");
    if(ci) mkdir(folder);
    auto dir=buildPath(folder,"standalone"),scratch=buildPath(folder,"profile");
    mkdir(dir);mkdir(scratch);
    copy("build/Genesis Art Studio.exe",buildPath(dir,artifact));
    auto hash=verify(folder);
    standalone(dir,scratch);
    enforce(hash==verify(folder),"Release changed during launch");
    write(buildPath(folder,artifact~".sha256"),hash~"  "~artifact~"\n");
    if(ci)
    {
        write(buildPath(folder,"revision"),env("GITHUB_SHA"));
        append(env("GITHUB_STEP_SUMMARY"),"Standalone Windows launch passed for "~env("GITHUB_SHA")~". SHA-256 "~hash~"\n");
    }
    else discard(folder);
}

private string notes(string ver,string sha)
{
    auto readme=textOf("README.md");
    string highlights;
    bool found;
    foreach(line;readme.splitLines)
    {
        if(line.startsWith("## "))
        {
            if(found) break;
            found=line=="## Highlights in "~ver;
        }
        else if(found) highlights~=line~"\n";
    }
    enforce(found && highlights.strip.length,"Missing README highlights for Studio "~ver);
    auto repo="https://github.com/"~repository;
    auto base=repo~"/blob/"~sha~"/";
    return "Download **"~artifact~"** and run it on Windows x64. No compiler or installer is needed.\n"~
        "This build is unsigned. Use the SHA-256 file to verify the download.\n\n"~highlights.strip~"\n\n"~
        "[Screenshots and features]("~base~"README.md) · [Painting]("~base~"docs/PAINT.md) · "~
        "[Materials]("~base~"docs/MATERIALS.md) · [Local assistants]("~base~"docs/PAINT-LIVE.md) · "~
        "[Vector and Figure]("~base~"docs/GUIDE.md)\n\n"~
        "[Source and instructions]("~repo~"/tree/"~sha~") · [0BSD code]("~base~"LICENSE) · "~
        "[CC0 documentation, art and project data]("~base~"LICENSE-CC0)\n";
}

void publishRelease()
{
    auto sha=revision(),folder=stageDir(),run=env("GITHUB_RUN_NUMBER");
    enforce(env("GH_TOKEN").length && !matchFirst(run,regex("^[0-9]+$")).empty &&
        textOf(buildPath(folder,"revision"))==sha,"Missing verified release");
    auto checksum=buildPath(folder,artifact~".sha256");
    enforce(textOf(checksum)==verify(folder)~"  "~artifact~"\n","Wrong release checksum");
    auto matches=matchAll(textOf("source/studio/document.d"),regex("^enum studioVersion = \"([0-9]+\\.[0-9]+\\.[0-9]+)\";$","m"));
    enforce(!matches.empty,"Missing Studio version");
    auto ver=matches.front[1];
    matches.popFront();enforce(matches.empty,"Ambiguous Studio version");
    auto tag="windows-"~run~"-"~sha[0..8];
    auto title="Genesis Art Studio "~ver~" · Windows x64 · Build "~run;
    auto path=buildPath(folder,"notes.md");
    write(path,notes(ver,sha));
    auto head=invoke(["gh.exe","api","repos/"~repository~"/commits/main","--jq",".sha"]).strip;
    enforce(!matchFirst(head,regex("^[0-9a-f]{40}$")).empty,"Invalid branch head");
    writeln(invoke(["gh.exe","release","create",tag,buildPath(folder,"standalone",artifact),checksum,
        "--repo",repository,"--target",sha,"--title",title,"--notes-file",path,head==sha?"--latest":"--latest=false"]));
}
