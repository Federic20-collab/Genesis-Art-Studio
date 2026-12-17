// SPDX-License-Identifier: 0BSD
module tools.journals;

import tools.buildcore;
import core.sys.windows.windows : Sleep,GetTickCount;
import std.process : spawnProcess,Config,tryWait,kill,wait;
import std.file : exists,read,copy,write,dirEntries,SpanMode;
import std.stdio : File,stdin,stderr,writeln;
import std.conv : to;
import std.exception : enforce;
import std.range : walkLength;

pragma(lib,"psapi.lib");
void runChild(string exe,string root,string log,int expected=0,bool interrupt=false,bool measure=false)
{
    import core.sys.windows.psapi : PROCESS_MEMORY_COUNTERS,GetProcessMemoryInfo;
    auto output=File(root~"/"~log,"w");
    ulong peak=0;
    auto child=spawnProcess([exe],stdin,output,stderr,null,Config.suppressConsole,root);
    bool finished;
    scope(exit) if (!finished) {child.kill();child.wait();}
    auto start=GetTickCount();
    for (;;)
    {
        auto result=child.tryWait();
        if (result.terminated)
        {
            finished=true;
            enforce(!interrupt && result.status==expected,"Unexpected exit "~result.status.to!string~" in "~root);
            break;
        }
        if (interrupt && exists(root~"/ready"))
        {
            child.kill();child.wait();finished=true;break;
        }
        if(measure)
        {
            PROCESS_MEMORY_COUNTERS counters;
            counters.cb=counters.sizeof;
            if(GetProcessMemoryInfo(child.osHandle,&counters,counters.cb) && counters.PeakWorkingSetSize>peak)
                peak=counters.PeakWorkingSetSize;
        }
        enforce(GetTickCount()-start<(interrupt?40_000:measure?180_000:60_000),"Timeout in "~root);
        Sleep(20);
    }
    output.close();
    writeln(log," ",GetTickCount()-start," ms ",textOf(root~"/"~log));
    if(measure) writeln("Peak working set ",peak," bytes");
}

void rasterRecovery(string exe)
{
    const root=fresh("raster");
    enum source="art/mira-001/Mira.genart";
    const original=digest(source);
    copy(source,root~"/vector.genart");
    runChild(exe,root,"measurements.txt",0,true);
    auto bytes=cast(ubyte[])read(root~"/surface.gaspaint");
    enforce(bytes.length>14,"Missing paint surface");
    write(root~"/short.gaspaint",bytes~cast(ubyte[])[1,2,3,4,5]);
    bytes[$-6]^=8;
    write(root~"/bad.gaspaint",bytes);
    bytes[8]=77;
    write(root~"/future.gaspaint",bytes);
    invoke([exe],root);
    enforce(digest(source)==original && digest(root~"/vector.genart")==original,"Vector drawing changed");
    discard(root);
}

void endurance(string exe)
{
    const root=fresh("endurance");
    const input=root~"/Session.genart";
    copy("art/eye-001/Lagoon-Variants.genart",input);
    const original=digest(input);
    void session(string marker,int status)
    {
        write(root~"/"~marker~".test","");
        runChild(exe,root,marker~".log",status);
        enforce(digest(input)==original,"Source document changed.");
    }
    session("Endurance",86);
    auto stage=digest(input~".writing");
    enforce(stage!=original && dirEntries(root,"*.gasdraft",SpanMode.shallow).walkLength==1,"Missing draft");
    session("Reopen",0);
    enforce(digest(input~".writing")==stage && digest(root~"/Rescued.genart")==stage &&
        exists(root~"/Snapshot.test") && dirEntries(root,"*.gasdraft",SpanMode.shallow).empty,"Incorrect rescue");
    discard(root);
}
