// SPDX-License-Identifier: 0BSD
module tools.buildcore;

import tools.targets;
import std.algorithm : canFind,sort;
import std.string : strip;
import std.array : split,join;
import std.conv : to;
import std.datetime : Clock,UTC;
import std.digest.sha : sha256Of;
import std.digest : toHexString;
import std.exception : enforce;
import std.file : exists,isFile,read,readText,write,copy,remove,mkdirRecurse,dirEntries,SpanMode;
import std.json : J=JSONValue,parseJSON;
import std.path : absolutePath,asNormalizedPath,buildPath,dirName,baseName;
import std.process : environment,execute,Config;
import std.regex : matchFirst,regex;
import std.stdio : writeln,stdout;
import std.string : splitLines,startsWith,endsWith,toLower,replace,indexOf;

string digest(string file)
{
    return read(file).sha256Of.toHexString.idup.toLower;
}
string textOf(string path)
{
    auto text=readText(path);
    if (text.startsWith("\uFEFF")) text=text[3..$];
    return text.replace("\r\n","\n");
}
J jsonFile(string path) { return parseJSON(textOf(path)); }
string absolute(string path) { return path.absolutePath.asNormalizedPath.to!string; }
string fresh(string label)
{
    import std.uuid : randomUUID;
    import std.file : mkdir;
    enforce(baseName(label)==label,"Invalid test name");
    auto dir=absolute("build/"~label~"-"~randomUUID().toString());
    mkdir(dir);
    return dir;
}
void discard(string path)
{
    import std.file : rmdirRecurse,isSymlink;
    enforce(dirName(absolute(path))==absolute("build") && !isSymlink(path) &&
        !matchFirst(baseName(path),regex("[a-zA-Z0-9_]+-[0-9a-f-]{36}$")).empty,"Unsafe scratch path "~path);
    rmdirRecurse(path);
}
string invoke(string[] command,string dir=null,int expected=0)
{
    const result=execute(command,null,Config.suppressConsole,size_t.max,dir);
    enforce(result.status==expected,"Failed ("~result.status.to!string~") "~command.join(" ")~"\n"~result.output);
    return result.output.replace("\r\n","\n");
}
string[] strings(J data)
{
    string[] result;
    foreach(item;data.array) result~=item.str;
    return result;
}
bool sameList(string[] a,string[] b,bool fold=false)
{
    a=a.dup; b=b.dup;
    if (fold)
    {
        foreach(ref item;a) item=item.toLower;
        foreach(ref item;b) item=item.toLower;
    }
    a.sort(); b.sort();
    return a==b;
}

// Validate the 64-bit PE metadata without a second development tool.
string[] dependencies(string path,bool native)
{
    auto bytes=cast(ubyte[])read(path);
    T value(T)(size_t pos)
    {
        enforce(pos<=bytes.length && bytes.length-pos>=T.sizeof,"Truncated PE file "~path);
        return *cast(T*)(bytes.ptr+pos);
    }
    const pe=cast(size_t)value!uint(60),opt=pe+24;
    enforce(value!ushort(0)==0x5a4d && value!uint(pe)==0x4550 && value!ushort(pe+4)==0x8664 &&
        value!ushort(opt)==0x20b && value!uint(opt+108)>=2,"Expected a Windows x64 PE in "~path);
    if (native) enforce(value!ulong(opt+72)==8388608,"Unexpected stack reserve in "~path);
    const start=opt+value!ushort(pe+20),count=value!ushort(pe+6);
    size_t locate(uint rva)
    {
        foreach(i;0..count)
        {
            const section=start+40*i,base=value!uint(section+12);
            if (rva>=base && rva-base<value!uint(section+16))
                return cast(size_t)value!uint(section+20)+rva-base;
        }
        throw new Exception("Invalid import section in "~path);
    }
    auto pos=locate(value!uint(opt+120));
    string[] names;
    foreach(index;0..512)
    {
        auto name=value!uint(pos+12);
        if (!name) return names;
        const at=locate(name);
        size_t end=at;
        while (value!ubyte(end) && end-at<255) ++end;
        enforce(end>at && end-at<255,"Invalid DLL name.");
        names~=cast(string)bytes[at..end].idup;
        pos+=20;
    }
    throw new Exception("No end marker in PE imports.");
}

private string findDmd()
{
    foreach (part;environment.get("PATH","").split(";"))
    {
        if (!part.length) continue;
        auto path=buildPath(part.replace("\"",""),"dmd.exe");
        if (path.exists && path.isFile) return absolute(path);
    }
    throw new Exception("Install the complete Windows DMD distribution and add its bin64 folder to PATH.");
}

struct Builder
{
    string dmd,linker,lib64,libs,headers,phobos,compilerVersion,linkVersion;
    bool candidate;

    void initialize(bool alternate)
    {
        mkdirRecurse("build");
        candidate=alternate;
        dmd=findDmd();
        const bin=dirName(dmd);
        linker=buildPath(bin,"lld-link.exe");
        lib64=absolute(buildPath(bin,"..","lib64"));
        libs=buildPath(lib64,"mingw");
        const src=absolute(buildPath(bin,"..","..","src"));
        headers=buildPath(src,"druntime","import").toLower~"\\";
        phobos=buildPath(src,"phobos").toLower~"\\";
        foreach(path;[linker,buildPath(lib64,"phobos64.lib"),buildPath(libs,"kernel32.lib"),
            buildPath(libs,"d2d1.lib"),buildPath(libs,"msvcrt.lib"),buildPath(libs,"ucrtbase.lib")])
            enforce(path.exists && path.isFile,"Incomplete D distribution. Missing "~path);
        foreach (key;["LIB","LIBPATH","INCLUDE"]) environment.remove(key);
        compilerVersion=invoke([dmd,"--version"]).splitLines[0];
        linkVersion=invoke([linker,"--version"]).strip;
        writeln(compilerVersion,", ",linkVersion);
    }

    private void verifyImports(Target t,string report)
    {
        bool[string] allowed;
        foreach (s;t.sources) allowed[absolute(s).toLower]=true;
        auto lines=textOf(report).splitLines();
        enforce(lines.length,"Empty import report for "~t.name);
        auto expression=regex(r" : [^:]+ : \S+ \((.+?\.di?)\)");
        foreach(line;lines)
        {
            const match=matchFirst(line,expression);
            enforce(!match.empty,"Unexpected D dependency format in "~line);
            auto path=absolute(match[1].replace("\\\\","\\")).toLower;
            enforce(path.startsWith(headers) || (t.standard && path.startsWith(phobos)) ||
                (path in allowed) !is null,"Unexpected dependency for "~t.name~" in "~path);
        }
    }

    string build(Target t)
    {
        const name=t.name, stem="build/"~name;
        auto flags=[dmd,"-m64","-w","-c","-Isource","-deps="~stem~".imports.txt","-of="~stem~".obj"];
        if (name!="mcp_tests" && name!="live_tests") flags~="-O";
        if (["workspace_tests","desktop_tests","paint_live_tests","bridge_fixture","production_tests",
             "phase156-1024","phase156-2048","phase158-combined"].canFind(name)) flags~="-version=WorkspaceTests";
        if (["phase156-1024","phase158-standard","phase158-wide"].canFind(name)) flags~="-version=CapacityProfile1024";
        if (name.startsWith("phase158-")) flags~="-version=DetailProfileTests";
        if (name=="phase158-wide" || name=="phase158-combined") flags~="-version=DetailProfileWide";
        if (name=="endurance_tests") flags~="-version=EnduranceTests";
        if (name=="history_tests" || name=="live_tests") flags~="-version=HistoryFaultTests";
        if (t.standard)
        {
            flags~=["-I.","-mscrtlib=msvcrt"];
            if (name=="mcp_tests") flags~="-version=BridgeTests";
        }
        else flags~=["-betterC","-checkaction=halt"];
        invoke(flags~t.sources);
        verifyImports(t,stem~".imports.txt");
        const binary=absolute(stem~".exe");
        auto options=[linker,"/NOLOGO","/MACHINE:X64","/Brepro",
            t.windowed?"/SUBSYSTEM:WINDOWS":"/SUBSYSTEM:CONSOLE","/OUT:"~binary,absolute(stem~".obj")];
        if (t.standard)
        {
            if (name=="studio-sheet") options~=[buildPath(libs,"ole32.lib"),buildPath(libs,"d2d1.lib")];
            options~=["/libpath:"~lib64,"/libpath:"~libs,buildPath(lib64,"phobos64.lib"),
                      buildPath(libs,"msvcrt.lib"),buildPath(libs,"ucrtbase.lib")];
        }
        else
        {
            options~=["/NODEFAULTLIB","/ENTRY:"~t.entry,"/STACK:8388608"];
            foreach(lib;t.libraries~t.linkOnly) options~=buildPath(libs,lib~".lib");
        }
        invoke(options);
        auto dlls=dependencies(binary,!t.standard);
        write(stem~".dependencies.txt",dlls.join("\n")~"\n");
        string[] wanted;
        foreach(lib;t.libraries) wanted~=lib~".dll";
        enforce(sameList(dlls,wanted,true),"Unexpected DLL imports in "~name~" ("~dlls.join(", ")~")");
        writeln("Built ",name," (",dlls.join(", "),")");stdout.flush();
        return binary;
    }

    void install(Target t,string binary)
    {
        enforce(t.windowed,"Editor target required.");
        const leaf=candidate?"Genesis Art Studio Candidate.exe":"Genesis Art Studio.exe";
        const path="build/"~leaf;
        const log=candidate?"build/CANDIDATE.json":"build/BUILD.json";
        const hash=digest(binary);
        auto dlls=dependencies(binary,true);
        const registry=jsonFile("PROVENANCE.json");
        const origin=registry["local_only"][0]["outputs"][0];
        enforce(origin["target"].str==t.name && origin["original_work_spdx"].str=="0BSD" &&
            sameList(strings(origin["inputs"]),t.sources) && sameList(strings(origin["windows_imports"]),dlls,true),
            "Studio inputs or DLLs differ from the rights register.");
        J hashes=J.emptyObject;
        foreach(file;t.sources~["PROVENANCE.json","check.d","LICENSE","LICENSE-CC0"]) hashes[file]=digest(file);
        foreach(item;dirEntries("tools","*.d",SpanMode.shallow)) hashes["tools/"~baseName(item.name)]=digest(item.name);
        J record=J.emptyObject;
        record["spdx"]="0BSD"; record["scope"]=registry["scope"].str;
        record["checked_utc"]=Clock.currTime(UTC()).toISOExtString();
        record["creator"]=origin["creator"].str;record["path"]=path;record["sha256"]=hash;
        record["inputs_sha256"]=hashes;record["compiler"]=compilerVersion;record["linker"]=linkVersion;
        record["direct_windows_imports"]=dlls;
        if (!path.exists || digest(path)!=hash) copy(binary,path);
        enforce(digest(path)==hash,"The copy differs from the verified editor.");
        remove(binary);
        write(log,record.toPrettyString~"\n");
        writeln("Verified ",path,"   ",hash);
    }
}
